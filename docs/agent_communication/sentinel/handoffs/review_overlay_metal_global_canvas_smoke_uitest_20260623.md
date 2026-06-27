DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Fixture Truth)
범위: Overlay Metal global canvas UI smoke
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)

결론:
`AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 및 `AISS_TIMELINE_RENDER_BACKEND=metal` 조합 하에서 global canvas scrub smoke UITest를 추가할 때, 기존 키보드 유지 테스트와의 중복을 피하고 **(1) 렌더러 백엔드 실증 확인, (2) 패스스루 후 스크롤 변위 실측, (3) 렌더 패킷 무결성**이라는 3대 최소 검증 포인트로 한정하여 테스트를 설계해야 합니다.
또한 시뮬레이터 터치 해상도의 한계 및 silent fallback(SwiftUI 레거시로 자동 후퇴)으로 인한 **거짓 확신(False Confidence) 위험**을 차단하기 위해, 메트릭 로그 필드를 Assert 문에 강결합해야 합니다.

findings:

### 1. Smoke UITest 최소 검증 포인트 (Minimum Verification Points)
기존의 복잡한 키보드 포커스 감사 흐름과 격리된, 순수 오버레이 패스스루 및 메탈 렌더링 smoke 검증을 위한 핵심 3대 항목입니다.
*   **백엔드 활성화 증적 검사 (Backend Verification)**:
    *   테스트 시작 시 환경 변수(`AISS_TIMELINE_RENDER_BACKEND=metal`)가 정상 주입되었는지 확인하기 위해, 최초 렌더링 후 방출된 `timeline_render_packet_sample` 로그의 `render_backend` 필드가 정확히 `metal`로 기록되었는지 Assert 검사합니다.
*   **패스스루 뷰포트 스크롤 실측 (Pass-Through Scroll Verification)**:
    *   글로벌 캔버스(`.globalCanvas`) 드래그 시 터치 이벤트가 캡처되지 않고 정상 통과했음을 증명하기 위해, 드래그 전후의 뷰포트 가로 오프셋 변위(Layout contentOffsetX)의 변화값을 실측하여 변위가 유효하게 변경되었는지 확인합니다.
*   **렌더 패킷 프레임 무손상 검사 (Render Packet Health)**:
    *   드래그 동작이 수행되는 도중과 직후에 Metal surface에 TDR GPU 크래시나 프레임 갱신 락(lock)이 발생하지 않았음을 입증하기 위해, `missed_frames` 수가 비정상적으로 누적되지 않고 draw가 유지되는지 검증합니다.

### 2. 거짓 확신 (False Confidence) 위험 요소 및 방어책
*   **환경변수 인젝션 실패 및 Silent Fallback 위험**:
    *   *위험*: Metal 초기화 실패 또는 기능 플래그 오류 시, 앱이 경고 없이 레거시 SwiftUI 경로로 자동 롤백(Silent Fallback)되어 테스트가 성공으로 통과할 수 있습니다. 이 경우 메탈 오버레이를 테스트했다고 오판하게 됩니다.
    *   *방어책*: `AutomationLogger`에서 `render_backend == "metal"` 로그 필드를 검사하는 정적 검증 단계를 반드시 UITest 코드 최상단에 삽입해야 합니다.
*   **저해상도 XCUI Drag API와 실기기 ProMotion 120Hz 주사율의 괴리**:
    *   *위험*: `scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)` API는 시뮬레이터 마우스 이벤트를 에뮬레이션하므로 주사율이 극히 낮습니다(초당 10~20회 터치 틱). 이로 인해 실제 iPad Pro 120Hz ProMotion 기기나 Pencil 터치(240Hz)에서 발생하는 고주파 틱에 의한 프레임 드랍 병목 및 데드락이 감지되지 않고 무사통과할 수 있습니다.
    *   *방어책*: UITest는 기능 패스스루 유효성 검증용으로만 활용하고, 성능 검증은 실기기 ProMotion 120Hz 프로파일링 로그를 독립적으로 확인해야 함을 명시합니다.
*   **macOS Metal 에뮬레이터의 Sandbox 관용도 차이**:
    *   *위험*: macOS의 Metal 에뮬레이션은 백그라운드 전환 시 GPU 리소스 릴리즈 누락으로 인한 Apple Silicon iPad의 TDR(Timeout Detection and Recovery) 하드웨어 크래시를 시뮬레이터에서 잡아내지 못합니다.
    *   *방어책*: 백그라운드 진입 후 포그라운드 복귀 시퀀스를 UITest에 포함하되, 최종 TDR 안정성 통과는 실기기 테스트 배포 증거로만 종결지어야 합니다.

---

### 3. 제안하는 Smoke UITest 코드 명세 (Draft)

```swift
@MainActor
func testTimelineUIKitOverlayMetalGlobalCanvasScrubSmoke() throws {
    let app = launchAppWithLocalFixture(
        extraEnvironment: [
            "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "1",
            "AISS_TIMELINE_RENDER_BACKEND": "metal",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1"
        ]
    )

    let globalCanvas = app.descendants(matching: .any)
        .matching(identifier: "panel.global_canvas")
        .firstMatch
    XCTAssertTrue(globalCanvas.waitForExistence(timeout: 5))

    // 1. Backend Assert: 실제로 Metal 렌더러가 작동 중인지 로그로 확인
    assertTimelineActiveBackendIsMetal(step: "smoke-init")

    // 2. Drag/Scroll: 글로벌 캔버스 스크롤 드래그 수행
    let startPoint = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
    let endPoint = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))

    let initialOffsetX = currentViewportContentOffsetX(app)
    startPoint.press(forDuration: 0.1, thenDragTo: endPoint)
    let postOffsetX = currentViewportContentOffsetX(app)

    // 3. Pass-Through Assert: 터치가 통과되어 가로 스크롤 변위가 발생했는지 확인
    XCTAssertNotEqual(initialOffsetX, postOffsetX, "Touch overlay blocked SwiftUI viewport scroll")

    // 4. Render Health Assert: 드래그 중 missed_frames 유무 검사
    assertNoCriticalFrameDropsDuringScrub(step: "smoke-post-scrub")
}
```
