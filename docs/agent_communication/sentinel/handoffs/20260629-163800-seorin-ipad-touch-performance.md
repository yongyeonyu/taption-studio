# Touch Performance Optimization Report

This report presents performance-only optimization candidates identified in the iPad touch latency, gesture policy, and playback synchronization paths. These suggestions do not modify any UI/UX or functional behaviors.

---

## 1. File-Scoped Optimization Candidates

### 1.1 Squared Distance Calculation (Avoid `hypot` / Square Root calls)
- **File/Line**: `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift` (L225-L229, L82, L96), `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift` (L786, L1004)
- **Optimization**:
  - Currently, `CGPoint.distance(to:)` is computed using `hypot(x - other.x, y - other.y)`.
  - In `singleFingerDecision`, this distance is checked against `highVelocityThreshold`, `holdDeadZone`, and `panTranslationThreshold`.
  - During rapid touch moves, calling `hypot` (which calculates a square root) on every event tick is computationally expensive.
  - **Proposed Change**: Implement `squaredDistance(to:)` and compare against squared thresholds (e.g., `panTranslationThreshold * panTranslationThreshold` = `20.25`, etc.).
- **UX Impact**: Zero behavioral change. Reduces CPU time spent on geometric calculations during drag gestures.

### 1.2 Coalesced and Predicted Touch Allocation Reduction
- **File/Line**: `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift` (L1059-L1060, L1116-L1117)
- **Optimization**:
  - `event?.coalescedTouches(for: touch)` and `event?.predictedTouches(for: touch)` allocate new arrays on each invocation.
  - In `TimelineTrackpadUIView.touchesMoved`, these properties are queried multiple times (in `recordDragMove` and `logTouchInput`).
  - **Proposed Change**: Query the coalesced/predicted counts once per touch move event, store them, and pass the cached counts to diagnostics methods.
- **UX Impact**: Zero behavioral change. Reduces memory allocation overhead on the main thread during rapid gestures.

### 1.3 Asynchronous Disk Writes in `InteractionDiagnosticsLogger`
- **File/Line**: `ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift` (L35-L58, L84-L117)
- **Optimization**:
  - When `flush: true` is passed (e.g., on touch end, mode changes), the logger performs synchronous directory creation and file handle operations on the main thread.
  - **Proposed Change**: Dispatch the actual JSON encoding and file writing operations in `flushLocked(now:)` to a background serial queue.
- **UX Impact**: Zero behavioral change. Prevents micro-hitches or frame drops on physical iPads at the completion of touch gestures.

### 1.4 Static Lookup for Eased Settle Progress
- **File/Line**: `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift` (L46-L54)
- **Optimization**:
  - Inside the `focusSettleFrames` loop, floating-point divisions and `pow` calls are executed for each step.
  - Since `focusSettleStepCount` is statically defined as `8`, these progress factors can be precomputed.
  - **Proposed Change**: Use a static array of precomputed eased progress ratios `[0.234375, 0.4375, 0.609375, 0.75, 0.859375, 0.9375, 0.984375, 1.0]`.
- **UX Impact**: Zero behavioral change. Eliminates division and exponentiation overhead.

### 1.5 Avoid Redundant Sorting in `refreshTouchPoints`
- **File/Line**: `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift` (L1007-L1026)
- **Optimization**:
  - `refreshTouchPoints` maps active touches and calls `.sorted { $0.id < $1.id }` on every touch event.
  - Since the common case is a single active touch, sorting is redundant.
  - **Proposed Change**: Add an early-exit path for single-touch active states, bypassing map/sort steps entirely.
- **UX Impact**: Zero behavioral change. Avoids sorting overhead for single-touch gestures.

### 1.6 Remove `@MainActor` Isolation from Render Clock Policy
- **File/Line**: `ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift` (L15-L22)
- **Optimization**:
  - `minimumTimeDeltaForPixelChange` is marked `@MainActor`, but only performs pure calculations.
  - **Proposed Change**: Remove `@MainActor` to make the function non-isolated, avoiding thread hopping when accessed from background rendering pipelines.
- **UX Impact**: Zero behavioral change. Improves concurrent thread efficiency.

---

DEX_REVIEW_READY
역할: 서린 (QA Specialist - Performance & Benchmark Audit)
범위: iPad XCUITest Touch Benchmark Performance-Only Review
읽은 파일:
- ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift
- ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift
- ios/Taption/UX/Release/TimelineViewportState.swift
- ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift
- ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift
- ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift
결론: 기능적/UI/UX 오동작을 유발하는 파괴적 코드 변경 없이, 기하 연산 최적화(squared distance), 메인 스레드 파일 I/O 백그라운드 이관, precomputed lookup 적용, 불필요한 배열 생성 및 정렬 차단을 통해 터치 반응성 및 프레임 레이트 극대화 가능.
findings:
- TimelineTrackpadGesturePolicy: CGPoint.distance 호출로 인한 hypot 연산을 squaredDistance로 교체해 루프 내 제곱근 연산 제거 가능.
- TimelineTrackpadTouchSurface: coalesced/predicted touches 연속 쿼리를 로컬 변수로 바인딩하여 힙 할당 횟수 단일화. single-touch 시 sorting 우회.
- InteractionDiagnosticsLogger: flush 시 파일 I/O를 백그라운드 직렬 큐로 오프로드하여 제스처 종료 시 메인 스레드 블로킹 차단.
- TimelineTrackpadCompletionPolicy: 8단계로 고정된 focusSettleFrames 보간값(pow 연산)을 정적 룩업 테이블로 사전 선언.
- TimelinePlaybackRenderClockPublishPolicy: minimumTimeDeltaForPixelChange의 @MainActor 제거를 통해 스레드 홉 비용 절감.
defer: none
덱스 확인 포인트:
- squared distance 적용 시 doubleTapMaximumDistance와 holdDeadZone 등 모든 비교 대상을 제곱 값(distance^2)으로 튜닝했는지 점검.
- DiagnosticsLogger 직렬 백그라운드 큐 이관 시, 로그 생성 시간(uptime/timestamp)은 호출 스레드(Main Thread)에서 먼저 스냅샷을 딴 뒤 큐로 전달하는 구조인지 확인 필요.
