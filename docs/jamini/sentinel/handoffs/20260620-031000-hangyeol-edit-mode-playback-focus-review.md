DEX_REVIEW_READY

역할: 한결 (Architecture & State design)
범위: edit-mode playback uses normal-mode focus state machine
읽은 파일:
- ios/Taption/UI/Release/EditorMode.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
- ios/Taption/UI/Release/EditorCanvasView+Actions.swift
- ios/Taption/UI/Release/EditorCanvasView+Widgets.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift
- ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift
- ios/Taption/UI/Release/SubtitleEditorPanelView.swift

결론: Hold.
While simplifying the state machine by aligning edit-mode and normal-mode play/focus is architecturaly desirable, executing it naively introduces high risks of text focus churn, keyboard flickering, and scroll jitter during video playback in edit mode. We recommend holding the implementation until the focus transfer behavior during active playback is defined.

findings:
1. **Preservation Seam**: Currently, selection preservation is gated by `preservesSubtitleSelection` (derived from `editorMode.isEditing`) in:
   - `ContentViewModel.togglePlayback(preservingSubtitleSelection:)`
   - `ContentViewModel.scrubTimelineNavigation(..., preservesSubtitleSelection:)`
   - `ContentViewModel.seek(..., preservesSubtitleSelection:)`
   If this is removed, `selectedSubtitleID` will always follow the active playhead segment.
2. **Text Focus Churn Risk**: During playback, `selectedSubtitleID` changes dynamically as the playhead advances. If `editorMode` is `.editing`, `.onChange(of: selectedSubtitleID)` in `EditorCanvasView.swift` will continually trigger `prepareTextEditingTransferIfNeeded(to:)` and transition focus state to `.transferring`. This will cause the focus to jump rapidly from row to row, creating keyboard layout jitter and performance overhead.
3. **Gap (Silence) Segment Handling**: In leading/trailing gaps, `selectedSubtitleID` evaluates to `nil`. If the playhead enters a gap during edit-mode playback, the editing session's target segment will become `nil`, which might prematurely dismiss the keyboard or cause focus acquisition state conflicts.

defer:
- Define whether active playback in edit mode should explicitly resign/dismiss keyboard focus before syncing selection, or if focus should follow the playhead dynamically.
- Define a throttle/debounce mechanism for text editing transfer if focus is intended to follow the playhead during playback.

덱스 확인 포인트:
- Verify if `ContentViewModel.togglePlayback(preservingSubtitleSelection:)` calls in `EditorCanvasView+Widgets.swift` and `EditorCanvasView+TimelineContextFactory.swift` can simply be unified to `togglePlayback(preservingSubtitleSelection: false)`.
- Confirm if the VAD segment snap logic in `PlaybackSubtitleSync.resolvedActiveSubtitleID` is sufficient for stable selection transition during edit-mode playback.
