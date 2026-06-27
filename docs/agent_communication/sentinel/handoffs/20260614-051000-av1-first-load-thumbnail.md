# Handoff Report — AV1 First-Load Thumbnail/Frame Missing Before Playback

## 1. Observation
- When loading an AV1 video in the iOS Taption app, the video player canvas displays a black/blank screen initially if loaded in a paused state.
- After playback starts once, the thumbnail and video frames render correctly.
- This issue occurs specifically in the SwiftVLC/libVLC software playback path. AVAssetImageGenerator is not used because standard iOS/AVFoundation does not support AV1 software decoding on older/unsupported hardware.

## 2. Logic Chain & Root Cause
1. **Asynchronous Loading and State Race**:
   - In `ContentViewModel+MediaOpen.swift`'s `applyVideoMetadata(...)`, the method `configureAV1SoftwarePlaybackIfNeeded(...)` initializes the SwiftVLC player and requests the initial preview thumbnail.
   - In `AV1SoftwarePlaybackController.swift`'s `configureIfNeeded(...)`, `softwarePlayer.load(media)` is called, followed immediately by `seek(to: currentTime, exact: true, renderPausedFrame: !isPlaying)`.
   - Because SwiftVLC's media loading and demuxing happen asynchronously in a background thread, the player is still in the `.idle` or `.opening` state when `seek` and `softwarePlayer.nextFrame()` are executed. Thus, the player ignores the seek/step commands since no decoding pipeline is active yet, resulting in a blank player canvas.
2. **Thumbnail Generation Failure on Startup**:
   - `requestAV1SoftwarePreviewThumbnail` creates a separate `SwiftVLC.Media` instance in a detached Task and requests a thumbnail at 0 seconds (`videoState.currentTime`).
   - On initial load, the demuxer and codec are still warming up, and VLC's thumbnail generator frequently fails or times out (with a 4-second timeout) when requested at exactly 0 ms before the file is fully parsed.
   - Consequently, both the live player canvas remains blank and `av1SoftwarePreviewImage` remains `nil`, leaving the video container entirely black.

## 3. Owner Functions
- `ContentViewModel.configureAV1SoftwarePlaybackIfNeeded(...)` (`ContentViewModel+AV1SoftwarePlayback.swift`)
- `ContentViewModel.requestAV1SoftwarePreviewThumbnail(at:reason:force:)` (`ContentViewModel+AV1SoftwarePlayback.swift`)
- `AV1SoftwarePlaybackController.configureIfNeeded(...)` (`AV1SoftwarePlaybackController.swift`)
- `AV1SoftwarePlaybackController.seek(to:exact:renderPausedFrame:log:)` (`AV1SoftwarePlaybackController.swift`)
- `VideoPlayerPanelView.body` (`VideoPlayerPanelView.swift`)

## 4. Smallest Fix Recommendation
1. **Decoder Warm-Up Sequence**:
   - In `AV1SoftwarePlaybackController`, if the player is initialized in a paused state (`isPlaying == false`), do not just seek and pause immediately.
   - Instead, start the player playing internally: `try? softwarePlayer.play()`.
   - Subscribe to the player's event stream (`softwarePlayer.events`) in a main-actor task.
   - Once the player transitions to `.playing` or receives a `voutChanged(>0)` event (meaning the video decoder has actively outputted the first frame), immediately pause the player (`softwarePlayer.pause()`), seek to `currentTime`, and call `nextFrame()` to render the frame onto the SwiftUI `VideoView`.
2. **Deferred / Retried Thumbnail Request**:
   - Defer calling `requestAV1SoftwarePreviewThumbnail` until the player state reports ready (`.playing` / `.paused` or active video output count `> 0`).
   - Alternatively, implement a retry mechanism in `requestAV1SoftwarePreviewThumbnail` that waits (e.g., 0.5 seconds) and retries the thumbnail fetch if it fails on the initial attempt.

## 5. Must-Run Verification Tests
- **Unit Tests**:
  - `PlaybackSeekPolicyTests`: Verify seeking policies behave correctly under various states.
  - `VideoPlaybackUXControllerTests`: Verify playback controls sync and behave correctly.
- **Manual Verification Steps**:
  - Load an AV1-encoded video while the player is paused.
  - Confirm the first frame at 0.0 seconds is displayed immediately on the video player canvas.
  - Seek the playhead along the timeline when paused and verify the frames update dynamically without lag or blank screens.

---

DEX_REVIEW_READY
역할: 서린
범위: AV1 first-load thumbnail missing before playback
읽은 파일:
- Taption/Core/Release/Media/AV1SoftwarePlaybackController.swift
- Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift
- Taption/UI/Release/ContentViewModel+Playback.swift
- Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- Taption/UI/Release/VideoTimelinePanels.swift
- Taption/UI/Release/VideoPlayerPanelView.swift
- Taption/UI/Release/ContentViewModel+MediaOpen.swift
- TaptionTests/UX/PlaybackSeekPolicyTests.swift
결론:
AV1 비디오 로드 시 첫 프레임이 검은색으로 표시되는 문제는 libVLC의 비동기 미디어 로드/디먹싱 완료 전에 seek 및 nextFrame()이 실행되어 무시되기 때문이며, 미디어 초기 생성 시 썸네일 생성기 역시 디코더 웜업 부족으로 타임아웃/오류가 발생합니다. 초기 로드 시 플레이어를 일시적으로 재생했다가 첫 디코딩 완료 시점(voutChanged/playing 상태 감지)에 일시정지 및 seek를 수행하는 웜업 시퀀스를 도입하고, 썸네일 생성을 디코더 준비 완료 이후로 지연 및 재시도하는 방식으로 정상 노출이 가능합니다.
findings:
1. AV1 비디오 로딩 및 메타데이터 로드 비동기 시퀀스 완료 시점에 실행되는 configureIfNeeded 내의 seek 및 nextFrame()이 플레이어의 opening/buffering 단계와 레이스 상태에 있어 디코더로 전달되지 못해 화면이 갱신되지 않음.
2. requestAV1SoftwarePreviewThumbnail가 별도의 Media 인스턴스를 통해 즉시 썸네일을 요청하지만, 초기 구동 단계에서 libVLC의 디먹싱 준비 미흡으로 0초 위치의 썸네일 생성이 실패하고 av1SoftwarePreviewImage가 nil로 유지됨.
3. VideoPlayerPanelView는 !isPlaying 상태에서 av1SoftwarePreviewImage가 nil인 경우 라이브 VLC 뷰를 노출하므로, 플레이어의 실제 표면(VideoView)에 첫 프레임이 렌더링되도록 웜업하는 것이 가장 근본적인 해결책임.
defer:
- 웜업 재생 중 발생할 수 있는 순간적인 오디오 유출 방지를 위해 무음(muted) 설정 보장 필요.
덱스 확인 포인트:
- AV1SoftwarePlaybackController.swift 내 configureIfNeeded에서 isPlaying == false인 경우 play()를 수행하고 이벤트를 구독하여 첫 비디오 출력 감지 시점에 pause & seek 하도록 구조 변경.
- ContentViewModel+AV1SoftwarePlayback.swift의 requestAV1SoftwarePreviewThumbnail를 플레이어 준비 완료 시점으로 지연 실행.
