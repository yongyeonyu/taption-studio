DEX_REVIEW_READY
역할: 한결
범위: release-critical refactor audit next slice
읽은 파일:
- `ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `docs/planning_queue/ACTION_ITEMS.md`
- `docs/planning_queue/lesson_n_learned.md`
- `docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md`

결론:
AV1HEVCTranscodingService, VideoTimelinePanels, EditorCanvasView의 3대 타겟 컴포넌트에 대해 상태 소유권, 메모리 및 타이머 생명주기 누수, 비동기 레이스 관점의 감사를 진행하여 3가지 주요 패치 후보를 도출하고 Release/Common/Beta 계층 경계 흐림 이슈를 분석했습니다.

findings:
1. **`AV1HEVCTranscodingService` Concurrency & Leak Risk (High)**
   - **동시성 레이스**: `AV1HEVCTranscodingService`가 `final class`이며 `@MainActor`나 Actor 격리가 지정되지 않았음에도 `lastFailureContext`, `activeExportSession`, `activeOutputURL` 등의 뮤터블 상태를 인스턴스 멤버로 가집니다. `ContentViewModel` 및 백그라운드 태스크에서 동시 호출될 경우 상태 오염 레이스가 유발될 위험이 큽니다.
   - **임시 파일 디스크 누수**: `finalizeAV1VideoOnlyOutputIfNeeded` 등 최종 단계나 오디오 Composition 믹스 중 실패가 throw되어 `transcode()` 외부로 탈출할 때, `defer { clearActiveTranscodeState() }`에 의해 active 상태는 nil이 되나 `discardActiveOutputFile()` 호출이 누락되어 부분 생성된 임시 `outputURL` 파일이 정리되지 않고 디스크에 누출됩니다.

2. **`VideoTimelinePanels` 내 `TimelineDragPreviewClock` CADisplayLink Busy-Loop Risk (Medium)**
   - **Busy-Loop / CPU 누수**: `TimelineDragPreviewClock`이 `CADisplayLink`를 구동할 때 TargetProxy를 통해 weak target으로 참조 주기를 해제했으나, Clock을 소유한 SwiftUI 뷰가 disappear될 때 명시적으로 `stop()` 또는 `invalidate()`를 확실하게 보장하지 않으면, 시뮬레이터나 프리뷰 재생성/전환 시 이전에 스케줄러 run loop에 들어간 `CADisplayLink` 인스턴스들이 해제되지 않은 채로 백그라운드에서 공회전(Busy-Loop)할 위험이 높습니다.

3. **`EditorCanvasView` 내 `textInputNavigationController` Struct-Capture & Lifecycle Risk (Low-Medium)**
   - **메모리 캡처 누수**: `EditorCanvasView` body가 평가(재렌더링)될 때마다 `updateTextInputNavigationClosures()`를 거쳐 `self`(Struct Copy)를 캡처하는 클로저를 `@StateObject` 속성에 반복 할당하고 있습니다. Struct value 캡처 특성상 직접적인 Retain Cycle은 면하더라도 불필요하게 stale 뷰 정보가 메모리에 linger하거나 warning을 유발할 수 있습니다. `onDisappear`에서 clean-up이 이루어지나, SwiftUI 렌더링 틱 도중의 캡처 누적 리스크가 존재합니다.

4. **Release / Common / Beta 경계 흐림 (Gating Risk)**
   - `Core/Release/Media/`에 위치한 `AV1HEVCTranscodingService.swift`가 Beta/Export 폴더의 기능인 `AVAssetExportSessionFeasibility.swift` (`makeExportComposition` 등)를 직접 호출 및 참조하고 있습니다. 릴리즈 빌드 단계에서 Beta 모듈 제외 시 빌드 파이프라인 컴파일 에러를 유발하므로 계층 분리가 모호한 상태입니다.

defer:
구현 픽스는 이번 slice에서 배제하며, 다음 덱스(Codex)의 패치 승인 및 지시 후에 이행합니다.

덱스 확인 포인트:
- `AVAssetExportSessionFeasibility`의 Composition 생성 로직을 Common/Release 계층으로 이동시키거나 facade 패턴을 경유하여 `AV1HEVCTranscodingService`가 Beta 계층을 직접 의존하지 않도록 분리할지 여부.
- `AV1HEVCTranscodingService`를 `@MainActor`로 격리하거나 완전한 stateless `actor`로 전환하여 thread-safe를 확보할지 여부.

---

### 실제 패치 후보 3개 및 세부 검증 계획

#### [패치 후보 1] AV1HEVCTranscodingService 실패 탈출 시 임시 파일 정리 보장 및 Actor 격리 패치
- **위험도**: High
- **목표**:
  - `transcode` API 내 `catch` 블록 또는 최종 탈출 지점에서 `discardActiveOutputFile()` 호출을 보장하여 임시 H.265 파일 누출을 차단합니다.
  - 클래스 자체에 `@MainActor`를 명시하거나 actor로 전환하여 동시 호출 시의 레이스 컨디션을 방지합니다.
- **검증 명령**:
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' build -quiet`

#### [패치 후보 2] SubtitleSegmentsPanelView disappear 시 TimelineDragPreviewClock 명시적 stop() 보장
- **위험도**: Medium
- **목표**:
  - `SubtitleSegmentsPanelView`가 `onDisappear` 될 때 또는 부모 컨테이너가 닫힐 때 `callbacks.onCancelTimelineDragClock` 등을 통해 `dragPreviewClock.stop()`을 명시적으로 호출하도록 보장합니다.
- **검증 명령**:
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' build -quiet`

#### [패치 후보 3] EditorCanvasView closures setup을 View Life Cycle(onAppear)로 이관 및 격리
- **위험도**: Low-Medium
- **목표**:
  - `body` 재평가 루프 내에서 매번 클로저를 재등록하지 않도록 `onAppear` 시점에 `textInputNavigationController`의 콜백들을 바인딩하고, `onDisappear` 시점에 확실히 `clearLifecycleCallbacks()`를 호출하도록 격리합니다.
- **검증 명령**:
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' build -quiet`
