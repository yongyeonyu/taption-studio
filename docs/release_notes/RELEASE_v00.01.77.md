# Taption 00.01.77 (179)

- Release app version: `00.01.77`
- Document version: `00.01.77-ios`
- App build number: `179`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Restores an active subtitle caret immediately after manual playback stop and
  natural media completion while preserving the edit session, software
  keyboard and exact committed playhead frame.
- Re-arms the mounted landscape edit-mode text input when the same subtitle is
  reacquired after playback, without changing the editor layout or seeking back
  to the playback-start row.
- Resolves a natural completion at the exclusive media-end frame through the
  last valid media frame while retaining the existing no-caret result when the
  actual final frame is a subtitle gap.
- Shows each subtitle's complete wrapped text in the edit-mode touch widget,
  preserving authored line breaks instead of folding or tail-truncating them.
- Reflows the active touch-widget row from the synchronous input draft, so a
  newly inserted line break or wrap is visible before the existing document
  commit boundary.

## Evidence status

- Version/document agreement is valid and the exact-candidate version
  checkpoint is `1 / 1` PASS for `00.01.77 (179)`.
- Candidate-source touch-widget policy and input tests are `75 / 75` PASS, and
  the complete-text/live-reflow landscape UI flow is `1 / 1` PASS on an iPad
  Pro 12.9-inch (6th generation) Simulator.
- The keyboard, text-input, editor-mode, playback, overlay and sealed-runtime
  boundary regression set is `251 / 251` PASS on that Simulator.
- The current-source caret playback-stop landscape UI flow is `1 / 1` PASS. It
  proves same-row stop, cross-row stop, `>>` navigation and natural media
  completion with a visible keyboard and active text responder.
- On the wired iPad14,6 running iPadOS 26.6.1, the physical playback-stop and
  natural-end caret XCUITest is `1 / 1` PASS, and the complete multiline
  touch-widget/live-line-break XCUITest is independently `1 / 1` PASS. The
  retained attachments show the focused edit target and keyboard after both
  stop paths, plus immediate row growth from `32.5` to `48.5` points.
- The signed Release archive and Internal-only IPA read back version
  `00.01.77 (179)`, binary source SHA
  `fea01fe4761c74386a42a35a295b653f72a287a5`, valid Distribution signing and
  `TaptionCutAnalysisRuntime 1.2.0`.
- The exact retained Release app was reinstalled on that wired iPad after the
  XCUITests, read back as `00.01.77 (179)` and launched successfully.
- TestFlight delivery `467de3da-e651-408a-af2e-e09384b7dce2` is `VALID`,
  `INTERNAL_ONLY`, not expired and visible as `테스트 중` in `Internal`. API
  and UI readback show this exact build in the group and one Internal tester.
- The Internal tester screen now reports `00.01.77 (179)` installed on the
  iPad14,6 running iPadOS 26.6.1. Owner-finger, VoiceOver, output-pixel and
  thermal checks remain separate physical gates; the passing iPad XCUITests do
  not claim those observations.
- Cut Analysis v1.3 remains unsealed and is not adopted by this candidate.
  Runtime, app integration and release metadata remain on
  `TaptionCutAnalysisRuntime 1.2.0`.
