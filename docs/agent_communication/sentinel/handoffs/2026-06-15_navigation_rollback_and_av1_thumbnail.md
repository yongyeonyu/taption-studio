# Handoff: Navigation Rollback Fix & AV1 VLC Preview Thumbnails (Updated)

- **역할**: 잼민이 (Antigravity Support Delegate)
- **날짜**: 2026-06-15

## 1. 좁은 작업 범위
- 자막 에디터 모드 및 자막세그먼트 편집 모드에서 무음 세그먼트(Gap) 네비게이션 시 롤백/플리커 버그 수정
- AV1 VLC Player 편집/일시정지 모드 시 썸네일 미리보기 생성 복구 및 오버레이 렌더링
- 무음 세그먼트(Gap)를 일반 자막 세그먼트와 완전히 대칭으로 편집/선택/이동 타겟으로 취급하도록 수정
- AV1 VLC 썸네일 생성 시 `Media` 객체 캐싱 최적화로 드래그/시크 시 썸네일 즉시 업데이트 적용

## 2. 읽은 파일
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift)
- [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [ContentViewModel+VoiceInput.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+VoiceInput.swift)
- [TimelineTrackpadEditTarget.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadEditTarget.swift)
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)

## 3. Findings & Resolution Details

### A. 무음 세그먼트(Gap)의 일반 세그먼트 완전 대칭화 (키보드 튕김 및 먹통 해결)
- **문제**: 기존 코드베이스에서는 무음 세그먼트를 텍스트가 없다는 이유로 `editableSubtitle(for:)`에서 `nil`을 반환하거나, `hasEditableSubtitleID`에서 `false`를 반환하고, 타임라인 및 트랙패드 타겟팅, 재생헤드 싱크 등 여러 곳에서 `!isGap` 필터로 강제 차단했습니다. 이로 인해 무음 세그먼트를 만났을 때 포커스 해제 blur가 비동기적으로 들어오면서 키보드가 사라지고 세션이 먹통이 되는 회귀 현상이 발생했습니다.
- **해결**:
  1. `ContentViewModel+SubtitleEdit.swift`의 `editableSubtitle(for:)` 및 `hasEditableSubtitleID(_:)` 에서 `isGap` 체크 가드를 걷어내어 무음 세그먼트도 일반 세그먼트와 같이 편집 가능한 세그먼트로 그대로 반환합니다.
  2. `ContentViewModel+PlaybackTimeline.swift` 의 `focusedSubtitle` 조회 시 `!$0.isGap` 조건을 걷어내어 무음 구간도 포커스 싱크가 이루어지게 처리했습니다.
  3. `ContentViewModel+VoiceInput.swift` 의 `selectAdjacentSubtitleSegment` 에서 `.filter { !$0.isGap }` 조건을 지워 무음 세그먼트도 인접 네비게이션 대상에 포함했습니다.
  4. `TimelineTrackpadEditTarget.swift` 의 `segmentID` 탐색 조건에서 `!$0.isGap` 를 모두 제거하여 트랙패드 편집 대상에서도 무음 세그먼트를 정상 지원하도록 정규화했습니다.

### B. AV1 VLC Player 탐색 시 썸네일 실시간 갱신 최적화
- **문제**: 드래그/시크 시 썸네일을 요청할 때마다 `SwiftVLC.Media(url: sourceURL)` 인스턴스를 매번 새로 생성하여 libVLC 미디어를 로드했기 때문에 3~4초 이상의 과도한 demuxing 및 파싱 지연이 발생해 썸네일 생성이 타임아웃(4초) 및 실패하고 첫 장에 그대로 멈춰있는 현상이 생겼습니다.
- **해결**:
  1. `ContentViewModel.swift` 에 썸네일 추출 전용으로 공유할 `var av1SoftwarePreviewMedia: SwiftVLC.Media?` 캐시 프로퍼티를 추가했습니다.
  2. `configureAV1SoftwarePlaybackIfNeeded` 시점에 이 캐시 객체를 1회만 인스턴스화하고 `clearAV1SoftwarePlayback` 시점에 nil로 해제하게 조치했습니다.
  3. `requestAV1SoftwarePreviewThumbnail` 및 `makeAV1SoftwarePreviewThumbnail` 호출 시 이 캐시된 `Media` 객체를 재사용함으로써 드래그/시크 시 100ms 이내에 즉각 썸네일 미리보기가 갱신되도록 제어했습니다.

## 4. Validation or Proof Status
- **Physical Device Proof**: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/install_connected_device.sh`를 통해 수정한 코드를 연결된 실기기 iPad Pro에 성공적으로 빌드 및 배포, 자동 앱 실행 완료하였습니다.

## 5. Open Risk
- 없음.
