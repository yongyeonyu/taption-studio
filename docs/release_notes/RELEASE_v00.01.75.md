# Taption 00.01.75 (177)

- Release app version: `00.01.75`
- Document version: `00.01.75-ios`
- App build number: `177`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Expands the landscape subtitle editor into the available lower-left canvas
  area, keeps the second-row editing focus and synchronizes the three-row
  preview to playback without waiting for another manual edit refresh.
- Keeps Global Canvas drag direction screen-absolute even when Track Direction
  is reversed, so the track preference cannot invert canvas movement.
- Preserves the primary STT prewarm when STT2 cross-validation starts, avoiding
  a background handoff that discards the ready primary recognition path.
- Expands Clip Transition into one A/B-preview browser with nine effects,
  effect-specific Advanced controls, exact asymmetric before/after placement,
  versioned save/reopen, HDR-aware player/export rendering and safe FCPXML
  flattening for effects the interchange format cannot represent.
- Ripple-closes downstream clips and their subtitle/VAD timing when a clip is
  shortened, preventing black timeline gaps while preserving frame truth,
  Undo, save/reopen and export ownership.
- Keeps Clip Edit destination centers exact through long, responsively spaced
  projects, thickens the trim destination guide by one physical pixel and
  increases origin dimming by ten percent.
- Publishes L-handle and Canvas Adjust previews on each input frame while
  committing document, Undo and save state once on release.
- Rebuilds Subtitle Time Edit around direct Start, End and Duration editing
  with frame stepping and localized shared popup components.
- Rejects stale video-player subtitle rasters when the fullscreen reference
  width changes, preventing temporary oversized captions during refresh.
- Makes Clip Edit trims start immediately without moving neighboring clips,
  aligns arrows and compact boundary handles with subtitle controls, shows a
  three-row scrollable subtitle viewport and keeps exact eight-card geometry.
- Keeps Clip Transition popup changes draft-only until Apply, leaves the
  hard-cut square handle in its idle chrome and preserves the applied bow-tie.
- Snaps subtitle trim edges back to an immediately adjacent zero-gap seam
  during the same held drag without moving, merging or overwriting its neighbor.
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
- Retains canonical subtitle values once in the cold frame index, preserves
  fail-soft duplicate-ID behavior and keeps the thousand-caption cold-build
  source gate inside the 4.167 ms frame-work budget.
- Bounds the Speaker style slot sections behind a deliberate type-erased card
  boundary to prevent the reproduced Swift metadata stack overflow without
  changing UI, identifiers or save data.
- Recycles replaced subtitle-segment layers without leaving detached sibling
  layers, and makes fixed-center diagnostics distinguish a stationary playhead
  from translated timeline content.

## Evidence status

- Version/document agreement, localization validation, documentation validation
  and whitespace validation are PASS for `00.01.75 (177)`. The exact-candidate
  version checkpoint is `1 / 1` PASS on the connected iPad Pro 12.9-inch.
- The current Clip Edit, ripple trim, Canvas Adjust, Subtitle Time Edit and
  player-raster batch is `459 / 459` focused Debug PASS: `458 / 458` in the
  candidate set plus the corrected Canvas callback contract at `1 / 1`.
  `TaptionCoreEngine` is independently `219 / 219` PASS. Two unrelated brittle
  source-inspection checks remain excluded from the candidate set, and the
  Release test bundle cannot compile its Debug-only `cachedOverlayCount`
  diagnostic; the signed Release app is therefore admitted separately by the
  archive/export gate below.
- Candidate-source focused evidence is PASS: `107 / 107`, followed by four
  additional timeline repeats at `47 / 47` each. Generic iOS build-for-testing
  is PASS.
- The full app run executed `6639` tests. The cold-thousand-caption budget test
  passed; the two destination-specific orientation/snapshot checks failed on
  iPhone Simulator and then passed `6 / 6` on an iPad Pro 12.9-inch
  (6th generation) Simulator.
- The subtitle-segment layer-recycling lane is `64 / 64` PASS and the corrected
  D3 model-geometry/report lane is `37 / 37` PASS. D3 intentionally leaves
  retained CALayer offset, visible pixels, compositor acknowledgement, actual
  touch and player timebase unproved for the matching physical-device gate.
  Its physical Debug sweep belongs to SHA
  `783980180148f8c28342fcc15fc76ee1cb116b7f` and failed the performance
  budget at all 44 scales; the later alpha-harness-only SHA below has not rerun
  D3 and does not supersede that result.
