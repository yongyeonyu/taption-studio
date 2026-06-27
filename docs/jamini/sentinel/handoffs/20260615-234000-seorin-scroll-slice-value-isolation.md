DEX_REVIEW_READY
역할: 서린
범위: subtitle editor scroll/slice value isolation
읽은 파일:
- [SubtitleEditorScrollFollowPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift)
- [SubtitleTextSlice.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleTextSlice.swift)
- [SubtitleSplitDraftState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSplitDraftState.swift)

결론:
`SubtitleEditorVisibleTargetRequest.Reason`, `SubtitleEditorSelectionFollowBehavior`, `SubtitleTextSliceParts` 세 기호는 모두 스레드 안전성이 확보된 순수 값 DTO(struct 및 enum) 및 Sendable 타입들입니다. 이들을 `nonisolated value`로 명시하거나 스레드 간 전파하는 것은 안전하며, mutable UI state 격리 붕괴 리스크가 없습니다. 단, 이 값들을 메인 뷰 컴포넌트나 가변 드래프트 상태에 바인딩하여 갱신할 때의 뷰 레이어 스레드 충돌 경계에 유의해야 합니다.

findings:
1. **자막 에디터 DTO들의 복사 안전성**:
   - `SubtitleEditorSelectionFollowBehavior`, `SubtitleEditorVisibleTargetRequest.Reason`, `SubtitleTextSliceParts`는 모두 복사 의미론(Copy Semantics)을 준수하는 Sendable 값 타입입니다.
   - 따라서 이들의 정의부나 반환 메서드에 `nonisolated`를 접두사로 사용하는 것은 단순 중복(redundant)일 뿐이며, 비액터 격리 스레드에서 생성 및 전파해도 레이스 프리(Race-free)합니다.
2. **mutable UI state 격리 위반 사각지대**:
   - `SubtitleEditorScrollFollowPolicy`와 `SubtitleTextSlice`는 static pure helper입니다.
   - **리스크**: 그러나 이 정책들의 판단 결과(예: `keepVisibleTargetOffset`으로 계산된 스롤 offset)를 기반으로 UIView/SwiftUI View의 스크롤 컨텐츠 뷰 오프셋(`contentOffset`)을 백그라운드 스레드에서 직접 조작(dispatch)하거나, `@MainActor var currentSplitDraft: SubtitleSplitDraftState?`와 같은 뷰모델 가변 상태를 `nonisolated` 컨텍스트 내부에서 mutate하려 할 경우 UI 렌더링 락 및 크래시(data race)가 발생할 수 있습니다.
   - **대책**: DTO 값 결정은 nonisolated 컨텍스트에서 자유롭게 수행하되, 뷰모델 상태 반영 및 스크롤 Offset 세팅 작업은 반드시 `@MainActor` 컨텍스트를 지키도록 최종 바인딩 레이어를 격리 봉쇄해야 합니다.

defer:
- 자막 분할 에디터 슬라이스 오프셋의 터치 스케일 민감도 동적 캘리브레이션 설계는 v01.00.08 릴리즈 안정화 이후의 입력 장치 최적화 단계로 이관(defer).

덱스 확인 포인트:
- `SubtitleTextSlice.parts` 파싱 연산은 nonisolated로 완벽히 안전하며, 이를 수신한 `SubtitleSplitDraftState` 갱신을 뷰모델 내부에서 `@MainActor`로 정상 보장하고 있는지 최종 호출 구조를 점검해 보시길 권장합니다.
