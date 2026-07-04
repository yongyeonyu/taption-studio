# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for every remaining Taption action
  item. Do not keep a separate live NLE queue, Whisper queue, roadmap queue, or
  handoff-only queue outside this file.
- Completed work and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and Jammini handoffs are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- UI / UX baselines may change when the owner explicitly requests a new
  direction; preserve unrelated behavior outside that requested scope.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest local checkpoint: `01.00.56 (113)`
- latest TestFlight result: build `113`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `81a21000-87df-4566-8dbc-d3ee2b989c4e`
- latest connected-iPad NLE playback proof is
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
  plus strict real-device proof gate
  `current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66`.
  Latest connected-iPad visual proof is
  `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`.
  Latest connected-iPad AV1 route/cancel proof is
  `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`.
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `10`
- current active order: `1 / 10`
- current active item: `touch-latency-procreate-class-input-pipeline`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item:
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate.
  2. Video player canvas controls: top-left project-wide resolution/aspect/fit
     menu plus top-right current-video info widget are not implemented yet.
  3. NLE gap snap: selected left-edge double tap/drag should close the previous
     clip gap and update subtitle timing without rerunning STT/VAD/Whisper.
  4. Manual VAD menu: automatic VAD must stop, and speech-region detection
     should run only after the owner opens the VAD popup and confirms.
  5. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open.
  6. App Store closeout: account-side App Store Text, metadata, privacy,
     screenshots, review notes, and paid pricing are still unverified.
  7. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
     LumaFusion/VLLO project formats stay blocked, and connected-device
     multiclip touch proof remains open.
  8. iPhone support: low-end phone connected-device performance proof is still
     required before changing release target family.
  9. High-tier STT1/STT2/VAD: owner enablement and accepted connected-device
     proof remain required before public/default exposure.
  10. RNNoise: model license/App Review approval plus connected/low-end
     performance proof remain required before user-visible UI.
- order:
  1. `touch-latency-procreate-class-input-pipeline`
  2. `video-player-canvas-resolution-aspect-fit-controls`
  3. `nle-selected-clip-gap-snap-and-subtitle-time-ripple`
  4. `manual-vad-menu-and-explicit-speech-region-detection`
  5. `recognition-model-lifecycle-hardening`
  6. `app-store-closeout`
  7. `nle-project-compatibility-and-multiclip-editing`
  8. `ipad-portrait-refinement-and-iphone-support`
  9. `high-tier-stt1-stt2-vad-ensemble`
  10. `rnnoise-audio-noise-reduction`

## P0. Complete NLE / Playback Speed

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Remaining actions:
  1. Keep any future physical same-direction two-finger drag as a separate
     proof row if XCTest or manual production observation can emit real UITouch
     evidence; do not merge it with the internal replay row.
  2. Rerun connected-iPad comprehensive proof with
     `--require-xcui-trackpad-two-finger-slice-proof` only after the physical body
     can emit current-session slice mode, visual, request, drag-summary, and
     model-commit evidence.
  3. Keep touch widget, playhead, subtitle boundary handles, red slice handle,
     and global canvas movement as separate report rows so future regressions do
     not hide under one broad touch pass.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `video-player-canvas-resolution-aspect-fit-controls`

- Owner request: clips can have different source resolutions and aspect ratios,
  so the video player top bar needs a left-side project-wide resolution/aspect
  and fit menu, plus a right-side current-video information widget.
- Remaining actions:
  1. Add a video-player top bar where the left side opens the project-wide
     `Resolution`, `Aspect Ratio`, `Fit Method`, and `Custom Adjust` menu, and
     the right side shows the existing current-video information widget/source
     metadata entry point.
  2. Provide common video-app presets for resolution/aspect ratio and fit
     methods: source/custom, common SD/HD/UHD/social/ultrawide sizes, common
     aspect ratios, and fit/fill/stretch/actual/custom display behavior.
  3. Apply the selected canvas/display setting project-wide to all clips,
     persist it through project save/autosave/reopen, and default old projects
     to source/source/fit.
  4. Add detailed custom controls for linked scale, scale X/Y, position X/Y,
     and reset.
  5. Keep export/render behavior out of scope for the first implementation
     unless the owner separately asks for export output to use the same canvas
     transform.
