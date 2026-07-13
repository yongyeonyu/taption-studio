# RELEASE v01.02.24

Release app version: `01.02.24`
Document version: `01.02.24-ios`
App build number: `256`

## Changes

- Separates subtitle input ownership into normal, software-keyboard editing and
  hardware-keyboard editing modes while preserving the playhead, selected
  subtitle and synchronized UTF-16 caret state.
- Prevents a hardware-keyboard session from opening the software keyboard and
  aligns Escape, Space, Delete, Tab, Shift, Shift+Enter, vertical text
  navigation and split-popup arrow/Enter behavior with those explicit modes.
- Shows the same edited text and red caret in the subtitle editor and timeline,
  and keeps the current playhead frame when entering or leaving edit mode.
- Expands the shared subtitle boundary alignment window to three seconds while
  retaining `cut_exact > VAD > 50:50`, and maps short clip taps to an exact
  integer-frame seek.
- Moves detailed Korean/English keyboard shortcut guidance from Settings into
  Help. Other Help languages retain the existing English immediate fallback.
- Rebuilds Auto Caption model management as per-model Download/Cancel/Delete
  rows for STT1 and STT2 Turbo, adds missing-model/resource guidance, and keeps
  Start/Stop at the bottom of the popup.

## Automated validation

- Focused input, timing, Help, layout and STT policy tests: `134 PASS`, failures
  `0`, skipped `0` on iPad Air 11-inch (M4) simulator.
- Focused Auto Caption STT2 surface, Help detail and per-model popup XCUITests:
  PASS (three independent paths).
- Generic iOS build: PASS.
- Generic Release build, TestFlight delivery, connected-iPad install and
  current-session automatic behavior evidence are recorded after distribution.

## Proof boundary

- Software automation does not replace a physical external-keyboard key matrix
  or direct finger/two-finger gesture proof.
- Public App Store distribution remains on the existing licensing and product
  approval HOLD; this release is internal TestFlight only.
