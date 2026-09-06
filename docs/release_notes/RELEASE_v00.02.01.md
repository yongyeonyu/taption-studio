# Taption 00.02.01 (203)

- Release app version: `00.02.01`
- Document version: `00.02.01-ios`
- App build number: `203`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- AV1 encoder: official `libaom 3.14.1`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Keeps playback and foreground subtitle editing available while Auto Caption,
  Cut Analysis, speaker recognition, translation and VAD run, and merges late
  results without overwriting conflicting user edits.
- Separates analysis-owned Undo/cancellation from foreground edit state and
  dismisses run-launch popups after dispatch so they do not intercept editing.
- Removes the iPad performance-tier refusal for STT2 Cross-Validation while
  retaining device, memory, low-power and thermal safety gates.
- Places the subtitle proofreading popup outside the complete subtitle text
  rectangle and gives it the current theme's opaque floating surface.
- Reads canonical 16 kHz mono Auto Caption CAF windows by direct PCM frame
  slicing, retries one transient AVFoundation extraction failure, records the
  exact stage/status/domain/code and preserves already-published captions.

## Evidence status

- Frozen app-source candidate: `f8967c8a54dac1d6de13064587e8cdd59b1c2dfd`.
- Candidate-focused Simulator validation passes `109 / 109`, including the
  release checkpoint, STT2 policy, concurrent analysis/edit merging, speaker
  assignment, translation, proofreading popup and Auto Caption menu paths.
- The full `TaptionTests` regression executes `7,336` tests: `7,334` pass,
  `0` fail and `2` skip. Skips remain classified separately from passes.
- `TaptionSpeechRuntimeKit` passes `26 / 26`, including canonical PCM slicing
  and transient/permanent extraction-failure classification.
- Documentation, localization, version agreement and diff-integrity validators
  pass on the frozen app-source state.
- The developer-signed release app passes strict code-sign verification. Its
  executable SHA-256 is
  `d4f3a7fd6299a90ca335716402fcdbabfaf96f1d2512df7c13e71660d497e957`.
- Developer-signed direct install, independent `00.02.01 (203)` app-list
  readback and launch pass on the iPhone 14 Pro and iPad Pro 12.9-inch 6th
  generation. These results do not prove TestFlight-client installation.

## Distribution gate

- Archive/export, upload acceptance, App Store Connect processing, Internal
  group/API/browser visibility, developer-signed iPhone/iPad install/readback/
  launch and TestFlight-client installation are independent gates. None is
  inherited from an earlier build.
- Archive and export pass. The archive executable SHA-256 is
  `1382e17fdbcdb029840a2df0d8e0d8a18e50c623c01ea2085437f641cafec28c`;
  the exported IPA SHA-256 is
  `dccf9ed82ac13c9b6eed1dd2122310a249b2d1171d2c4ee8feafa540c9037460`.
- TestFlight delivery `164931e7-077e-4255-8536-b57f3a0194b6` for Apple ID
  `6797375445` is `VALID`, `INTERNAL_ONLY`, `IN_BETA_TESTING` and on App Store
  Connect. Internal group `bd60bcb3-e583-4915-b605-6b1deb16712b` has access to
  all builds, contains build 203 and has one tester.
- App Store Connect browser readback shows `00.02.01 (203)` as internal and
  testing, and shows the tester. The tester row still reports installed build
  `00.01.90 (192)`.
- TestFlight-client download/install/readback/launch of build 203 remains
  unproved on both iPhone and iPad. Current-session product-flow logs, physical
  XCTest, direct touch/render, output pixels, performance, thermal, VoiceOver
  and Dynamic Type also remain separate open gates in `test.md`.
- Canonical evidence is under `ios/Reports/RL9T6M2Q4V/` and
  `handoff/00.02.01-203-20260906T085037Z-RL9T6M2Q4V/`.
