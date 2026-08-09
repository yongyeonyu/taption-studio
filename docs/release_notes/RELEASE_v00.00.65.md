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
- Documentation validation and `git diff --check` passed before candidate cut.
- The release-version checkpoint, serialized physical-device build, install,
  launch and installed-app readback are candidate gates for this release.
- Physical observation of silence freezing and volume-responsive mouth motion
  on representative media remains an explicit owner verification gate;
  automated tests and installation do not prove that visual behavior.
