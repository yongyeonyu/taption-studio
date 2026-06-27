DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Regression Risk Auditor)
범위: keyboard hide retention diff vs origin/main 코드 리뷰
읽은 파일:
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorTextInputNavigationControllerTests.swift](file:///Users/u_mo_c/Documents/taptionTests/UX/EditorTextInputNavigationControllerTests.swift)
- [KeyboardNavigationOverlayPolicyTests.swift](file:///Users/u_mo_c/Documents/taptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift)

결론:
- 현재 적용된 로컬 패치 diff는 가로 편집 모드의 `keepsKeyboardLockedDuringTextEditing`와 명시적 키보드 숨김(`hasPendingExplicitKeyboardHide`) 사이의 교착 상태 및 플래싱 버그를 해결하기 위한 안전하고 타당한 수정으로 판정합니다.
- **Safe to push to main: YES (채택 권장)**

findings:
1. **Regression Risk (회귀 리스크)**:
   - `EditorTextInputNavigationController`에서 `hasPendingExplicitKeyboardHide`가 `true`인 동안 retention 활성화를 차단하는 로직은, 2.0초의 Intent Lifetime 동안 포커스 유지 기능이 무시된다는 트레이드오프가 있습니다.
   - 그러나 명시적 키보드 숨김 이후에는 어차피 편집 상태가 해제되므로 이 2.0초의 lockout은 사용자 interaction상 무해하며, 오히려 플래싱을 근본 차단하므로 안전합니다.
2. **False Confidence (가짜 자신감) & Test Coverage**:
   - `explicitKeyboardHideBlocksRetentionReactivationUntilConsumed` 테스트가 추가되어, explicit hide 상태에서 retention이 block되는 정책을 명확하게 입증하고 있습니다.
   - `KeyboardNavigationOverlayPolicyTests` 에도 `hasPendingExplicitKeyboardHide` 시 `shouldDismissEditingOnSoftwareKeyboardHide`가 true가 되는 케이스가 잘 추가되어 가짜 자신감 위험을 잘 배제했습니다.
3. **레이아웃 영향**:
   - `shouldDismissEditing` 판단 시 `keyboardHeight: 0`을 명시하여, 닫힘 이벤트 시점의 stale height 잔존 버그를 잘 보정했습니다.

덱스 확인 포인트:
- main 브랜치 커밋/푸시 전, iPad Air 시뮬레이터 또는 실기기에서 편집모드 드래그 직후 키보드 닫기 시 일반모드 복귀 및 플래싱 없음이 재현되는지 최종 검증하십시오.
