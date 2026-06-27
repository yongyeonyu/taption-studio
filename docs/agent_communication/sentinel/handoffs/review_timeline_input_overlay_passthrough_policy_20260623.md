DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: UIKit timeline input overlay pass-through policy
읽은 파일:
- [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)
- [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
`TimelineInputOverlayView`가 `zIndex(80)`으로 타임라인 최상단을 점유하고 있는 상황에서, UIKit 터치 이벤트를 맹목적으로 소비하면 SwiftUI의 제스처 엔진 및 텍스트 포커스 기능이 마비됩니다.
이를 해결하기 위해 `TimelineInputOverlayUIView` 내부에서 `hitTest(_:with:)`를 오버라이드하여 명확한 조건부 **pass-through(터치 통과) 정책**을 구현해야 합니다. 특히 플레이헤드(.playhead)와 바운더리 핸들(.boundaryHandle) 조작을 제외한 나머지 터치 타겟은 Drag Commit이 완전히 확정되기 전까지 SwiftUI로 넘겨주어(return nil) UI/UX 회귀 위험을 차단해야 합니다.

findings:

### 1. 주요 UI/UX 회귀 위험 분석

*   **자막 편집(Edit Mode) 텍스트/커서 진입 차단 위험**:
    *   *현상*: 사용자가 자막 텍스트 필드를 탭하여 커서를 특정 글자 위치로 이동하거나 텍스트를 드래그 선택하려 할 때, UIKit Overlay가 터치를 캡처하면 SwiftUI의 `TextField`/`TextEditor` 포커스 획득이 불가하여 직접 타이핑이나 커서 제어가 완전히 차단됩니다.
    *   *해결책*: `.segment` 타겟 터치 시, 드래그 픽셀 임계값(예: 8px)을 초과하여 drag commit이 성립하기 전까지는 터치 이벤트를 통과(`return nil`)시켜 SwiftUI 텍스트 인풋이 터치를 수신하도록 해야 합니다.
*   **글로벌 캔버스(Global Canvas) 드래그 및 핀치 줌 먹통 위험**:
    *   *현상*: 타임라인 가로 스크롤(Surface Pan)이나 투핑거 핀치 줌 조작 시, 배경 영역(`.globalCanvas` 또는 `.none`)의 터치를 UIKit Overlay가 캡처해 버리면 타임라인 탐색 및 배율 조절 동작이 먹통이 되는 치명적인 사용성 결함이 유발됩니다.
    *   *해결책*: `.globalCanvas` 및 `.none` 타겟은 무조건 터치를 통과(`return nil`)시켜 SwiftUI 뷰포트 핸들러가 제스처를 처리하도록 유임합니다.
*   **에디터 이탈(Keyboard Dismissal) 탭 감지 실패 위험**:
    *   *현상*: 자막 편집 중 에디터를 닫기 위해 타임라인 빈 공간을 탭했을 때 탭 제스처가 삼켜지면, 키보드 및 팝업창이 화면을 가린 채로 고정되는 포커스 트래핑(Focus Trapping)이 발생합니다.
    *   *해결책*: 빈 공간(`.none`)에 대한 탭 제스처가 SwiftUI 계층의 `onDismissEditingTouch` 콜백으로 안전하게 가 닿을 수 있도록 UIKit Overlay의 캡처 대상에서 제외해야 합니다.

---

### 2. 타겟별 터치 패스스루(Pass-Through) 매트릭스 제안

| 터치 힛테스트 타겟 (`TimelineInputHitTarget`) | 터치 시작 (`touchesBegan` / `hitTest` 진입) | 드래그 이동 (`touchesMoved` / Drag Commit 이후) | 최종 조작 및 릴리즈 (`touchesEnded`) |
| :--- | :--- | :--- | :--- |
| **`playhead`** (플레이헤드) | **캡처 (Capture)**<br>`return self` | **캡처 (Capture)**<br>플레이헤드 스크러빙 수행 | **캡처 (Capture)** |
| **`boundaryHandle`** (자막 경계 핸들) | **캡처 (Capture)**<br>`return self` | **캡처 (Capture)**<br>경계 이동(Trim/Grow) 수행 | **캡처 (Capture)** |
| **`segment`** (자막 세그먼트 바디) | **통과 (Pass-Through)**<br>`return nil` (SwiftUI 포커스 우선) | **조건부 캡처 (Capture)**<br>가로 드래그 거리가 임계값 초과 시 캡처로 전환하여 세그먼트 전체 이동 개입 | **조건부 캡처** |
| **`globalCanvas`** (파형 배경) | **통과 (Pass-Through)**<br>`return nil` | **통과 (Pass-Through)**<br>SwiftUI 스크롤/핀치 유도 | **통과 (Pass-Through)** |
| **`none`** (빈 트랙 공간) | **통과 (Pass-Through)**<br>`return nil` | **통과 (Pass-Through)**<br>SwiftUI 뷰포트 이동 유도 | **통과 (Pass-Through)** |

---

### 3. 덱스(DEX) 구현/적용 가이드라인

*   **`TimelineInputOverlayUIView` 내 `hitTest(_:with:)` 오버라이드 구현**:
    ```swift
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // 1. hitTest를 수행할 renderPacket이 없으면 즉시 통과
        guard let packet = self.packet else { return nil }

        let router = TimelineInputRouter(packet: packet)
        let target = router.hitTest(point, coordinateSpace: inputCoordinateSpace)

        switch target {
        case .playhead, .boundaryHandle:
            // 플레이헤드와 바운더리 핸들은 항상 UIKit Overlay가 캡처
            return self
        case .segment:
            // 드래그가 확실히 시작되기 전에는 텍스트 에디팅 포커스 획득을 위해 통과
            // (세그먼트 이동을 위한 제스처 인식을 별도로 처리하는 Seam 필요)
            return nil
        case .globalCanvas, .none:
            // 배경 스크롤, 핀치, 에디터 해제 탭을 위해 통과
            return nil
        }
    }
    ```

defer:
*   자막 세그먼트 바디(`.segment`) 영역에서 드래그 이동을 캡처로 전환하기 위한 최소 스크롤 임계값(Drag Commit Threshold)을 정의하고, 이를 판별할 수 있는 UIKit `UIGestureRecognizer` 혹은 터치 상태 머신 설계가 후속 마이그레이션 단계에서 진행되어야 합니다.

덱스 확인 포인트:
*   현재 `TimelineInputOverlayUIView`에는 `hitTest(_:with:)` 오버라이드가 없어 모든 터치를 독점적으로 흡수할 여지가 크므로, 위 패스스루 매트릭스에 따른 오버라이드를 추가하는 것이 최우선 마이그레이션 세일런트입니다.
