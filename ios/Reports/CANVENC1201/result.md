# CANVENC1201 — canvas adjustments in the encoded output, BOKKI encoder

ADR: `docs/product_behavior/CANVAS_EXPORT_ENCODER_DESIGN.md` (accepted
2026-12-01: option B, connected as B1; legacy positions centre; Speed Cut
notice then export).

## Cause

- Burned export already read `VideoCanvasDisplaySettings`, but the preview
  stored `positionX/Y` as finger translation in the preview container's points
  (+Y down) while `BurnedSubtitleVideoExportRenderer.transformedSourceFrame`
  added the same number as render pixels in Core Image space (+Y up). The
  stored value also depended on the device's preview size.
- FINALiER's `HardwareVideoEncoder` was already ported from BOKKI Encoder
  (`taption-encoder` `1fab2e4`) and pins `bokki-encoder-kit` 1.0.0; what still
  differed was BOKKI's HEVC writer rule (bitrate formula, 1 s keyframes).

- Pre-existing, found by the parity test: `transformedSourceFrame` translated
  to the fit/fill origin before scaling, so on a canvas of another aspect
  the exported picture sat off-centre (measured 548 vs 496 px top edge on a
  1080 × 1080 canvas). Fixed: scale first, then translate.

## Solution (paths)

- `ios/Taption/Core/Release/Media/VideoPresentationState.swift`: position is a
  canvas fraction; `VideoCanvasDisplayLayout.positionOffset`/`positionFraction`;
  Codable keys `positionXRatio`/`positionYRatio`, manifest keys
  `position_x_ratio`/`position_y_ratio`; legacy keys ignored (centre);
  `isSourcePresentation`.
- `ios/Taption/UI/Release/VideoPlayerPanelView.swift` (drag converts points ↔
  fraction), `LightweightVideoPlayerView.swift` (fullscreen layer offset),
  `ContentViewModel+Settings.swift` (log keys), `Resources/FactoryDefaults.json`.
- `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift`:
  `transformedSourceFrame` uses `positionOffset` in render pixels and flips Y
  for Core Image; HEVC final encoder gets the BOKKI keyframe interval.
- `ios/Packages/TaptionVideoOutputKit/.../BokkiHEVCWriterEngine.swift` (copy of
  BOKKI Encoder `HW_AppleHEVCCodecAlgorithm.swift` @ `8034ef7` lines 796–809,
  1089–1092); `VideoOutputSourceFidelityPolicy.swift` (HEVC base bitrate);
  `HardwareVideoEncoder.swift` (`maxKeyFrameInterval`, readback).
- Speed Cut: `ContentViewModel+ExportVideo.swift`, `AppUIStrings.swift`,
  `Language/screens/import_export.json` (+ generated resources):
  `smartCutExportCanvasNotAppliedMessage` (EN + KO).
- Not copied from BOKKI Encoder: file-to-file reader/transcoder (~10k-line
  dependency closure incl. AV1 pipeline), FFmpeg/libVLC fallback (LGPL, legal
  approval pending), ads/Stars.

## Acceptance criteria

1. Exported picture rectangle equals the preview rectangle as fractions of
   their frames, on iPad- and iPhone-sized containers (≤ 1 output pixel), and
   moves right/down when dragged right/down.
2. Same stored position gives the same fraction on both devices.
3. Legacy positions decode centred; new values round-trip (JSON, manifest).
4. HEVC output: BOKKI bitrate base (source floor and 120 Mbps cap kept),
   keyframe at most every second, output PTS/duration equal input frames.
5. Speed Cut with a changed canvas shows the notice and exports the original.

## Evidence

All bundles under `/Volumes/TaptionScratch2/CANVENC1201/`; simulator
CANVENC1201-iPad.

- Baseline `before.xcresult` (snapshot `src-before` = HEAD `f45000251` +
  visibility-only renderer change + parity test): 3/3 parity tests failed,
  10 issues — the test fails without the fix.
- Package `pkg.xcresult` (macOS, hardware HEVC): 29/29 passed. Keyframe test:
  readback 30, gaps ≤ 30, ≥ 4 sync frames, PTS/duration kept; the 90-frame
  control gives fewer sync frames (first-run unset control did not
  discriminate and was replaced).
- After-fix `after2.xcresult`: 72/72 passed, 0 failed/skipped; all requested
  selectors present (VideoCanvasExportParityTests ×5 incl. both container
  arguments, VideoPresentationStateTests, LightweightVideoPlayerViewTests,
  ContentViewModelTests NLERuntimeRestore/HistoryNavigation).
- Simulator before/after frames (`ev-before`/`ev-after.xcresult`, 1/1 each;
  temporary renderer test removed afterwards): `evidence/before_*.png`,
  `evidence/after_*.png`. Green = preview rectangle drawn on the export
  frame. Before: picture off the outline (fit 1:1 shifted down ~52 px; custom
  50 % stayed centred instead of right/down). After: picture fills the
  outline in all three cases (1:1 fit, 1:1 custom right 20 %/down 10 %, 9:16
  custom up 10 %).
- `git diff --check`, `build_localization.py check`,
  `validate_documentation.py` (155 files): all pass.

## Remaining gates

- Physical iPad/iPhone export proof (`docs/planning_queue/ACTION_ITEMS.md` §2A CANVENC1201).
- Final Cut/third-party transform mapping not verified.
- No commit (not requested).

## Package.resolved

- The package test run (`pkg.xcresult`, 02:40) resolved dependencies without
  the pinned-file flag. It rewrote the app's
  `project.xcworkspace/.../Package.resolved` (floated pins, e.g. 1.5.1 → 1.6.1,
  2.4.2 → 2.5.2) and created `ios/Packages/TaptionVideoOutputKit/Package.resolved`.
  Unintended side effects; not committed. Restored to HEAD and the generated
  file removed after commit `ed5779525`.
- Consequence: `after2`/`ev-*` app tests built against those floated pins.
  The changed code does not use those dependencies, but a re-run with
  `-onlyUsePackageVersionsFromResolvedFile` is an open gate.

## Merge into main (2026-12-04)

- Cherry-picked onto main `0b07c8f66` from the detached worktree
  `.claude/worktrees/affectionate-albattani-cd7a34` (owner: "합치고 테스트").
  Conflicts: `docs/README.md` (row kept beside `PERSONALIZATION_AI_DESIGN.md`),
  `docs/planning_queue/test.md` (deleted on main; the physical check moved to
  `ACTION_ITEMS.md` §2A and the open gate to "In source, open gates only"),
  `LanguageCatalog.json` (regenerated by `build_localization.py write`; `check`
  passes).
- Pinned-dependency gate closed: `merge.xcresult` on a clean snapshot of the
  merged HEAD (`-onlyUsePackageVersionsFromResolvedFile`, simulator
  CANVENC1201-iPad): 99/99 passed, 0 failed/skipped. Every requested selector
  ran, plus `VideoPlayerPanelViewportPolicyTests` (27) for the later
  `PRVCTR1201` change to the same panel file. The main tree itself did not
  compile then because of another session's uncommitted BYOA files.
- Not rerun: the macOS package tests (`BokkiHEVCWriterEngineTests`, 29/29 on
  2026-12-02).
