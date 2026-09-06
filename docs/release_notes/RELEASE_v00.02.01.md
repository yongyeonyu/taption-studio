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

- Candidate-focused Simulator validation passes `109 / 109`, including the
  release checkpoint, STT2 policy, concurrent analysis/edit merging, speaker
  assignment, translation, proofreading popup and Auto Caption menu paths.
- The full `TaptionTests` regression executes `7,336` tests: `7,334` pass,
  `0` fail and `2` skip. Skips remain classified separately from passes.
- `TaptionSpeechRuntimeKit` passes `26 / 26`, including canonical PCM slicing
  and transient/permanent extraction-failure classification.
- Documentation, localization, version agreement and diff-integrity validators
  pass on the final source state. Release build, physical-device and TestFlight
  evidence is recorded separately under `ios/Reports/RL9T6M2Q4V/` and the
  matching ignored `handoff/` cycle after the clean commit is created.

## Distribution gate

- Archive/export, upload acceptance, App Store Connect processing, Internal
  group/API/browser visibility, developer-signed iPhone/iPad install/readback/
  launch and TestFlight-client installation are independent gates. None is
  inherited from an earlier build.
