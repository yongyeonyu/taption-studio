DEX_REVIEW_READY
역할: 한결
범위: edit-mode playback/focus shared-state review
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
편집모드 재생/포커싱은 일반모드 상태 기계(EditorMode.normal vs EditorMode.editing)를 공유하고 있으며, 탭을 통해 명시적으로 편집 진입 시에만 target segment ID가 셋팅되는 구조가 안정적으로 유지되고 있음을 검증하였습니다. 다만 (1) 스크러빙 완료 직후 deliberate tap이 타이머 억제와 follow source 잔존으로 인해 원래 자막으로 강제 복원되는 락아웃 회귀 위험, (2) 재생 중 active 및 selected 자막 하이라이트가 합집합으로 처리되어 동시에 두 자막에 강조 표시가 남는 중복 하이라이트 위험이 확인되었습니다.

findings:
1. **일반 모드 상태 기계 공유 및 편집 대상 타겟 검증**
   - `EditorMode`는 `.normal(selectedID)`와 `.editing(EditorEditingSession)`으로 단순화되어 상태를 공유합니다.
   - 단일 탭으로 자막을 선택할 때는 `keepsKeyboardLockedDuringTextEditing`이 `false`이므로 항상 `.normal`로 진입해 target segment ID(editingTimelineSubtitleID 등)가 생기지 않거나 안전하게 파괴됩니다.
   - 더블 탭 또는 deliberate 탭 시에만 `beginTimelineSubtitleTextEditing`을 통해 `.editingTimeline(segmentID:)` 모드로 전환되며 target ID가 생성됩니다.

2. **Scrub 직후 Deliberate Tap 락아웃 회귀 위험**
   - 스크러빙이 끝나 재생 헤드가 멈춘 직후(`restoreTimelineEditingTargetAfterPreservedNavigation` 호출 시) `suppressTextEditingTransferForTimelineNavigationUntil` 타이머가 `systemUptime + 0.9`로 연장(rearm)됩니다.
   - 이 0.9초 이내에 사용자가 다른 자막 세그먼트를 탭하면 `prepareForTimelineSubtitleSelection()` -> `handleTimelineUserNavigationStarted()`에 의해 타이머가 다시 0.9초 더 연장됩니다.
   - 이 시점에 `subtitleEditorScrollFollowSource`가 직전 스크럽 상태인 `.globalCanvas` 또는 `.timelineTrackpad`로 보존되어 있어 `isTimelineNavigationSelectionSource`가 `true`가 되고, 연장된 타이머 때문에 `TimelineNavigationTextTransferPolicy`에 의해 포커스 전송이 억제(suppress)되며 선택이 원래의 자막으로 강제 롤백되는 현상이 나타납니다.
   - **해결책**: `prepareForTimelineSubtitleSelection()` 실행 시 `subtitleEditorScrollFollowSource = .timelineSelection` (혹는 `.none`) 과 같이 탭 전용 소스로 명시적 갱신이 필요합니다.

3. **이중 하이라이트(Double Highlight) 위험**
   - `SegmentTimelineChromeStyleResolver.resolve`의 `isActive` 판단 로직이 `segment.id == activeSubtitleID || segment.id == selectedSubtitleID || segment.id == editingSubtitleID`로 단순 합집합 구조입니다.
   - 이에 따라, 자막을 선택/편집 중인 상태(`selectedSubtitleID = 1`)에서 비디오를 재생하여 헤드가 다른 자막(`activeSubtitleID = 2`)으로 이동할 경우, 1번 세그먼트와 2번 세그먼트가 동시에 파란색/보라색의 활성(Active) 테두리로 렌더링되는 시각적 중복 하이라이트가 발생합니다.

4. **Keyboard Retention 정리 위험**
   - 소프트웨어 키보드가 사라질 때 호출되는 `shouldFinalizeEditingOnSoftwareKeyboardDidHide`는 `isKeyboardRetentionActive`, `hasPendingSubtitleEditorTransfer`, `hasActiveTextInputRegistration` 등을 종합 판단하여 의도치 않은 편집 파괴를 방지하도록 설계되었습니다.
   - 하드웨어 키보드 연결 시 소프트웨어 키보드 알림(`keyboardDidHideNotification`)이 오지 않는 버그는 `isKeyboardRetentionActive` 변경 및 `keyboardHeight <= 80` 체크를 통한 수동 `finalizeKeyboardDismissIfNeeded()` 트리거로 안전하게 우회 처리되어 있습니다.
   - **위험 요인**: 다만 `suppressKeyboardHideForEscapeIfNeeded()` 등의 타임스탬프 기반 우회가 비동기 트랜지션 시점과 맞물릴 때 일시적으로 상태 락이 해제되어 편집 상태를 잃어버릴 가능성이 존재합니다.

defer: 없음
덱스 확인 포인트:
- `prepareForTimelineSubtitleSelection()` 호출 시 `subtitleEditorScrollFollowSource`를 탭 전용 소스로 덮어쓰도록 덱스에서 조치하여 락아웃을 예방할 것.
- 재생(Playing) 중과 편집(Editing) 중인 하이라이트를 시각적/우선순위로 분리할 필요성 검토.
