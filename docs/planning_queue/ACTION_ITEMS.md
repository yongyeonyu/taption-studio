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

- remaining live action item count: `14`
- current active order: `1 / 14`
- current active item: `touch-latency-procreate-class-input-pipeline`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item:
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate.
  2. iPad keyboard stuck dismissal: latest real-device logs must be captured and
     the unexpected keyboard popup that does not disappear must be fixed.
  3. Video player canvas controls: top-left project-wide resolution/aspect/fit
     menu plus top-right current-video info widget are not implemented yet.
  4. Video player clip delete: a separate top-right video-player `X` next to
     the current-video info widget should delete the current NLE clip, close the
     gap by pulling later timeline content forward, and mechanically clean
     subtitle/VAD timing.
  5. Playhead subtitle preview: the subtitle preview text box to the right of
     the playhead should render active subtitle text in fluorescent yellow.
  6. Zoom Window Duration setting: add a Settings slider that controls how many
     seconds are visible when the triangle zoom widget opens; range is 5-20
     seconds.
  7. NLE gap snap: selected left-edge double tap/drag should close the previous
     clip gap and update subtitle timing without rerunning STT/VAD/Whisper.
  8. Manual VAD menu: automatic VAD must stop, and speech-region detection
     should run only after the owner opens the VAD popup and confirms.
  9. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open; Medium must be fixed
     before release, using an alternate acceptable Medium model if the current
     model route remains unavailable.
  10. App Store closeout: account-side App Store Text, metadata, privacy,
     screenshots, review notes, and paid pricing are still unverified.
  11. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
     LumaFusion/VLLO project formats stay blocked, and connected-device
     multiclip touch proof remains open.
  12. iPhone support: low-end phone connected-device performance proof is still
     required before changing release target family.
  13. High-tier STT1/STT2/VAD: STT2 regional-specialized models and the
     higher-tier ensemble are required follow-ups; accepted connected-device
     proof remains required before public/default exposure.
  14. RNNoise: RNNoise implementation is required for the ensemble path; model
     license/App Review approval plus connected/low-end performance proof remain
     required before user-visible UI.
- order:
  1. `touch-latency-procreate-class-input-pipeline`
  2. `ipad-keyboard-spurious-popup-stuck-dismissal`
  3. `video-player-canvas-resolution-aspect-fit-controls`
  4. `video-player-top-right-clip-delete-and-subtitle-cleanup`
  5. `playhead-subtitle-preview-fluorescent-yellow-text`
  6. `timeline-zoom-window-duration-setting`
  7. `nle-selected-clip-gap-snap-and-subtitle-time-ripple`
  8. `manual-vad-menu-and-explicit-speech-region-detection`
  9. `recognition-model-lifecycle-hardening`
  10. `app-store-closeout`
  11. `nle-project-compatibility-and-multiclip-editing`
  12. `ipad-portrait-refinement-and-iphone-support`
  13. `high-tier-stt1-stt2-vad-ensemble`
  14. `rnnoise-audio-noise-reduction`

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
  4. Batch connected-iPad proof with the NLE UI proof pass when the waveform/clip
     unification, subtitle-slice conflict, and clip-delete routes are ready; keep
     detailed logs for precise debugging instead of treating install success as
     behavior proof.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `ipad-keyboard-spurious-popup-stuck-dismissal`

- Owner request: a real iPad session showed the software keyboard suddenly
  popping up and then refusing to disappear; add a fix item based on current
  device logs.
- Current evidence:
  1. Standard iCloud lookup under `~/Library/Mobile Documents/**/TaptionLogs`
     found the TaptionLogs folder but no `TaptionLogs-*.txt` payload in this
     session, so the implementation pass must first collect the latest
     app-container/iCloud log from the affected iPad.
  2. Latest local device automation logs contain keyboard/text-focus diagnostic
     fields, but they are not enough to prove the specific stuck-keyboard
     incident without the owner-session log.
