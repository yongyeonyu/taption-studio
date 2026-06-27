DEX_REVIEW_READY
역할: 한결
범위: silence playhead add popup lane
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [SubtitleEditModeCoordinator.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift)

결론:
`pendingSilencePlayheadAddDraft`가 생성되지 않는 현상은 단순 버그가 아니라, 무음 재생헤드 추가 액션(`requestSilencePlayheadAdd`) 시 팝업 단계를 거치지 않고 즉시 무음 분할 및 자막을 생성하는 **Direct Split 방식**으로 우회 설계 변경(또는 hotfix)되었기 때문입니다. 이로 인해 기획 상의 `SilencePlayheadAddPopup` 렌더링 경로(lane)는 현재 실질적으로 유실(죽어있음)되었으나, 자막 분할 기능 자체는 정상 작동합니다. 가장 작은 회귀 리스크는 테스트용 강제 팝업 헬퍼(`requestForcedSilencePlayheadAddPopupIfNeeded`)의 오작동 및 dead code 누적입니다.

findings:
1. **팝업 생성 경로 소실 (Direct Split 우회)**
   - `EditorCanvasView+Popups.swift` 내부 `requestSilencePlayheadAdd(silence:playheadFrame:)` 함수에서 `pendingSilencePlayheadAddDraft = nil`로 셋팅하며, 즉시 `onSplitSilenceSegmentAtFrame(silence, playheadFrame)`을 호출하여 동기적으로 세그먼트를 쪼갭니다.
   - `pendingSilencePlayheadAddDraft`에 구체적인 `SilencePlayheadAddDraftState` 객체를 할당하는 생성 로직이 프로젝트 전체 코드베이스에서 완전히 소실되었습니다.

2. **UI 및 상태 머신의 Dead Code 누적**
   - `EditorCanvasView.swift` 및 `EditorCanvasView+Popups.swift` 내부의 `outsideEditorPanelDismissOverlay` 등 다수의 오버레이/제어 로직이 여전히 `pendingSilencePlayheadAddDraft != nil` 여부를 검사하고 있어 미사용 dead code 상태로 남아 있습니다.

3. **자동화 테스트 및 강제 팝업 헬퍼 오작동 리스크**
   - UI 테스트용으로 마련된 `requestForcedSilencePlayheadAddPopupIfNeeded()` 함수는 `forceSilencePlayheadAddPopup` 설정을 기반으로 팝업 노출을 유도하려 하지만, 내부적으로 `requestSilencePlayheadAdd`를 호출하는 순간 팝업이 뜨지 않고 즉시 split 처리가 되기 때문에 강제 팝업 검증 테스트는 실패할 수밖에 없는 상태입니다.

4. **가장 작은 회귀 리스크 판정**
   - 사용자 관점의 무음 영역 재생헤드 자막 추가 기능은 팝업 확인 단계 없이 즉시 쪼개지므로(Direct Split) 오작동하지 않고 올바르게 작동합니다.
   - 단, 팝업 인터랙션을 강제하는 UI 테스트 시나리오가 있거나 기획서 상 팝업 복구가 명시 요구사항이라면, `requestSilencePlayheadAdd` 내에서 draft 객체를 정상 할당하고 split 호출을 팝업 승인 시점(`confirmSilencePlayheadAdd`)으로 지연시키는 복구 패치가 필요합니다.

defer: 없음
덱스 확인 포인트:
- 무음 재생헤드 쪼개기 시 팝업을 거치는 플로우가 스펙 상 의도적으로 제거된 것인지 확인. 의도된 것이라면 `pendingSilencePlayheadAddDraft` 관련 dead code 및 `requestForcedSilencePlayheadAddPopupIfNeeded` 테스트 헬퍼를 정리해야 하며, 그렇지 않다면 팝업 복구 패치가 필요합니다.
