# Taption 00.01.71 (172)

- Release app version: `00.01.71`
- Document version: `00.01.71-ios`
- App build number: `172`
- Engine source contract: `TaptionCoreEngine 01.22.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Makes Clip Edit trims start immediately without moving neighboring clips,
  aligns arrows and compact boundary handles with subtitle controls, shows a
  three-row scrollable subtitle viewport and keeps exact eight-card geometry.
- Persists subtitle-time overflow as canonical black/silent timeline filler,
  supports explicit previous/following movement, and preserves frame truth,
  one Undo, save/reopen, waveform, player and export ownership.
- Adds frame-safe subtitle proofreading, structured two-line warning details
  and independent LoRA/DL CPS resolution while matching Subtitle Learning to
  the shared Settings popup components.
- Adds project-bound subtitle translation tracks and multilingual SRT export,
  preserves exact media stems for SRT filenames and keeps recent-project and
  project-sidecar identities canonical.
- Previews canvas adjustment on an identity-bound retained still, synchronizes
  reset sliders atomically and unifies upper-waveform navigation with the
  canonical Touch Widget frame mapping.
- Versions temporary/cache storage, strengthens cache migration and cleanup,
  groups Help version details accessibly and removes obsolete popup chrome.
- Hardens HEVC-with-alpha diagnostics and failure cleanup without adopting a
  new Cut Analysis runtime; v1.3 remains corpus-gated and unsealed.

## Evidence status

- Version/document agreement and documentation validation pass. The release
  checkpoint executed `1 / 1` test successfully in
  `ios/Reports/RC8Q4N2V7P-version-focused-r2.xcresult`.
- Pre-cut source evidence at `f7bfbadf28b627d17716544ecd484101e11781e8`
  includes `70 / 70` subtitle-render/export parity tests and `23 / 23` lint
  policy/engine tests. Candidate-specific package, focused app, Simulator,
  Release archive and signing gates must be rerun after this bump.
- TestFlight archive/export/upload, App Store Connect processing and internal
  tester visibility are pending and remain separate facts.
- iPad/iPhone install, independent bundle/version/build/embedded-SHA readback,
  launch/log and automated XCUITest execution are pending. Owner-finger motion,
  optical layout, VoiceOver, output-pixel and thermal observations remain
  separate physical gates even when automation passes.
- Cut Analysis v1.3 remains unsealed. This candidate ships the unchanged
  `TaptionCutAnalysisRuntime 1.2.0` and does not claim v1.3 adoption.
