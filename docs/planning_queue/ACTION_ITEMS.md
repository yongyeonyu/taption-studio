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

- remaining live action item count: `8`
- current active order: `1 / 8`
- current active item: `touch-latency-procreate-class-input-pipeline`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item:
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate.
  2. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open.
  3. UI polish: connected-iPad STT bottom-menu progress visibility proof is
     still open.
  4. App Store closeout: account-side App Store Text, metadata, privacy,
     screenshots, review notes, and paid pricing are still unverified.
  5. NLE compatibility: external interchange research/package design and
     connected-device multiclip touch proof remain open.
  6. iPhone support: low-end phone connected-device performance proof is still
     required before changing release target family.
  7. High-tier STT1/STT2/VAD: owner enablement and accepted connected-device
     proof remain required before public/default exposure.
  8. RNNoise: model license/App Review approval plus connected/low-end
     performance proof remain required before user-visible UI.
- order:
  1. `touch-latency-procreate-class-input-pipeline`
  2. `recognition-model-lifecycle-hardening`
  3. `ui-polish-file-info-exit-auto-caption-progress`
  4. `app-store-closeout`
  5. `nle-project-compatibility-and-multiclip-editing`
  6. `ipad-portrait-refinement-and-iphone-support`
  7. `high-tier-stt1-stt2-vad-ensemble`
  8. `rnnoise-audio-noise-reduction`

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

## P0. Recognition / Whisper / STT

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

## P0. UI / Editor Interaction

### `ui-polish-file-info-exit-auto-caption-progress`

- Requirement:
  - Remove the background behind the file information text at the top of the
    video player widget in both iPad and iPhone modes.
  - Remove the border box around the `Exit` menu in both iPad and iPhone modes.
  - In iPad mode only, show the Auto Caption progress bar directly under the
    `Auto Caption` menu text while subtitle generation is running.
  - The Auto Caption menu text must keep the same top alignment and vertical
    position whether the progress bar is visible or hidden. Showing progress
    must not make the menu text jump.
  - The Auto Caption progress bar must be visually frontmost and remain visible
    above overlapping menu/timeline layers.
- Remaining actions:
  1. Capture connected-iPad STT / bottom-menu frontmost runtime proof after host
     Automation Mode timeout is stable, using
     `run_stt_installed_small_prewarm_beta_plan.sh` or an equivalent current STT
     progress beta plan.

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
- Remaining actions:
  1. Research LumaFusion, VLLO, and Final Cut Pro project/interchange formats
     before any external compatibility implementation. Prefer documented,
     legally safe interchange formats such as FCPXML, EDL, XML, or package
     export where available; do not write private proprietary project bundles
     unless the format is documented and allowed.
  2. Define Taption's native project file/package structure so it preserves
     media references, clip timing, cuts, captions, waveform/VAD/STT artifacts,
     edit history, and export settings without losing compatibility metadata.
  3. Add import/export compatibility gates for each supported external NLE path:
     media relinking, clip order, clip boundaries, timeline timebase, caption
     text/timing, and round-trip loss reporting.
  4. Capture connected-device touch proof for the visible multiclip controls and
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
