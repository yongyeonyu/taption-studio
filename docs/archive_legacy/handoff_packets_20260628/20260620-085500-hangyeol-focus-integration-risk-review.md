DEX_REVIEW_READY

역할: 한결 (Architecture & State design)
범위: 편집모드 재생/스크럽/자막 포커싱 일반모드 상태 기계 통합 패치 아키텍처/워크플로 리스크 검토
읽은 파일:
- ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
- ios/Taption/UI/Release/EditorCanvasView+Actions.swift
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorMode.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift

결론: hold.
Integrating the edit-mode playback/scrub state machine into the normal-mode state machine without careful guardrails will break editing workflow stability. Specifically, it introduces the risk of incorrect focus promotion post-scrub and highlights the strict necessity of a preserved target state.

findings:
1. **Scrubbing Target Promotion Risk (스크럽 중 타깃 잘못 승격)**:
   - *Path*: During timeline scrubbing (`isTimelineNavigationScrubActive = true`), `selectedSubtitleID` changes dynamically. `TimelineNavigationTextTransferPolicy` successfully suppresses text transfer during the active gesture.
   - *Risk*: When the scrubbing gesture ends (`finished = true`), `isTimelineNavigationScrubActive` becomes `false`. Because the suppression is lifted, the `.onChange(of: selectedSubtitleID)` observer in `EditorCanvasView.swift` immediately processes the final `selectedSubtitleID` (where the playhead landed) as a real selection change. In edit mode, this will trigger `prepareTextEditingTransferIfNeeded(to:)` and promote the random landing segment as the new active editing target, losing the user's original editing context.
2. **Necessity of Preserved Target State (보존 타깃 State 필요성)**:
   - *Analysis*: To prevent the active editing target from drifting during scrubs or playback, the system must retain a "preserved target state" (e.g. `preservedEditingSegmentID` or keeping `EditorEditingSession.targetSegmentID` decoupled from the playhead-synced `selectedSubtitleID`).
   - *Conclusion*: Yes, a preserved target state is absolutely necessary. Without it, any play/seek/scrub action will permanently overwrite the active editing target, forcing the keyboard to refocus on random segments.

defer:
- Before unifying the play/focus state machines, design a fallback mechanism that restores focus to the original edited segment (the preserved target) upon pausing or ending the scrub gesture, unless the user explicitly taps a new segment.

덱스 확인 포인트:
- Check if `textInputNavigationController.keyboardNavigationCurrentSegmentID` can be leveraged as the source of truth for the preserved editing target during scrubbing/playback.
