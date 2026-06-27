DEX_REVIEW_READY
역할: 서린
범위: test warning cleanup: touchpad/voice menu pure enum isolation
읽은 파일:
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [VoiceInputMenuState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VoiceInputMenuState.swift)

결론:
`TrackpadSpecialTouchMode`, `TouchWidgetDraftDismissTarget`, `VoiceInputEntryAction` 등 터치패드와 보이스 메뉴 관련 제어 로직에 사용되는 enum 타입들은 값 자체에 가변 상태가 없는 Sendable 값 타입입니다. 이들 타입 선언부나 메서드에 `nonisolated`를 기재하는 것은 문법상 이중 중복(redundant)일 뿐이며 런타임 레이스 위험은 없습니다. 단, 이 판단 로직의 출력을 통해 UI/가변 상태(mutable state) 변경을 백그라운드에서 직접 구동하려 시도할 시 상태 왜곡 위험이 있으므로 주의가 필요합니다.

findings:
1. **값 타입 enum에 적용된 nonisolated의 무해성**:
   - `nonisolated enum TrackpadSpecialTouchMode`와 같이 enum 선언부 자체에 붙은 `nonisolated` 접두사는 스레드 격리 도메인상 redundant합니다. 값 타입은 항상 스레드 간 복사 전송(`Sendable`)을 통해 스레드 안전성이 지켜지므로, 문법적 간소화를 위해 clean-up 시 제거해도 동작상 완벽히 무해합니다.
2. **mutable-state 과잉 적용 및 액터 격리 위반 리스크**:
   - 제스처나 드래프트 해제 대상의 상태 결정(예: `TouchWidgetDraftDismissPolicy.dismissTarget`)은 입력 파라미터에만 의존하므로 nonisolated 실행이 완전 안전합니다.
   - **리스크**: 그러나 이 결정 결과인 `TouchWidgetDraftDismissTarget`을 기반으로 뷰모델의 `@MainActor var` 상태(예: `hasSilencePlayheadAddDraft` 플래그)를 직접 변경하는 mutate 로직까지 `nonisolated` 컨텍스트 내에서 실행(over-application)하려 할 경우 컴파일 경고 우회용 꼼수로 인해 런타임 UI 불일치 및 가변 상태 레이스(race condition)가 조용히 유발됩니다.
   - **대책**: 제스처 입력 분석 및 정책 매칭은 nonisolated로 수행하고, 그 결과에 따라 상위 뷰모델의 mutable state를 mutate하는 operation은 반드시 `@MainActor` 컨텍스트 내부로 복귀하여 호출해야 합니다.

defer:
- 터치패드 스페셜 터치 영역의 double-tap 및 single-tap 상호작용 간섭을 방지하기 위한 UIKit 제스처 처리기 리팩토링은 v01.00.08 이후 터치 제스처 고도화 마일스톤으로 이관(defer).

덱스 확인 포인트:
- `TrackpadSpecialTouchAreaView` 및 보이스 메뉴의 UI 트리거 동작 시 백그라운드에서 전달된 enum 액션(`VoiceInputEntryAction`)을 뷰모델이 처리할 때, `@MainActor` 격리가 정상적으로 동작하고 있는지 재검토가 권장됩니다.
