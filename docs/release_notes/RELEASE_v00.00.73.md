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
  internal candidate. Its same-app-code evidence remains: editor/timeline and
  VAD/DL coverage 108/108; continued-analysis and combined Auto Caption
  lifecycle coverage 27/27; subtitle-boundary trainer 5/5,
  `TaptionSubtitlePolicy` 18/18 and `TaptionSpeechPolicy` 5/5.
- Candidate source revision is
  `ae8b47e58ed16c56c74fc55b8113d4b0f8721344`. Version agreement and
  documentation validation passed, and the candidate release checkpoint plus
  input-visibility tests passed 14/14 with zero failures or skips.
- The serialized Release Archive and App Store Connect IPA export passed. The
  Archive and exported IPA identify `00.00.73 (74)`, bundle
  `com.taption.studio` and the candidate source revision above. The IPA
  SHA-256 is
  `38fb670b2271ca3f32aea5d116a60f509efcd3fdc90bc826571f0a268a56632b`.
- The bundled subtitle-boundary artifact SHA-256 matched
  `b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7`
  in both the Archive and exported IPA.
- App Store Connect accepted the internal-only upload and finished processing
  it as `VALID`. Delivery UUID:
  `fbe37a81-2e95-4ad6-8b07-f5c01241635b`; Apple ID: `6797375445`.
- Tester visibility, TestFlight installation and physical runtime behavior are
  separate and remain unproved.
- Physical iPad interaction remains unproved for subtitle-segment waveform
  motion and PV-002 VAD-to-final-boundary timing, including actual neural
  inference and exact-cut priority on representative media.
- This candidate is for internal TestFlight testing. Public-release blockers
  in `docs/planning_queue/ACTION_ITEMS.md` remain open.
