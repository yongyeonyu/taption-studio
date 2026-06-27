DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Fixture Truth)
범위: Metal default-candidate flag-combination smoke
읽은 파일:
- [TimelineRenderPacketTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineRenderPacketTests.swift)
- [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)

결론:
2D Metal 렌더러와 UIKit Input Overlay, On-Demand handles 최적화 및 Render-Only Drag Preview가 결합된 **Default Candidate (프로덕션 기본 적용 후보)** 조합을 검증할 때, 컴파일러 경고나 silent fallback(SwiftUI 레거시 자동 후퇴)을 방어하기 위해 Unit Test와 UI Test 단에서 **강결합Assert할 핵심 로그/상태 필드 매트릭스**를 규명했습니다.

findings:

### 1. `TimelineRenderPacketTests` (Unit Tests) 내 Assert 필수 상태 필드
코드가 컴파일되고 빌드가 통과하더라도 실질적인 최적화가 유실된 상태(False Confidence)로 마크되는 것을 막기 위한 필수 상태 검증 필드입니다.
*   **`packet.backend == .metal`**:
    *   *목적*: 렌더 백엔드가 `.swiftui`나 `.layer`로 예외 복구(silent rollback)되지 않고 의도대로 메탈이 지정되었는지 단정.
*   **`packet.metrics.swiftUIOverlayNodeEstimate < 10` (최소 노드수 검사)**:
    *   *목적*: `on-demand handles/chrome` 최적화 정책이 정상 작동하여 SwiftUI ZStack 레이어의 마운트 노드 수가 획기적으로 감축(수십~수백 개에서 5~10개 미만)되었음을 보장. (이를 검사하지 않으면 최적화 로직이 파괴되어 노드가 폭증해도 유닛 테스트가 통과하는 허점이 생깁니다.)
*   **`packet.segments[i].usesDashedStroke`**:
    *   *목적*: 드래그 대상 자막 세그먼트에 대해 `usesDashedStroke` 플래그가 정확히 `true`로 설정되어 Metal Vertex Shader에 dashed rect 그리기 모드가 정상 로드되는지 보장.
*   **자막 모델 불변성 (`packet.segments.first?.startFrame == originalFrame`)**:
    *   *목적*: `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1` 하에서 드래그 동작이 발생할 때, 실질적인 `subtitles` DB 원본 프레임 모델은 드래그 완료 전까지 변하지 않고, drag preview primitive만 실시간 업데이트되는지 정합성Assert.

---

### 2. `TaptionUITests` (UI Tests) 내 Assert 필수 로그 필드
UI 스모크 테스트 도중 방출되는 `AutomationLogger` 로그를 Assert하여 런타임 기능 훼손과 가드 무력화를 방지합니다.

| 검증 단계 / 제스처 동작 | 대상 로그 샘플 (`Log`) | 단정할 로그 내 핵심 필드 (`Assert Fields`) |
| :--- | :--- | :--- |
| **렌더링 기동 및 주사율 매핑** | `timeline_render_packet_sample` | *   `render_backend` == `"metal"` (Silent fallback 차단)<br>*   `display_hz` >= `120` (ProMotion 타겟 동작 실증)<br>*   `uses_uikit_timeline_input_overlay` == `true` |
| **터치 힛테스트 개시 및 조작** | `timeline_input_overlay_sample` | *   `phase` == `"began"` / `"moved"` / `"ended"`<br>*   `preview_target_kind` == `"playhead"` 또는 `"boundary_handle"` (타겟 캡처 정합성)<br>*   `commit_location_source` == `"actual"` or `"none"` |
| **자막 경계 드래그 및 late binding** | `input_subtitle_boundary_handle` | *   `behavior` == `"singleEdge"` or `"singleEdgeMove"` (롱프레스 타이머 이관 실증)<br>*   `preserves_keyboard` == `true` (키보드 유지 가드 동작 상태 보증) |

---

### 3. 검증 우회 예방 (Anti-False Confidence Guard)
*   **Assertion 강결합 규칙**:
    *   단순히 "에러 없이 빌드가 끝났다" 또는 "UITest 도중 Crash가 나지 않았다"는 사실만을 성공 증거로 사용해서는 안 됩니다.
    *   반드시 테스트 시나리오 종료 직후, `/tmp/taption-save-ad-check.jsonl` 또는 `Reports/Logs` 디렉토리 하위의 최신 로그 버퍼를 파싱하여, 위 매트릭스에 기재된 `render_backend` 및 `behavior` 필드 일치 여부를 엄격한 `XCTAssertEqual` 또는 `#expect` 매칭으로 종결시켜야 합니다.
