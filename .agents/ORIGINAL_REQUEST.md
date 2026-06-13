# Original User Request

## Follow-up — 2026-06-13T20:17:05Z

Fixes and improvements to the subtitle segment editor mode in Taption, resolving UI/UX clipping, handle overlap, focus retention under keyboard, and arrow navigation bugs.

Working directory: /Users/u_mo_c/Documents/taption
Integrity mode: benchmark

## Requirements

### R1. Global Canvas Positioning and Visibility
Move the global canvas timeline slightly upward so it is fully visible and not clipped. Currently, it is drawn in `EditorCanvasView+Widgets.swift` or `VideoTimelinePanels.swift`.

### R2. Resize Handle Visibility
Hide the L-shaped corner resize handle ("ㄴ"자 핸들) when the editor is in subtitle text editing mode (both subtitle editor panel and timeline segment editor). This handle is drawn by `EditorLayoutSplitHandleLayer` in `EditorWidgetLayoutHandleView.swift`. It should be hidden when `editorMode.isEditing` is true.

### R3. Subtitle Editor Panel Frame Adjustments under Keyboard
Modify the frame of the subtitle editor panel when keyboard text editing is active so that the active/selected row is not obscured by the keyboard.
- Adjust the subtitle editor's widget frame height by subtracting the keyboard height during editing, keeping the overall safe area ignored to prevent other layouts from squishing.
- Modify `subtitleEditorWidgetFrame(from:topReservedHeight:)` or the corresponding layout calculations to account for `keyboardHeight` when `isSubtitleEditorTextFocused` or `editingSubtitleEditorID != nil` is true.

### R4. Arrow Navigation Dismiss Bug Fix
Fix the bug where pressing hardware keyboard arrow keys in the subtitle editor row text field causes the editing mode to exit.
- Inside `EditorCanvasView.swift`, the `onMoveUp` and `onMoveDown` callbacks of `GlobalKeyboardShortcutView` are currently bound to `selectAdjacentSubtitle(direction:)`, which terminates editing mode.
- Update these callbacks so that if `editorMode.isEditing` is true, they route to `moveKeyboardNavigationUp()` and `moveKeyboardNavigationDown()` respectively, preserving the editing mode during focus transfer.

## Acceptance Criteria

### UI/UX Layout
- [ ] Global canvas timeline is fully visible without clipping.
- [ ] L-shaped handle is invisible when editing mode (`editorMode.isEditing`) is active.
- [ ] Subtitle editor panel height is adjusted to fit above the keyboard during text editing.

### Keyboard Navigation
- [ ] Pressing Up/Down arrow keys on a hardware keyboard in subtitle editor editing mode successfully transfers focus to the adjacent row without exiting edit mode.

## Verification Plan

### Manual Verification
- Deploy to a connected iPad device using `Scripts/install_connected_device.sh`.
- Verify the global canvas positioning, resize handle visibility in editing mode, and subtitle editor frame height when editing with the software keyboard.
- Verify that pressing Up/Down arrow keys on a hardware keyboard navigates rows while remaining in edit mode.
