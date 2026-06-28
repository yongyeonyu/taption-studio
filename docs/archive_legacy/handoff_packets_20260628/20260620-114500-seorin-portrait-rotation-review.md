DEX_REVIEW_READY
역할: 서린
범위: portrait-first edit rotation UX gap
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)

결론:
Portrait-first로 편집 모드를 시작해 가로(Landscape)로 돌렸다가 다시 세로(Portrait)로 복귀하는 회전 보존 시나리오는 기존의 `testTimelineEditModeRotationPreservesInlineEditorAndKeyboardContext` (Landscape-first 회전 테스트)와 완벽한 대칭(Symmetry) 구조를 가질 수 있습니다. 다만, 세로 모드로의 복원(Portrait recovery) 시점에는 레이아웃 프레임 구조가 대폭 변하여 텍스트 필드의 강제 해제(dismiss) 루프나 포커스 유실 회귀 리스크가 Landscape로 복구될 때보다 훨씬 크게 작용하므로, 이를 포착하기 위한 대칭 UI 테스트 추가가 필수적입니다.

findings:
1. **대칭적인 Portrait-first 테스트 스펙 구조**:
   - **시작**: `XCUIDevice.shared.orientation = .portrait` 상태로 앱을 기동 (`AISS_FORCE_TIMELINE_INLINE_EDIT = 1`).
   - **검증 1**: Portrait 화면 및 세로 키보드가 안정적으로 떴는지 확인 (`activeTimelineTextInputIdentifier` 검출).
   - **가로 회전**: `XCUIDevice.shared.orientation = .landscapeLeft` 로 가로 전환.
   - **검증 2**: Landscape로 바뀌었을 때도 키보드 가시성 및 편집 타겟(`editingTimelineSubtitleID`) 보존 여부 검증.
   - **세로 복원**: `XCUIDevice.shared.orientation = .portrait` 로 세로 전환 복원.
   - **검증 3**: Portrait로 돌아왔을 때 세로 레이아웃으로 복귀하면서 키보드가 사라지거나 편집 상태가 깨지지 않고 그대로 유지되는지 최종 확인.

2. **비대칭적 회귀 취약점 (Portrait 복원 시의 위험)**:
   - 가로에서 세로 모드로 회전할 때 `EditorCanvasView.swift` 에서 `landscapeEditingFrameLayout`가 해제(nil)되고 일반 Portrait 레이아웃 구조로 뷰 계층이 재배치됩니다.
   - 이 급격한 레이아웃 전이 시점에 포커스가 비동기 블러되어 소프트웨어 키보드가 내려가기 쉽고, 이로 인해 `finalizeKeyboardDismissIfNeeded()`가 작동하여 편집 세션 전체가 파괴(dismiss)될 위험이 존재합니다.
   - Landscape-first 테스트는 가로 모드 복구 시 레이아웃 변형이 작아 포커스 유실이 덜하지만, Portrait-first 테스트는 세로 복원 시 뷰 리프레시 강도가 높기 때문에 더 강력한 회귀 검증이 가능합니다.

defer: 없음
덱스 확인 포인트:
- `testPortraitTimelineEditModeRotationPreservesInlineEditorAndKeyboardContext` 라는 대칭적인 새 UI 테스트 추가를 권장합니다.
- 세로 전환 시 키보드 복구와 포커스 유실을 완벽히 잡기 위해, 회전 완료 직후 `activeTimelineTextInputIdentifier` 검출 대기 시간(timeout)을 최소 8초 이상으로 여유 있게 잡을 것을 제안합니다.
