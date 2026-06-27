DEX_REVIEW_READY
역할: 한결
범위: playhead scrub should move subtitle highlight and edit cursor
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [20260621-215437-ipad-playhead-follow-request-input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-215437-ipad-playhead-follow-request-input.jsonl)

결론:
- 플레이헤드 스크러빙(timeline_scrub) 시 자막 세그먼트 하이라이트는 갱신(`selected_subtitle_id` / `active_subtitle_id`가 `B390E41D`로 변경)되지만, 자막 에디터 포커스 커서(`editing_timeline_subtitle_id`가 `C03D06AC`에 잔존)가 따라오지 않는 **근본 원인(likely root cause)**을 분석함.
- 스크러빙 시 텍스트 포커스 갱신을 0.9초 동안 지연시키는 강제 억제(`suppressTextEditingTransferForTimelineNavigationUntil`)가 드래그 종료 시점(`finished == true`)에도 그대로 유지되어 포커스 전이가 무시되는 것을 확인하였으며, 이를 해결하기 위한 최소 패치 솔기(Patch Seams) 및 검증 방안을 수립함.

findings:
1. **근본 원인 (Likely Root Cause)**:
   - `EditorCanvasView.swift` 의 `selectedSubtitleID` 옵저버(didSet) 로직에서, `subtitleEditorScrollFollowSource` 가 `.globalCanvas` 또는 `.timelineTrackpad` 인 경우 `isTimelineNavigationSelection` 가드로 인해 텍스트 포커스 전이(text transfer)가 차단(applied_without_text_transfer)되고 selected ID의 뷰 하이라이트만 적용되고 조기 리턴(return)됨.
   - 드래그/스크러빙이 시작될 때 `suppressTextEditingTransferForTimelineNavigationUntil` 에 미래 시점 Uptime(`now + 0.9`초)이 강제로 누적 지정됨.
   - 이로 인해 스크러빙 제스처가 완전히 완료(`finished == true`)되었음에도 불구하고, Uptime이 0.9초가 지나기 전까지 텍스트 포커스 전이(becomeFirstResponder/focus transfer)가 억제되어 자막 에디터 커서가 뒤늦게 오거나 아예 따라오지 않는 불일치 현상이 발생함.
2. **UX 향상을 위한 설계 방향**:
   - 스크러빙 중(제스처 활성 상태)에는 매 프레임 UITextField/UITextView 의 포커스 획득 연산이 반복될 경우 키보드 Churn이나 극심한 레이아웃 프레임 드랍(hitch)이 일어날 수 있으므로 억제를 유지하는 것이 적합함.
   - 그러나 제스처가 끝나는 즉시(`finished == true`)에는 이 0.9초의 인위적인 지연 억제를 **즉각 해제(reset)**하여, 플레이헤드가 멈춘 최종 자막 위치로 에디터 포커스 커서가 딜레이 없이 즉시 이동되도록 보장해야 함.

제안하는 최소 패치 솔기 (Proposed Smallest Patch Seams):
1. **`EditorCanvasView+Actions.swift` (`scrubPlayheadTimelineNavigation` 및 `scrubTrackpadPlayheadTimelineNavigation`)**:
   - 스크럽 완료 시점(`finished == true`)에 0.9초 억제 Uptime 값을 0으로 리셋하여 즉각 억제 상태를 해제함.
   ```swift
   if finished {
       suppressTextEditingTransferForTimelineNavigationUntil = 0
       DispatchQueue.main.async {
           self.suppressTimelineInlineTextFocusDuringUserNavigation = false
       }
   }
   ```
2. **`EditorCanvasView.swift` (`selectedSubtitleID` didSet)**:
   - `isTimelineNavigationSelection` 가드 조건이 `finished` 완료 시점에는 무력화되도록, 위 1번의 억제 변수 리셋과 안전하게 공조되도록 유지.

tests:
- **단위 테스트 검증 (`ContentViewModelTests+Edit.swift`)**:
  - `scrubTimelineNavigation(toFrame: ..., finished: true)` 완료 시점에 `selectedSubtitleID`와 실제 텍스트 포커스 전이 타겟 ID가 딜레이 없이 동치로 완료되었는지 단언(assert)하는 검증 시나리오 작성.
- **수동 검증**:
  - iPad 실기기에서 타임라인 플레이헤드를 임의의 자막 구간으로 빠르게 드래그했다가 떼어냈을 때(scrub finish), 손을 떼는 순간 하단 키보드가 부드럽게 유지되면서 자막 편집창의 포커스 커서가 해당 구간 자막으로 즉시 이동하여 활성화되는지 수동 smoke test 진행.
