# Taption 00.01.81 (183)

- Release app version: `00.01.81`
- Document version: `00.01.81-ios`
- App build number: `183`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`

## Changes

- Expands the built-in editor theme catalog to 36 palettes and renders bundled
  and personal themes in responsive equal-cell grids using semantic spacing and
  the shared minimum touch target.
- Requires an explicit replacement before deleting the active personal theme
  and localizes the preview zoom accessibility value.
- Reduces temporary median-array allocation in Cut Analysis while preserving
  the exact ordering, median index and output contract.
- Standardizes editor popup row, button, spacing and alignment metrics through
  shared semantic controls without changing the popup actions or data flow.

## Evidence status

- Theme-focused Simulator XCTest passes `42 / 42` and the 36-theme catalog
  suite passes `13 / 13`; `TaptionThemeKit` package tests pass `25 / 25`.
- Cut Analysis frame-truth tests pass `7 / 7`, exact-output telemetry passes
  `1 / 1`, and the full package passes `124 / 124`. The 1.3.1 source ladder
  preserves all 21 exact frame levels (`693 / 693` transitions), but its fresh
  147-run timing seal fails the required progression at `R² 0.695722` under
  concurrent host load, so the app continues to ship sealed runtime `1.3.0`.
- Popup-style focused Simulator XCTest passes `69 / 69`; the version
  checkpoint passes `1 / 1`.
- Localization, documentation and version agreement checks pass. The paired
  Cut Analysis iPad baseline is recorded, but a 1.3.1 candidate runtime and
  paired improvement percentage remain unproved.
- Candidate source SHA
  `603b8c38c71e469e3034a9292b11d581d9afc9db` produced a signed Release
  app with exact embedded provenance `main@603b8c38c71e` and executable
  SHA-256 `7303a31a1384b25c9f94e0643645106724cb56b38bd5cc51c1ef4d3f348eacee`.
  Codesign verification passes with Team `4FWG8XXYM7` and CDHash
  `805b45e5c742302e877c1a7bb65e70ebc5237baa`.
- iPad Pro (12.9-inch) (6th generation), `iPad14,6`, direct install passes;
  installed-app readback is `com.taption.studio`, `00.01.81`, `183`,
  `builtByDeveloper=true`; launch passes at PID `11356` from the matching
  current installation URL. Device metadata does not independently expose the
  embedded source SHA or executable hash.
- Owner-finger touch, actual render, keyboard, VoiceOver, thermal, sustained
  performance and output-pixel gates remain separate and unproved.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
