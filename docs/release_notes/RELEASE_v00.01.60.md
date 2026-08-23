# Taption 00.01.60 (161)

- Release app version: `00.01.60`
- Document version: `00.01.60-ios`
- App build number: `161`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Encodes transparent subtitle MOV output with the dedicated hardware
  HEVC-with-alpha codec while treating the SDK's preserve-alpha hint as optional
  and keeping premultiplied-alpha mode required.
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

- The source commit containing this note is the `00.01.60 (161)` app candidate;
  its exact SHA is recorded with the physical-device and distribution evidence.
- Cut-analysis runtime `1.2.0`, localization generation, dependency catalog and
  focused simulator suites pass; the revised physical HEVC-with-alpha output,
  broad regression and signed archive remain candidate gates.
- Installation, bundle readback, launch, automated runtime and direct touch are
  reported separately from the TestFlight upload and processing state.
- TestFlight upload is owner-authorized for this candidate after the local and
  physical admission gates complete.
