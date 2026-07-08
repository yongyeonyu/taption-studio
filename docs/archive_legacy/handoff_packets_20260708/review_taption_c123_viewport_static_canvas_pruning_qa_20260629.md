DEX_REVIEW_READY
역할: 서린 (QA skepticism / False confidence analyst)
범위: C123 viewport static canvas pruning QA skepticism
읽은 파일:
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/run_nle_text_visible_playback_probe.sh`
- `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
- `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift`

결론:
- C123 viewport-intersect pruning 구현은 playhead 및 overlay widgets의 배치와 01.00.15 width/alignment 계약을 깨지 않고 안전하게 격리되어 작동함을 확인했습니다.
- 하지만 자동화 검증의 C123 evidence gate에는 치명적인 **False Confidence(오탐/미탐)** 위험 요인이 있습니다. pruning이 너무 과도하게 작동하여 타임라인 배경이 100% 누락(drawn_surface_count = 0)되는 버그가 발생해도, 현재 analyzer는 이를 완벽한 pruning 성공으로 판정해 통과시킵니다.
- 실기기 검증 시 이를 감지하기 위해 `drawn_surface_count`가 0이 아닌 유효한 값을 갖는지 로그와 지표에서 직접 확인해야 하며, 누락된 unit testability 구조를 개선하고 math edge case unit test를 수동 보완해야 합니다.

findings:
1. **01.00.15 playhead/widget 계약 보존 여부 검토**:
   - `SubtitleSegmentTrackViewportStaticCanvasLayer`가 그리는 static background surface에만 pruning 필터링이 적용됩니다 (`c123ViewportStaticFillSurfaces`).
   - playhead 선, body, tail 및 attached widgets(time frame widget, subtitle preview widget) 등은 독립된 view 레이어(`TimelinePlayheadOverlayView` 및 `TimelineViewportCanvas`)에서 `TimelineViewportLayout` 계산에 기반해 완전히 별도로 렌더링되고 좌표가 지정되므로, background surface가 pruning되는 행위와 아무런 의존 관계가 없습니다. 따라서 01.00.15 계약상의 desync max 0.0px, grip/line alignment 등은 완벽하게 유지됩니다.
   - pruning 시 float 오차 및 pixel alignment를 보완하기 위해 1 physical pixel (`1 / displayScale`) 만큼 viewport rect를 확장하는 `viewportSurfaceTolerance`를 추가하여, viewport 경계면에서 발생할 수 있는 1-pixel line render flickering/gap 현상을 구조적으로 방지하였습니다.

2. **Analyzer C123 Evidence Gate의 False Confidence(거짓 신뢰) 위험**:
   - `run_nle_text_visible_playback_probe.sh` 및 `analyze_device_timeline_log.py`는 `--max-c123-playback-static-canvas-drawn-surface-count 4` 조건을 통해 viewport 안의 surface 개수가 상한 이하로 제약되는지만 검증합니다.
   - 만약 view bounds 버그나 pruning logic 버그로 인해 **viewport 안의 fill surface가 0개로 필터링되어 타임라인 배경이 보이지 않는 완전한 visual regression(glitch)**이 발생하더라도, `drawn_surface_count = 0`, `pruned_surface_count = 20`, `pruned_ratio = 1.0`이 되어 analyzer의 모든 threshold(resolved >= 20, drawn <= 4, pruned >= 16, ratio >= 0.75)를 만족하고 통과해 버리는 심각한 False Confidence 위험이 존재합니다.

3. **iPad Proof 실기기 검증 시 반드시 관찰해야 할 지표/로그**:
   - **`c123_static_canvas_drawn_surface_count`**: 0이 아닌 유효한 값(화면 크기와 스크롤 위치에 따라 1~4 사이의 정수)인지 반드시 체크해야 합니다. (완전한 0은 비정상적인 over-pruning 및 visual glitch를 의미)
   - **`is_c123_viewport_static_canvas_surface_pruning_active`**: 스크롤 및 재생 중 active (`true`)로 정상 마크되는지 확인.
   - **`c123_viewport_static_canvas_surface_pruning_owner_candidate`**: `"viewport_static_canvas_surface_pruning"`으로 집계되는지 확인.
   - **`playhead_overlay_detachment_detected`**: 재생 및 편집 모드 전환 과정에서 0건으로 유지되어 playhead widget contract가 위반되지 않았는지 확인.
   - **`process_cpu_p95` & `effective_render_fps`**: CPU 65% 이하, 렌더링 110fps 이상 유지 검증.

4. **누락된 테스트 및 개선안**:
   - **Testability(테스트 용이성) 결여**: viewport static fill surface의 filtering/pruning 핵심 수식이 SwiftUI `body` 내부 `TimelineViewportCanvas` 도면 클로저 안에 하드코딩되어 있습니다. 이로 인해 순수 로직만 떼어내어 unit test로 검증할 방법이 없습니다.
   - **단위 테스트 누락**: `TimelineRenderSurfaceStaticCacheTests.swift`는 단순 diagnostics dict의 logging 매핑 구조만 검증할 뿐, pruning의 핵심이 되는 display scale tolerance, bounding box intersection의 edge case(경계선 완벽 일치, zero-width bounds 등)를 실증 검증하는 unit test가 전무합니다.

defer:
- UI/UX에 직접적인 영향을 주지 않는 performance-only static surface pruning 변경이므로, static canvas cache fallback render count (`c122`)의 cache churn이 발생하지 않는 구조 유지 여부 외에 추가 defer 항목은 없음.

덱스 확인 포인트:
- `SubtitleFrameTrackView.swift`의 static fill surface filtering 로직을 `SegmentTimelineViewportStaticFillSurfacePruningPolicy` 같은 별도 enum/static method로 추출하여 unit test가 가능하도록 리팩토링하는 것을 권장합니다.
- `analyze_device_timeline_log.py` 또는 `run_nle_text_visible_playback_probe.sh` 검증 게이트에 `min-c123-playback-static-canvas-drawn-surface-count = 1` 검증 파라미터를 수동 혹은 빌드 스크립트 수준에서 삽입하여 0개 드로잉(완전 빈 배경) 버그를 fail 처리할 수 있도록 보완해 주십시오.
