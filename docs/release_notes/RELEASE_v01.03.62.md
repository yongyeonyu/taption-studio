# Taption 01.03.62

Release app version: `01.03.62`
Document version: `01.03.62-ios`
App build number: `394`

## Hardware keyboard overwrite and silence navigation

- `Down+Left` and `Down+Right` open overwrite actions for the previous or next subtitle from the current selection.
- Hardware-keyboard merge and overwrite popups start on `Merge into 1`, expose a visible focus border, navigate with arrow keys, confirm with Enter and cancel with Escape.
- A standalone Down arrow preserves its existing accelerated navigation after a short chord-detection interval.
- Up and Down move the playhead to the start and end of the current silence segment instead of the video bounds.
- Keyboard shortcut help now documents playback, editing, popup, boundary, history and marker commands.
