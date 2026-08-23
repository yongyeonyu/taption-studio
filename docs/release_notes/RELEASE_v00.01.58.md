# Taption 00.01.58 (159)

- Release app version: `00.01.58`
- Document version: `00.01.58-ios`
- App build number: `159`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Detects the attached HEVC/HDR red-to-green and green-to-blue cuts at exact
  frames 90 and 180 through a bounded recovery path without relaxing global cut
  thresholds or bypassing fade, camera-motion and same-scene vetoes.
- Keeps Automatic speech language detection independent of the iPad language,
  applies LoRA and DL only when each resolved-language artifact is eligible, and
  preserves Whisper/VAD timing, midpoint splitting and exact-cut priority for
  unsupported languages.
- Makes subtitle movement follow the finger through cached visible insertion
  slots, including first/last placement and edge scrolling, while committing
  document, Undo, save and final playhead only once on release.
- Compresses eligible temporary structured artifacts with verified atomic
  migration while leaving already-compressed media and model containers direct,
  bounded and backup-excluded.
- Pairs subtitle-style Save and Export controls, exposes only transparent
  subtitle MOV and full video-with-subtitles output, and aligns Auto Caption,
  Subtitle Style and Settings menu geometry and action styling.
- Keeps Auto Caption Stop, project-save failure choices and cut-analysis status
  owned by their originating operations so stale callbacks cannot restore a
  dismissed progress or block an explicit Home decision.

## Evidence status

- Application source candidate `720f5dded522c67671ce9f00b77c48b154ffda63`
  passed static validation and the focused simulator/package lane with `377`
  executed, `377` passed, `0` failed and `0` skipped.
- The signed Release build reports `00.01.58 (159)`, Team `4FWG8XXYM7` and the
  exact clean candidate provenance. Upgrade installation and bundle readback on
  the connected iPad Pro 12.9-inch (6th generation) passed.
- Automatic launch and the hand-driven cut, caption, save, timeline and repeated
  4K export checks remain physical-device gates because the iPad was locked.
  Build, installation and readback are not runtime-interaction evidence.
- No TestFlight or App Store upload is authorized by this candidate cut.
