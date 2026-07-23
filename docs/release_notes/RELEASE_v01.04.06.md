# Taption 01.04.06 (438)

- Release app version: `01.04.06`
- Document version: `01.04.06-ios`
- App build number: `438`

## Clip trim physical proof split

- Keeps the opt-in trim touch/release/commit diagnostics from `01.04.05`.
- Adds one bounded `nle_clip_trim_release_received` event so release is
  recorded independently of simultaneous-recognizer cleanup.
- Makes the physical XCUITest assert the visible committed handle movement,
  while the host exports the separate app-container JSONL and proves the
  scrub-pass-through, touch, release, commit and end chain.

## Validation

- Version validation and connected-iPad build-for-testing: PASS.
- Installed-app readback: `com.taption.app 01.04.06 (438)` PASS.
- Focused trim policy tests: `9/9 PASS`.
- Physical focused XCUITest:
  `TaptionUITests/TaptionUITests/testNLEClipTrimSelectedArrowDragMovesSelectedClipBoundary()`
  `1/1 PASS`.
- Retained physical-device recording: `15.468` seconds. The trailing trim
  handle visibly moved from x `1024.5` to x `888.0` (`136.5 pt` left).
- Current-session app-container log confirms the same commit:
  frame `60 -> 36`, `model_applied=true`, operation elapsed `5 ms`,
  subtitle-boundary sync `adjusted`, and `vad_reused=true`.
