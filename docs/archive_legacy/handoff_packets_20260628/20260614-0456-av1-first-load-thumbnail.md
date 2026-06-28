DEX_REVIEW_READY
역할: 서린 (QA / False confidence / Fixture truth)
범위: AV1 first-load thumbnail missing before playback
일시: 2026-06-14 04:56

읽은 파일:
- [AV1SoftwarePlaybackController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1SoftwarePlaybackController.swift)
- [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [PlaybackSeekPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlaybackSeekPolicyTests.swift)

결론:
* **원인**:
  1. **SwiftVLC.Media 비동기 파싱 warm-up 누락**: `makeAV1SoftwarePreviewThumbnail` 함수는 `Media(url: sourceURL)`을 새로 생성하자마자 즉시 `.thumbnail(...)`을 요청합니다. libVLC 및 SwiftVLC 엔진은 백그라운드에서 미디어를 비동기 파싱하므로, 오디오/비디오 트랙 정보 등이 정상적으로 분석 완료(Parsing State가 parsed 상태)되기 전에는 썸네일 생성이 에러를 반환하며 즉시 실패할 수 있습니다.
  2. **0ms (첫 프레임) Keyframe 디코더 warm-up 및 4초 타임아웃 지연**: 비디오 로딩 직후 첫 썸네일 요청 시 `videoState.currentTime`이 0이므로, `candidateMilliseconds`의 최우선 후보로 `0ms`가 전달됩니다. 하지만 libVLC 소프트웨어 디코더가 Warm-up 되지 않은 상태에서 `0ms` 영역의 정확한 프레임 스냅샷을 따려고 하면, 디코더 내부에서 스틸 상태로 락(lock)이 걸리거나 생성을 실패하며 대기하게 됩니다. `thumbnail` 호출에 지정된 `timeout: .seconds(4)`가 너무 길게 설정되어 있기 때문에, `0ms`에서 실패하는 4초 동안 태스크가 블락되고, 그 이후의 복구 후보(`100ms`, `200ms` 등)로 빠르게 전이하지 못해 결과적으로 썸네일 수급 자체가 취소되거나 화면이 까만 상태로 남게 됩니다.

findings:
#### 🛠 가장 작고 안전한 해결 방법 (Smallest Safe Fix - Draft)

VLC 미디어가 충분히 로드 및 파싱될 때까지 기다릴 수도 있으나, 가장 빠르고 부작용이 적은 방법은 **비디오 극초반(0ms) 썸네일 요청 시의 타임아웃을 극도로 낮추거나, 초기 로딩용 썸네일(media_open)에 한하여 0ms 대신 Keyframe과 I-frame 디코딩이 보장되는 100ms 지점을 첫 후보로 시도하게끔 candidate 선출 순서를 튜닝**하는 것입니다.

**1. [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift#L165-L187) 수정안 (Candidate 시간 선택 조정):**
`av1SoftwarePreviewThumbnailCandidateMilliseconds`에서 `0ms` 극초반(예: 0~50ms 미만) 요청인 경우, 0ms를 첫 후보로 삼지 않고 `100ms`를 가장 먼저 시도하거나, 0ms 후보 시도의 타임아웃만 짧게 끊어가도록 개선합니다.
또는 `makeAV1SoftwarePreviewThumbnail` 내부에서 미디어 썸네일 타임아웃을 현재의 일괄 `4`초에서 `1`초 미만(예: `500`ms)으로 조정하여, 0ms가 먹통이 되더라도 다음 후보(`100ms`)로 즉각(0.5초 이내) 폴백하도록 설정합니다.

```diff
     private static func makeAV1SoftwarePreviewThumbnail(
         sourceURL: URL,
         candidateMilliseconds: [Int64],
         width: Int
     ) async throws -> (data: Data, milliseconds: Int64) {
         var lastError: Error?
         for milliseconds in candidateMilliseconds {
             do {
                 let media = try SwiftVLC.Media(url: sourceURL)
+                // Set a tighter timeout (e.g., 500ms) for initial software warm-up failures
+                // so we don't hang for 4 seconds on stale 0ms requests.
                 let data = try await media.thumbnail(
                     at: .milliseconds(milliseconds),
                     width: width,
                     height: 0,
                     crop: false,
                     seekMode: .precise,
-                    timeout: .seconds(4)
+                    timeout: .milliseconds(500)
                 )
                 return (data, milliseconds)
             } catch {
                 lastError = error
             }
         }
```

그리고 `av1SoftwarePreviewThumbnailCandidateMilliseconds` 함수도 `requestedMilliseconds`가 0일 때 `100ms`를 우선순위의 앞으로 배치하거나, 또는 sequence 상 0ms의 문제 가능성을 감안하여 다음과 같이 수정할 수 있습니다.
```diff
     static func av1SoftwarePreviewThumbnailCandidateMilliseconds(
         requestedMilliseconds: Int64,
         fps: Double,
         duration: TimeInterval
     ) -> [Int64] {
         let durationMilliseconds = Int64((max(0, duration) * 1000).rounded())
         let normalizedFPS = FrameClockSync.normalizeFPS(fps)
         let firstFrameMilliseconds = max(1, Int64((1000.0 / normalizedFPS).rounded()))
-        var rawCandidates = [
-            max(0, requestedMilliseconds),
-            max(0, requestedMilliseconds + firstFrameMilliseconds)
-        ]
-        if requestedMilliseconds <= Self.av1SoftwarePreviewThumbnailFallbackMilliseconds {
-            rawCandidates.append(Self.av1SoftwarePreviewThumbnailFallbackMilliseconds)
-        }
+
+        var rawCandidates: [Int64] = []
+        if requestedMilliseconds <= 50 {
+            // If requesting the absolute beginning, try 100ms (fallback point) first
+            // since 0ms frequently fails or hangs on decoder warm-up.
+            rawCandidates = [
+                Self.av1SoftwarePreviewThumbnailFallbackMilliseconds,
+                max(0, requestedMilliseconds + firstFrameMilliseconds),
+                max(0, requestedMilliseconds)
+            ]
+        } else {
+            rawCandidates = [
+                max(0, requestedMilliseconds),
+                max(0, requestedMilliseconds + firstFrameMilliseconds)
+            ]
+        }

         var seen = Set<Int64>()
         return rawCandidates.compactMap { candidate in
```

defer:
* 없음 (구현 패치는 덱스에 양도)

덱스 확인 포인트:
* 0ms 썸네일 획득 실패 시, 4초 대기가 미치는 UI 먹통/검은화면 문제의 임계점을 파악하고, `timeout`을 `500ms` 수준으로 압축하는 것에 대한 동의 여부.
* `media_open` 시점에 극초반 프레임 대신 `100ms` 지점의 프레임을 첫 썸네일 후보로 우선 매핑함으로써 warm-up 이슈를 우회하는 방법의 안전성 검토.