- The cue-exact HEVC-alpha harness on clean main
  `811d5d97f278a0eb83f628d1c5bd0f1f61f27005` is 104 / 104 analyzer and
  25 / 25 focused Swift PASS. Exact-SHA iPad Debug run
  `TG8R4N2Q7V-ipad-alpha-811d5d97f-r3` is 11 / 11 assertions, 3 / 3 cue
  groups and 9 / 9 decoded samples PASS with MOV / `hvc1`, alpha metadata,
  transparent plus visible pixels, hardware encoder readback and clean
  cancellation. Its pulled run-store integrity and workflow verdict are PASS.
- The live Speaker prefix-style crash repair is isolated in
  `d1840de25559666eecc13bc5cf4a937fcd674b25`. Its 26 focused source tests and
  the existing four-slot open, Save, relaunch and outside-dismiss UI flow are
  `27 / 27` PASS on iPhone 16 Pro Simulator. This proves compilation and the
  non-crashing SwiftUI/automation route only. Exact-candidate iPad and compact-
  iPhone signed-Release repetition, crash inventory, owner-finger, VoiceOver
  and Dynamic Type remain pending.
- The Clip Transition and zero-gap subtitle-snap batch is focused PASS: 11 / 11
  Debug unit tests on the connected iPad, 15 / 15 on compact iPhone Simulator,
  15 / 15 on regular iPad Simulator and the full subtitle gesture-manager suite
  at 86 / 86 on regular iPad Simulator. Generic iOS build is PASS. A non-
  XCUITest iPad Simulator check kept the underlying transition value at None
  while the popup draft selected Dissolve at 0.6 seconds / 18 frames, then kept
  None and the idle square chrome after Cancel. Signed-candidate owner-finger,
  output-frame, save/reopen and current-session log proof remain in `test.md`.
- Package evidence for the changed NLE engine is `TaptionCoreEngine 219 / 219`
  PASS. The Clip Transition-focused subset is `42 / 42` PASS and the generic
  iOS Simulator test bundle compiles successfully. Installed-Simulator XCTest,
  representative-media pixels and physical-device behavior remain open in
  `test.md`. Previously recorded unchanged-package lanes remain
  `TaptionVideoOutputKit 13 / 13`,
  `TaptionSubtitlePolicy 31 / 31`, `TaptionThemeKit 25 / 25`,
  `TaptionAvatarPolicy 9 / 9`, `TaptionBottomMenuKit 9 / 9`,
  `TaptionSpeechPolicy 10 / 10` and `TaptionCutAnalysisKit 115 / 115`.
- Signed Release archive/export are PASS for source SHA
  `6c63cd5099e2bbd1787204ad6a64adcf0ac3e62f`; the exported IPA independently
  reads back `00.01.75 (177)`, `com.taption.studio`, the same embedded SHA and
  an Apple Distribution signature for team `4FWG8XXYM7`. TestFlight delivery
  `a1bd6ac5-f64e-46dd-a9f9-73e967f2df21` is `VALID`, `INTERNAL_ONLY` and not
  expired. App Store Connect API and UI readback both show build `177` as
  `테스트 중` in the `Internal` group with one tester; the group tester screen
  reports that tester as installed on `00.01.75 (177)`.
- The connected iPad Pro 12.9-inch Release build, install, app-list readback and
  launch are PASS for `com.taption.studio`, `00.01.75 (177)`; post-launch process
  readback found PID `2563`. The installed app was produced from local build
  provenance SHA `6c63cd5099e2`, but `devicectl` exposes no independent installed
  executable/SHA readback, so that narrower claim remains unproved. iPhone
  install/readback and automated matrices remain pending.
- The App Store Connect tester-row installation status is independent from the
  connected-iPad readback. Owner-finger motion, optical layout, VoiceOver,
  output-pixel, XCUITest and thermal observations remain separate physical
  gates even when install and launch pass.
- D3 performance repair/recheck and Release repetition of both the Speaker
  repair and the passing Debug HEVC-alpha proof remain pending and must use only
  this exact candidate after archive provenance is recorded.
- Cut Analysis v1.3 remains unsealed. This candidate ships the unchanged
  `TaptionCutAnalysisRuntime 1.2.0` and does not claim v1.3 adoption.