- Owner files:
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/LightweightVideoPlayerView.swift`
  - `ios/Taption/Core/Release/Media/VideoPresentationState.swift`

### `nle-selected-clip-gap-snap-and-subtitle-time-ripple`

- Owner request: after shortening a clip creates a gap, double-tapping or
  dragging the following selected clip's left edge should snap that clip to the
  previous clip, then mechanically update subtitle timing without rerunning
  STT/VAD/Whisper.
- Remaining actions:
  1. Add a selected-clip-only previous-gap close operation that moves the selected
     clip's leading edge to the previous same-track clip's end while preserving
     the selected clip's source range and leaving following clips unchanged.
  2. Trigger the snap from both selected left-edge double tap and leftward drag
     when a previous same-track gap exists; keep existing trim/lengthen controls
     available outside this snap path.
  3. Recalculate subtitles for the closed gap only: delete any real subtitle that
     overlaps the removed gap, shift only subtitles fully contained in the
     selected clip's original range left by the closed gap amount, and leave
     subtitles after the selected clip unchanged.
  4. Renumber subtitles, preserve undo/autosave/progressive snapshot safety, seek
     to the new selected clip start, rebuild NLE multisource playback, and log
     the snap result.
  5. Do not rerun Recognition, VAD, Whisper, or export/render transforms as part
     of this first implementation.
- Owner files:
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `ios/Taption/UX/Release/SubtitleTimelineRows.swift`

## P0. Recognition / Whisper / STT

### `manual-vad-menu-and-explicit-speech-region-detection`

- Owner request: remove automatic VAD when files are loaded, then add a `VAD`
  menu immediately to the right of `Auto Caption` so speech-region detection
  starts only after the user opens a detailed VAD settings popup and confirms.
- Remaining actions:
  1. Stop automatic VAD on media open, editor settings changes, saved-default
     settings loads, and NLE multisource waveform reloads; keep automatic
     waveform loading intact.
  2. Add a bottom-menu `VAD` button immediately after `Auto Caption`.
  3. Show a VAD settings popup before running detection; reuse the existing
     preset/custom/advanced VAD controls.
  4. Make `Apply & Start` save the selected VAD settings, clear stale speech
     ranges, start explicit speech-region detection for the current media, and
     display progress.
  5. Keep results runtime-only: populate waveform/timeline speech ranges for
     checking and snapping, but do not create subtitle rows or export data.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. The current Medium no-manifest rejection path is proven
     and must stay blocked until that manifest proof exists.
  2. Add accepted remote-download behavior before public release. Local partial-folder,
     checksum-mismatch repair, storage-pressure cleanup, and download-failure
     rollback are in place, but connected-iPad post-relaunch proof for
     Medium after a clean manifest-accepted download remains open.
  3. Implement accurate progressive Whisper publishing so reliable segments
     appear during Recognition without waiting for the full job to finish.
  4. Complete model metadata display follow-up for full detail surfaces. Version
     plus installed size now appears from cached install-info; checksum/source,
     install date, and local path category remain proof/detail fields until a
     dedicated expanded model-info surface is added. Keep update buttons visible
     only when a verified newer manifest version exists.
  5. Run the Medium regression audit against older working behavior, then attach
     connected-iPad proof for install, recognition, delete, and relaunch
     persistence before enabling public Medium download.
  6. Run the VAD-assisted Whisper accuracy benchmark on the same connected-iPad
     media with accepted reference transcript/timed rows, completed
     `disabled` / bounded `raw` / `overlap_merge` proof logs, WER/CER,
     timestamp drift, missed-speech, and coverage scoring. Keep the default path
     on the most accurate non-regressing result, not merely the fastest result.
  7. Capture a fresh connected-iPad accuracy-first live publishing proof. Stable
     rows may publish progressively, but unstable recognizing rows must stay out
     of the editable subtitle timeline until they are reliable.
- Medium unavailable improvement plan:
  1. Keep Medium unavailable until a Taption-controlled manifest entry is paired
     with actual connected-iPad post-relaunch no-redownload proof for
     `medium_multilingual`.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Keep the implemented menu rejection copy/log field split covered:
     diagnostics now distinguish `runtime_download_supported=false`,
     `model_gate_reason`, `manifest_gate_reason`,
     `manifest_gate_original_reason`, `medium_manifest_missing`,
     `medium_manifest_entry_invalid`, and `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` failing until
    connected-iPad post-relaunch Small/Medium/Large persistence proof is
    attached.
  - `release_wording_local_ml_resource` now has Help/App Review wording evidence
    attached and should remain passing unless that copy regresses.
  - `audit_medium_model_enablement_gate.py --require-blocked` must pass until
    Medium has both connected-iPad manifest-accepted download proof and
    post-relaunch Small/Medium/Large no-redownload proof. After those proofs are
    attached, the same audit should be moved to `--require-accepted` before
    public release.
  - `audit_whisper_model_storage_surface.py --require-pass` must keep passing so
    model storage stays in user-visible app-owned Documents storage rather than
    silently drifting back to private Application Support-only storage.

## P0. Real-Device Automatic Validation

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.56`,
     then verify metadata, privacy answers, screenshots, review notes, and paid
     pricing tier from the actual account UI before release. Local source copy
     and TestFlight delivery are audited, but account-side fields are still not
     proven.
  2. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

### `nle-project-compatibility-and-multiclip-editing`

- Direction: keep Taption's NLE path moving toward a video-editing program, not
  only a single-video subtitle editor. Completed simulator/local multiclip edit,
  waveform/VAD, save/reopen, perceived-delay, and analyzer proof history has
  moved to `docs/planning_queue/complete_action_item.md`.
- Local Taption package round-trip fixture/reporting and FCPXML compatibility
  reporting now pass at
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`.
- Remaining actions:
  1. Keep LumaFusion `.lfpackage` and VLLO project compatibility blocked until
     official schema documentation, vendor permission, or accepted user-owned
     sample evidence exists; do not synthesize private project bundles.
  2. Capture connected-device touch proof for the visible multiclip controls and
     top/right `X` clip-delete route before treating simulator UI proof as
     physical interaction closure.

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
- Remaining actions:
  1. Capture low-end phone connected-device performance proof before changing
     the Release target device family.

### `high-tier-stt1-stt2-vad-ensemble`

- Keep single-model Recognition as default.
- Optional high-tier ensemble is hidden/internal until connected-device
  memory/thermal/performance proof passes.
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. If the owner approves public/default high-tier exposure, rerun the
     connected-device mitigation proof on the target build/media before
     enabling it for users.
  3. Build a separate STT2 model list/download surface. STT2 candidates must be
     commercial-use-safe only, and must include both multilingual options and
     language-specialized options where they are better for the user's app
     language.
  4. Add app-language-aware STT2 selection planning: Korean UI should prefer a
     proven Korean-specialized model when its license, quality, and runtime
     proof beat the multilingual default; German should do the same for a
     German-specialized model; unsupported locales should fall back to the
     verified multilingual model.
  5. Keep STT2 model catalog entries fail-closed until license/commercial-use,
     model artifact checksum, byte size, version, runtime compatibility,
     privacy/App Review wording, and connected-device performance proof are all
     accepted.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  4. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.