- Remaining actions:
  1. Capture the affected iPad's latest Taption log and narrow the event chain
     around `keyboard_visible`, `keyboard_height`,
     `keyboard_retention_active`, pending explicit keyboard hide, first
     responder registration, and `text_focus` phases.
  2. Identify the path that opens the keyboard without an explicit subtitle text
     edit request, including playback selection sync, timeline navigation,
     keyboard-retention responder, preserved focus acquisition, and subtitle
     editor transfer.
  3. Fix dismissal so outside tap, explicit keyboard hide, leaving edit mode,
     clip/timeline selection, popup presentation, and playback/navigation
     cancel pending focus acquisition, release keyboard retention, and resign
     any stale first responder.
  4. Keep intentional keyboard-preserving flows intact: owner-enabled text edit,
     LOCK/continuous subtitle editing, subtitle editor transfer, boundary drag
     preservation, and hardware-keyboard navigation must not regress.
  5. Add focused unit/source coverage for explicit keyboard hide, stale refocus
     suppression, keyboard retention release, and same-segment blur behavior;
     then capture connected-iPad proof that the keyboard does not reappear or
     remain stuck after the reported workflow.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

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
  5. Keep export/render transform changes out of scope for the first
     implementation unless the owner separately asks for export output to use
     the same canvas transform; NLE clip delete/move timeline changes still must
     be reflected in exported output because export should match the edited
     timeline.
- Owner files:
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/LightweightVideoPlayerView.swift`
  - `ios/Taption/Core/Release/Media/VideoPresentationState.swift`

### `video-player-top-right-clip-delete-and-subtitle-cleanup`

- Owner request: restore the clip delete `X` route, but place it in the video
  player top-right area as a separate `X` next to the current video information
  widget instead of returning it to the video player bottom. Deleting the current
  clip should also mechanically clean up subtitles and any already-computed VAD
  ranges for the removed clip range.
- Remaining actions:
  1. Add a video-player top-right current-video information widget plus a
     separate adjacent `X`; keep the top-left video-player menu reserved for
     project-wide resolution/aspect/fit controls.
  2. Resolve the delete target as the selected NLE clip first, then the
     playhead/current video clip when no explicit clip is selected; disable or
     hide the action when no NLE clip target exists.
  3. Show a destructive confirmation that names the target clip and summarizes
     subtitle cleanup before applying the delete.
  4. Delete the target clip through the NLE planner/model path, rebuild
     multisource playback, preserve undo/autosave/progressive snapshot safety,
     seek to a valid neighboring clip or timeline frame, and log the result.
  5. Close the deleted clip gap by pulling later timeline content forward by the
     removed duration.
  6. Clean subtitles mechanically without rerunning Recognition, VAD, or
     Whisper: remove subtitle rows that belong to the deleted clip range, then
     recalculate and renumber remaining subtitle timing after the gap-close
     shift.
  7. If VAD speech ranges already exist, delete the ranges in the removed clip
     span and shift/edit the remaining ranges with the same gap-close timing
     policy.
  8. Verify the exported final video/subtitle output matches the edited timeline:
     the deleted clip is gone, later clips are pulled forward with no gap, and
     subtitle/VAD timing reflects the same shift.
- Owner files:
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`

### `playhead-subtitle-preview-fluorescent-yellow-text`

- Owner request: change the subtitle text color in the subtitle preview text box
  to the right of the playhead to fluorescent yellow, so the active subtitle is
  easier to recognize while editing and playback are moving.
- Remaining actions:
  1. Update the playhead-right subtitle preview widget so non-empty active
     subtitle text renders in fluorescent yellow.
  2. Keep the empty `No Subtitle` state muted, and do not change the time/frame
     widget color or layout.
  3. Preserve the existing playhead preview text-box sizing, placement,
     line-limit, width measurement, and overlap guards.
  4. Add focused coverage for the active-subtitle color contract and keep the
     existing playhead widget width/placement diagnostics passing.
