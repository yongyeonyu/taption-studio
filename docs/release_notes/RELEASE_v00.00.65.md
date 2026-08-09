# Taption 00.00.65 (66)

- Release app version: `00.00.65`
- Document version: `00.00.65-ios`
- App build number: `66`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Connected saved VAD speech decisions to automatic avatar presentation as a
  hard gate: the avatar now freezes on its neutral representative tile from
  the first silent source frame with no outgoing expression transition.
- Made active speech respond strongly to the saved cue-volume envelope through
  four deterministic mouth-intensity levels while preserving gesture and gaze
  variation without weakening the mouth response.
- Preserved exact per-source-frame voice activity and energy through project
  metadata save and reopen, including corrected half-open frame mapping at cue
  boundaries.

## Evidence status

- `TaptionAvatarPolicy` package: `9/9` passed in two suites.
- Focused avatar speech, VAD-result application and project persistence tests:
  `35/35` passed, `0` failed, `0` skipped on the iPad simulator.
- The serialized release checkpoint and focused regression lane executed
  `550/550` tests successfully with `0` failed and `0` skipped; the explicit
  zero-execution gate passed.
- Documentation validation, version-contract validation and `git diff --check`
  passed for candidate source commit
  `4f2be77947033a4175548c738bbf330daa449883`.
- That exact source commit produced the Apple Development-signed app installed
  and automatically launched on the wired iPad Pro (12.9-inch) (6th
  generation), iPadOS `26.5.2`.
- Direct installed-app readback passed for bundle `com.taption.studio`, version
  `00.00.65`, build `66`; the embedded waveform runtime reports `01.09.00`.
- Physical observation of silence freezing and volume-responsive mouth motion
  on representative media remains an explicit owner verification gate;
  automated tests and installation do not prove that visual behavior.
