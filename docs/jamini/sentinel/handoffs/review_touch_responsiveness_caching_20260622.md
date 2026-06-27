DEX_REVIEW_READY

# Touch Responsiveness Planning — TimelineTrackpadView, TimelineViewportCanvas, and SubtitleGlobalCanvasView

## 1. Do-Not-Change Guardrails (변경 불가 영역)
- **타임라인 및 터치위젯 핵심 구조**: `TimelineTrackpadView.swift`, `TimelineViewportCanvas.swift`, `TimelineViewportState.swift`, `TimelineTrackpadGesturePolicy.swift`, `TimelineTrackpadCompletionPolicy.swift` 내부의 제스처 판단 물리 수식, Aspect Ratio 변환, 그리고 줌 비율에 따른 프레임 매핑 기능은 수정하지 않습니다.
- **자막 스냅 및 경계**: `SubtitleBoundaryDragging.swift`, `SubtitleBoundarySnapping.swift` 등 자막 편집 및 스냅 연산 코어는 건드리지 않습니다.
- **Undo/Redo & 포커스**: `SubtitleEditHistoryFocusResolver.swift` 등의 undo 시 상태 복구와 키보드 강제 포커스 조건은 유지합니다.
- **영어 앱 문구**: 사용자 대면 문구는 무조건 영어로 유지합니다.

## 2. Bottleneck Hypotheses (병목 가설)
- **가설 1: State Churn (SwiftUI View Invalidations)**
  - *원인*: 드래그 중인 매 틱마다 `@State touchPoints` 및 `@Published videoState.currentFrame`이 갱신되며 SwiftUI 전체 뷰 계층의 무효화 및 `body` 재평가를 강제함. 특히 Canvas 렌더링 시 setNeedsDisplay() 호출 빈도가 높으면 PlaybackRenderClock 틱과 경합이 발생하여 프레임 드랍 발생.
  - *해결*: SwiftUI `@State` 대신 UIViewRepresentable이나 UIKit 레벨 (`TouchView`) 내부에서 원시 터치 좌표와 드래그 변위를 임시 변수로 격리(Caching/Decoupling)하고, 드래그가 끝나는 시점(`.ended`)이나 일정 스로틀(Throttling) 단위로만 SwiftUI 바인딩에 전파해야 함.
- **가설 2: 메인 스레드 동기 Logging Overhead**
  - *원인*: `logAutomation` 호출 시 JSON serialization 및 파일 쓰기, 혹은 디버그 Trace 문자열 결합이 메인 스레드에서 제스처 틱과 동기적으로 실행됨.
  - *해결*: 제스처 로깅 처리를 직렬 백그라운드 dispatch queue(`DispatchQueue(label: "com.taption.diagnostics")`)로 비동기 디스패치하고, Debug 가드 블록 외부에서의 JSON 변환 오버헤드를 최소화.
- **가설 3: 이중 캔버스 드로우 및 레이아웃 경합**
  - *원인*: `TimelineViewportCanvas` 내의 `GeometryReader`와 UIKit overlay (`TimelineViewportScrubTouchOverlay`)의 좌표 재매핑 연산이 무거운 뷰 계층 때문에 틱마다 지연 발생.
  - *해결*: GeometryReader proxy.size.width 읽기를 고정된 레이아웃 패스 또는 local cache에서 관리하고, bounds 변화가 없는 한 recalculation을 방지함.

## 3. Safe Patch Sequence (안전한 패치 순서)
1. **로깅 오프로드**: `Diagnostics` 및 `Automation` 로깅 함수 내에서 String interpolation 및 JSON 인코딩을 백그라운드 큐로 비동기 위임.
2. **제스처 캐싱 계층 도입**: `TouchView` Coordinator 내에 `dragActiveState` 및 `touchPoints` 로컬 캐시를 구성하여 틱 단위 SwiftUI 갱신을 차단하고, 의미 있는 Frame 변경이나 `.ended` 시점에만 callback 유발.
3. **DisplayLink 렌더링 경합 완화**: 비디오 재생 중이거나 활성 스크러빙 중일 때의 `TimelinePlaybackRenderClock` 업데이트 임계값을 `0.0001`에서 실질적인 프레임 차이로 살짝 조율.

## 4. Verification & QA Plan (검증 및 QA 계획 - 유진/서린 관점)
- **유진(Interaction Clarity) 관점**:
  - 드래그 스크롤을 시도할 때 손가락의 드래그 변위 속도와 실제 타임라인 스크롤 및 관성(Inertia) 프레임 속도가 지연 없이 1:1로 정확히 비례해야 함.
  - 드래그 릴리즈 후 자막 snap(자막 마그넷 스냅 가이드라인)이 튀지 않고 부드럽게 대상 경계에 안착해야 함.
- **서린(QA/False Confidence Risk) 관점**:
  - `TaptionTests/UX/TimelineViewportStateTests.swift` 및 `TaptionTests/UX/TimelineZoomStateTests.swift` 등의 단위 테스트를 clean build 상태에서 실행하여 핵심 줌/뷰포트 계산의 정합성 검증.
  - 자동화 검증 커맨드:
    ```bash
    xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
    ```
  - 실기기 설치 검증:
    ```bash
    cd ios && Scripts/install_connected_device.sh
    ```
