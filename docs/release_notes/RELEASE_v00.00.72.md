# Taption 00.00.72 (73)

- Release app version: `00.00.72`
- Document version: `00.00.72-ios`
- TestFlight build number: `73`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Keeps the waveform and every retained timeline surface moving on the same
  frame while a subtitle segment is dragged, then commits the document once
  when the gesture ends.
- Includes the trained local subtitle-boundary neural model and its immutable
  model ID, version and artifact provenance. Verified neural output wins;
  unavailable or invalid output falls back to deterministic VAD 30:70 before
  the exact-cut override.
- Preserves Auto Caption work when continued-processing expiration arrives
  while the app is inactive, and cancels the runtime only after the app is
  actually backgrounded.

## Evidence status

- Same-source focused iPad-simulator tests passed before the candidate cut:
  editor/timeline and VAD/DL coverage 108/108; continued-analysis and combined
  Auto Caption lifecycle coverage 27/27.
- Package evidence passed: subtitle-boundary trainer 5/5,
  `TaptionSubtitlePolicy` 18/18 and `TaptionSpeechPolicy` 5/5.
- The bundled subtitle-boundary artifact SHA-256 matched
  `b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7`
  in source and the simulator app bundle.
- Candidate-specific version agreement, documentation validation, release
  checkpoint execution and serialized Archive remain required before upload.
- Archive, export, upload acceptance and App Store Connect processing remain
  separate pending distribution evidence.
- Physical iPad interaction remains unproved for subtitle-segment waveform
  motion and PV-002 VAD-to-final-boundary timing, including actual neural
  inference and exact-cut priority on representative media.
- This candidate is for internal TestFlight testing. Public-release blockers
  in `docs/planning_queue/ACTION_ITEMS.md` remain open.
