DEX_REVIEW_READY

역할: 한결 (Architecture & State design) / 유진 (Editor workflow & interaction clarity) 관점 통합
범위: 편집모드 재생/포커싱 일반모드 상태 기계 통합 + 최근 UX 테스트 패치 리뷰
읽은 파일:
- ios/Taption/UI/Release/EditorMode.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
- ios/Taption/UI/Release/EditorCanvasView+Actions.swift
- ios/Taption/UI/Release/EditorCanvasView+Widgets.swift
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorCanvasView+Mode.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift
- ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift
- ios/Taption/UI/Release/SubtitleEditorPanelView.swift

결론: Adopt (수정 채택 권고).
The proposed integration of edit-mode playback and normal-mode focus state machines is architecturally sound and eliminates significant state drift. However, to prevent text focus jitter, keyboard flicker, and layout jumps during active playback, a strict "playback resign focus" contract must be enforced.

findings:
1. **Playback State Ownership (selected/editing/active)**:
   - When playback starts, `ContentViewModel` will sync `selectedSubtitleID` with `activeSubtitleID` under the playhead.
   - **Risk**: If the editor remains in `editorMode.isEditing` during playback, the `.onChange(of: selectedSubtitleID)` in `EditorCanvasView.swift` will continually trigger text focus transfers (`prepareTextEditingTransferIfNeeded(to:)`).
   - **Recommendation**: Playback start must trigger an explicit transition of `editorMode` to `.normal` (or an editing state with focus resigned/keyboard dismissed), ensuring that selection updates during playback do not trigger focus transfer logic.
2. **Keyboard Cleanup & Retention**:
   - Hitting play/pause must trigger `EditorTextInputNavigationController.beginExplicitKeyboardHideRequest(for:)` to resign the keyboard immediately.
   - Refocusing should be suppressed during active playback using `explicitKeyboardHideIntentLifetime` rules.
3. **Timeline & Video Chrome Consistency**:
   - With playhead and selection synchronized in both modes, `SegmentTimelineChromeStyleResolver` and `TimelineChromeActiveSubtitlePolicy` will natively draw the active segment without needing mode-based suppression.
   - `allowsActiveAutoScroll` will remain stable during playback because editing focus is resigned.
4. **Simulator Trackpad Skip Risks**:
   - In unit tests/simulators, unifying the play/focus state machine ensures trackpad scrubs and seek actions follow identical code paths, removing viewport-selection drift risks (trackpad skip).

defer:
- Update `ContentViewModelTests+Edit.swift` and `SegmentTimelineChromeStyleResolverTests.swift` to assert that playback start resigns active editing focus and aligns selection with the playhead.

덱스 확인 포인트:
- Confirm that `ContentViewModel.togglePlayback(preservingSubtitleSelection:)` will always be invoked with `false`.
- Ensure `EditorCanvasView` handles the transition from editing to normal mode cleanly upon receiving the playback start action.