- Owner files:
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`

### `timeline-zoom-window-duration-setting`

- Owner request: add a Settings screen control for the triangle zoom widget so
  the owner can choose how many seconds are visible in one zoomed window when
  the triangle zoom button is pressed.
- UI title decision: use `Zoom Window Duration`.
- Remaining actions:
  1. Add a `Zoom Window Duration` slider to the relevant Settings / editor
     interface settings screen.
  2. Clamp the setting to a 5-second minimum and 20-second maximum, with the
     displayed value shown in seconds.
  3. Preserve the current triangle-zoom visible-duration default if one already
     exists; if no explicit default exists, use a reasonable midpoint default
     during implementation and record that choice in the proof.
  4. Apply the setting only to the triangle zoom widget's visible time span, not
     to unrelated timeline zoom scale, waveform height, or playback speed.
  5. Persist the value through saved defaults/settings reload, and keep
     waveform, subtitle segment, clip segment, ruler, and playhead positions
     synchronized when the zoom window duration changes.
  6. Add focused coverage for min/max clamping, persistence, and zoom-window
     sync across waveform/subtitle/clip/playhead layers.
- Owner files:
  - `ios/Taption/UX/Common/EditorInterfaceSettings.swift`
  - `ios/Taption/ContentView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `ios/Taption/UI/Release/TimelineContexts.swift`
  - `ios/TaptionTests/UX/EditorInterfaceSettingsTests.swift`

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
  4. If VAD speech ranges already exist, delete ranges overlapping the removed
     gap and shift/edit affected ranges with the same selected-gap-close timing
     policy.
  5. Renumber subtitles, preserve undo/autosave/progressive snapshot safety, seek
     to the new selected clip start, rebuild NLE multisource playback, and log
     the snap result.
  6. Do not rerun Recognition, VAD, Whisper, or export/render transforms as part
     of this first implementation.
  7. Verify exported output uses the same post-gap-close timeline/subtitle state
     as the editor and project save/reopen state.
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
     waveform loading intact, but leave speech ranges empty until the owner runs
     manual VAD or starts Auto Caption.
  2. Add a bottom-menu `VAD` button immediately after `Auto Caption`.
  3. Show a VAD settings popup before running detection; reuse the existing
     preset/custom/advanced VAD controls.
  4. Make `Apply & Start` save the selected VAD settings, clear stale speech
     ranges, start explicit speech-region detection for the current media, and
     display progress.
  5. When Auto Caption / Whisper starts and no current VAD speech ranges exist,
     run VAD first, then continue Whisper/STT from those detected speech ranges.
  6. Keep results runtime-only: populate waveform/timeline speech ranges for
     checking and snapping, but do not create subtitle rows or export data.
  7. After clip delete, gap snap, or other NLE timeline edits, delete/shift/edit
     the runtime VAD speech ranges with the same timing policy used for subtitle
     rows so VAD overlays stay synchronized.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. Medium must be fixed before release; if the current
     Medium model route keeps failing, connect an alternate acceptable Medium
     model instead, but keep the gate blocked until Taption-controlled
     manifest/checksum/download/relaunch proof exists for that exact model.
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
  1. Fix Medium availability before release. Keep Medium unavailable only until a
     Taption-controlled manifest entry is paired with actual connected-iPad
     post-relaunch no-redownload proof for the chosen Medium model
     (`medium_multilingual` or an accepted replacement Medium route).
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
  2. Capture one batched connected-device touch proof for visible multiclip
     controls, unified waveform/clip movement, subtitle slice after clip
     gestures, and the video-player top-right `X` / clip-delete route before
     treating simulator UI proof as physical interaction closure. Preserve
     precise per-route logs for debugging.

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

- Product direction: add STT2 regional-specialized models and implement the
  higher-tier STT/VAD/RNNoise ensemble path. This is not discarded as
  post-release optional polish, but public/default exposure remains gated by
  license, quality, and connected-device proof.
- Keep single-model Recognition as default until the ensemble proof passes.
- High-tier ensemble stays hidden/internal until connected-device
  memory/thermal/performance proof passes.
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. If the owner approves public/default high-tier exposure, rerun the
     connected-device mitigation proof on the target build/media before
     enabling it for users.
  3. Build a separate STT2 model list/download surface. STT2 must add
     regional/language-specialized models where they beat the multilingual
     default for the user's app language, and candidates must be
     commercial-use-safe only.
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
- required ensemble integration
- release/premium surface decision
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Integrate RNNoise into the higher-tier ensemble path after the wrapper and
     processing proof are accepted; keep the user-visible route gated until
     license/App Review/performance proof passes.
  4. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  5. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.
