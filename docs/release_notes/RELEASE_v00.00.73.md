# Taption 00.00.73 (74)

- Release app version: `00.00.73`
- Document version: `00.00.73-ios`
- TestFlight build number: `74`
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

- The app-code content is unchanged from the processed `00.00.72 (73)`
  internal candidate. This cut assigns a new distribution version and build;
  candidate-specific validation will be recorded after the frozen commit.
- The bundled subtitle-boundary artifact is expected to retain SHA-256
  `b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7`;
  Archive and IPA verification remain pending for this candidate.
- App Store Connect upload and processing remain pending.
- Tester visibility, TestFlight installation and physical runtime behavior are
  separate and remain unproved.
- Physical iPad interaction remains unproved for subtitle-segment waveform
  motion and PV-002 VAD-to-final-boundary timing, including actual neural
  inference and exact-cut priority on representative media.
- This candidate is for internal TestFlight testing. Public-release blockers
  in `docs/planning_queue/ACTION_ITEMS.md` remain open.
