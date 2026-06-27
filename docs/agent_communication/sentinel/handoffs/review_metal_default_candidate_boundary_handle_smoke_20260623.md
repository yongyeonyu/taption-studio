DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: Metal default-candidate boundary handle smoke
읽은 파일:
- [PlayheadSnapInteractionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/PlayheadSnapInteractionUITests.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)

결론:
2D Metal Renderer와 UIKit Input Overlay 조합 하에서 다이아몬드/화살표 경계 핸들을 UIKit Overlay가 정상적으로 가로채서 처리하는지 검증하는 UI smoke 테스트를 구성할 때, **(1) XCUI의 accessibility tree 관통 현상, (2) 보이지 않는 크롬(showsVisualChrome=false) 탭 성공 오류, (3) 드래그 진행 중 캡처 타겟 유지 락(Capture Lock) 유실** 등 3가지 치명적인 거짓 확신(False Confidence) 위험 요소를 확인했습니다.
이를 차단하기 위해 단순히 제스처 완료 여부만 Assert하지 말고, 드래그 진행 중 방출된 `timeline_input_overlay_sample` 로그의 `target_kind == "boundary_handle"` 및 `behavior` 매핑 필드를 강결합Assert해야 합니다.

findings:

### 1. 주요 거짓 확신 (False Confidence) 위험 분석

*   **XCUI의 Accessibility Tree 관통에 의한 캡처 오진 위험**:
    *   *현상*: XCUIElement는 화면의 레이아웃 위계와 무관하게 접근성 계층을 기반으로 Bounding Box 좌표를 찾아 OS 터치를 주입합니다. 만약 UIKit Input Overlay의 `hitTest`가 유실되어 실제 터치가 SwiftUI로 그냥 통과(pass-through)했더라도, SwiftUI 핸들의 제스처가 이를 처리하므로 드래그는 정상 동작하여 테스트가 성공(pass)합니다.
    *   *위험*: 개발자는 "UIKit Overlay가 터치를 정상적으로 캡처해서 전달했다"고 착각하지만, 실제로는 SwiftUI 레거시 경로가 터치를 가로챈 채 동작하는 False Confidence가 유발됩니다.
    *   *해결책*: UITest 시나리오 내에서 `AutomationLogger`의 버퍼를 조회하여, 해당 드래그 좌표 샘플의 `timeline_input_overlay_sample` 로그 내 `target_kind`가 실제로 `boundary_handle`로 마킹되어 오버레이단에서 캡처되었음을 강결합Assert해야 합니다.
*   **On-Demand 크롬 오프셋 및 비가시성(Invisible) 탭 성공 위험**:
    *   *현상*: On-Demand chrome 최적화 정책에 의해 선택 해제된 자막의 다이아몬드는 화면에서 사라지지만, XCUIElement는 가시성 제약 없이 이를 찾아내어 터치를 주입해 테스트를 통과시킵니다.
    *   *위험*: 사용자는 볼 수도 없고 만질 수도 없는 다이아몬드 핸들이 테스트에서는 탭되어 작동하므로 실기기 조작성 검증이 유실됩니다.
    *   *해결책*: 드래그 대상 엘리먼트(`handle.diamond.end` 등)가 존재(`exists`)할 뿐만 아니라, 실제 렌더링된 가시 상태(`isHittable == true`) 및 `accessibilityValue == "selected"` 상태를 선행 단정(Assert)한 후에 드래그 코디네이트를 수행하도록 가드해야 합니다.
*   **드래그 이동 중 캡처 타겟 이탈(Target Drift) 위험**:
    *   *현상*: 화살표 핸들을 터치하여 드래그하는 도중, 손가락이 y축 또는 x축 톨러런스를 미세하게 벗어나면 실시간 힛테스트 결과가 `.segment` 또는 `.none`으로 변질될 수 있습니다.
    *   *위험*: 드래그 진행 중간에 캡처 타겟의 소유권이 타임라인 뷰포트나 세그먼트로 넘어가 드래그가 도중에 끊기거나 뷰포트가 갑자기 스크롤되는 회귀가 발생합니다.
    *   *해결책*: 터치 릴리즈(`.ended`) 전까지 방출되는 연속적인 `timeline_input_overlay_sample` 로그들에서 `target_kind`가 `boundary_handle`로 일관되게 락인(Capture Lock)되어 유지되는지 시퀀스Assert로 가드해야 합니다.

---

### 2. 덱스 검증 가이드 및 확인 포인트 (DEX Action Gate)

*   **Assert Captured Event Log Integration**:
    *   UITest 내 드래그 완료 후, 최신 로그를 파싱해 `target_kind == "boundary_handle"` 필드 존재 여부를 XCTAssert로 검증함으로써 XCUI 관통 오진을 선제 차단.
*   **isHittable & Selected Value Guard**:
    *   드래그 전 반드시 `XCTAssertTrue(endDiamond.isHittable)` 및 `XCTAssertEqual(endDiamond.value as? String, "selected")` 가드를 통과하도록 고정하여 온디맨드 크롬 가시성 상태와 동기화.
*   **Log Sequence Capture Lock Assert**:
    *   드래그 도중에 방출된 `touchesMoved` 로그들의 `target_kind`가 중도에 `.none` 또는 `.segment`로 튕기지(Drift) 않고 락되어 유지되는지 시퀀스 검증.
