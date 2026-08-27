# Taption 00.01.72 (174)

- Release app version: `00.01.72`
- Document version: `00.01.72-ios`
- App build number: `174`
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

- Version/document agreement and the isolated release checkpoint must pass for
  this candidate before install or distribution.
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
- The Speaker-style crash repair on clean app-source main
  `9029278b5c28297ac22a7276f25d23534e630e3a` has an exact iPad Debug
  and compact-iPhone Debug automation PASS:
  `testSpeakerStylePopupCoversAllSlotsAndSaveCancelReopen` is 1 / 1 PASS on
  both the crash-origin iPad Pro 12.9-inch (6th generation) and iPhone 14 Pro,
  with all four slot cards, prefix, color, border, Save, relaunch and
  outside-dismiss paths exercised. Installed-app readback is
  `com.taption.studio`, `00.01.72 (174)` on both devices; the matching installed
  build product records the clean app-source SHA. The iPad crash inventory
  stayed `34 -> 34`, the iPhone inventory stayed `0 -> 0`, and current-session
  automation logs were collected from both. Test-only commit
  `a1f2ca07b` makes outside-dismiss coordinates relative to the popup so compact
  iPhone automation cannot hit Dynamic Island system chrome. Owner-finger,
  VoiceOver, Dynamic Type and signed-Release repetition remain pending and are
  not implied by these Debug XCUITest results.
- The Clip Transition and zero-gap subtitle-snap batch is focused PASS: 11 / 11
  Debug unit tests on the connected iPad, 15 / 15 on compact iPhone Simulator,
  15 / 15 on regular iPad Simulator and the full subtitle gesture-manager suite
  at 86 / 86 on regular iPad Simulator. Generic iOS build is PASS. A non-
  XCUITest iPad Simulator check kept the underlying transition value at None
  while the popup draft selected Dissolve at 0.6 seconds / 18 frames, then kept
  None and the idle square chrome after Cancel. Signed-candidate owner-finger,
  output-frame, save/reopen and current-session log proof remain in `test.md`.
- Package evidence remains PASS because this candidate changes no package:
  `TaptionCoreEngine 206 / 206`, `TaptionVideoOutputKit 13 / 13`,
  `TaptionSubtitlePolicy 31 / 31`, `TaptionThemeKit 25 / 25`,
  `TaptionAvatarPolicy 9 / 9`, `TaptionBottomMenuKit 9 / 9`,
  `TaptionSpeechPolicy 10 / 10` and `TaptionCutAnalysisKit 115 / 115`.
- TestFlight archive/export/upload, App Store Connect processing and internal
  tester visibility are pending and remain separate facts.
- Candidate-wide iPad/iPhone install, independent embedded-SHA readback,
  launch/log and automated matrices remain pending beyond the exact iPad
  Speaker subgate above. Owner-finger motion, optical layout, VoiceOver,
  output-pixel and thermal observations remain separate physical gates even
  when automation passes.
- Exact signed-Release cold-build, D3 performance repair/recheck and Release
  repetition of both the Speaker repair and the passing Debug HEVC-alpha proof
  are pending and must not reuse the failed `00.01.71 (172)` binary.
- Cut Analysis v1.3 remains unsealed. This candidate ships the unchanged
  `TaptionCutAnalysisRuntime 1.2.0` and does not claim v1.3 adoption.
