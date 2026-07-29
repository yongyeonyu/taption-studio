# ACTION_ITEMS.md

Only unfinished work belongs here. Keep implementation history, completed
proof and logs in Git or `ios/Reports/`.

## P0 — editor correctness and responsiveness

### Timeline navigation and geometry

- In normal mode and software/external-keyboard edit mode, keep the complete
  playhead handle and tail permanently fixed to one horizontal center X during
  playback, seek, scrub, pan and drag. No interaction may move it away from
  center.
- Direct touch and navigation-widget input must translate ruler, waveform,
  clip and subtitle lanes together beneath the fixed playhead through one
  retained frame-to-X transform at every zoom level.
- Pan and two-finger zoom must work when a gesture begins on the ruler, clip
  lane, subtitle lane or empty global canvas.
- Every drag input frame must update the player, subtitle editor, subtitle and
  clip highlights, waveform and visible timeline content to one exact frame
  without waiting for release.
- Every automated lane is model-route equivalent, so direct owner touch at all
  zoom levels, in normal, software-keyboard and external-keyboard edit modes,
  remains the only acceptance gate for the drag path.
- Treat that full-surface live synchronization as the prerequisite for every
  240 Hz benchmark. Never trade it away to meet a frame budget.
- Before waveform loading completes, ruler ticks, empty waveform grid, clip
  blocks, subtitle blocks and playhead must already use the same frame-to-X
  transform.

### Large-project benchmark

- Use the exact long-video project from the latest owner device log as the
  repeatable fixture; do not substitute short synthetic media.
- Release-frame decoder settle stays over the separate `100 ms` gate and is
  still measured apart from the synchronous commit, which lands immediately.
  Never hide decoder time inside the retained-timeline result or delay visible
  release-frame synchronization until decode completes.
- The terminal seek route decides the release cost: `reused_completed_seek`
  completes in `3.4 ms` with the main actor untouched, while
  `awaited_active_seek` takes `168 ms` and holds the main actor for `165 ms`.
  Exactly one lane per run falls into the slow branch. Relaxing the reuse guard
  is closed as an option — `PlaybackSeekPolicy` now classifies every refusal
  (`terminalScrubReuseRejection`) and documents why the in-flight case must
  still refuse: `completedScrubSeek` survives a newer preview seek, so reuse
  there would present a frame the player is leaving. Any remaining win has to
  come from the priming path below, not from widening reuse.
- Repeat 0%, repeated 50% and 100% lanes in both directions after any change.
  Require exact frame commit, no blank subtitle block/text, correct clip
  coverage and visible default/selected clip borders before accepting latency.
- Measure project open, pan, zoom, playback, cut and trim on the same source and
  exact source revision.
- Prioritize responsiveness over low memory/CPU usage, while retaining OS
  pressure and integrity safeguards.

## P1 — release gates

### Owner-run physical checklist — current device candidate

- Before each run, confirm the installed version/build, use the retained
  `How-to-Filter...` long project, and record iPad model, iPadOS and session
  start time. Save a screen recording and upload the newest current-session
  iCloud log; an older log or simulator run cannot close these gates.
- Use one consolidated owner session for the jointly verifiable iPad gates:
  `I` alignment, normal/software-keyboard/external-keyboard drag, playback
  boundary crossing, paused/playing pinch from every timeline surface,
  first/last trim arrows, first/middle/last editor focus, 0/50/100% round trips
  and actual `AVPlayerLayer` video pixels. Keep each metric and visible result
  separate even when they share the same recording and log package.
- Run the main-menu `I` alignment action 10–20 times across early, middle and
  late subtitles. The exact one/two-row boundary change, one active highlight
  and every synchronized surface must update before touch release. From
  `subtitle_tab_timing_budget` and `subtitle_boundary_adjusted`, report p50,
  p95, max and over-4.167ms count for `subtitle_publish_ms`,
  `history_dirty_commit_ms`, `subtitle_did_set_ms` and `timeline_splice_ms`;
  require `timeline_splice_installed=true`.
- At every zoom step, drag both directions in normal, software-keyboard and
  real external-keyboard edit modes. The complete center playhead stays fixed,
  and video, ruler, waveform, clip/subtitle lanes, active editor, selection and
  highlights present the same exact frame before release. No blank subtitle
  text/block, duplicate highlight, missing border or release-only update passes.
- Play continuously across several subtitle and clip boundaries. Require no
  boundary stutter, textless subtitle segment or frame disagreement between
  video, playhead, waveform, clips, subtitles and the active editor.
- Repeat two-finger zoom while paused and playing, beginning on ruler,
  waveform, clip, subtitle and global-canvas surfaces. Require
  `timeline_pinch_gpu_transform_budget` status `pass`, zero over-4.167ms
  callbacks, equal retained-surface frames/scales, live mini-map motion and no
  trailing/ghost cut-delete `×`; playback must not pause. Also require
  `timeline_gpu_waveform_budget` and both
  `timeline_vector_surface_budget` roles to stay within 4.167 ms, with no
  legacy waveform flash or blank/stale release frame.
- Trim the first and last clip edges and representative subtitle/clip
  boundaries at several zoom levels. Leading/trailing arrows must remain fully
  visible and directly touchable, every destination preview and arrow change
  must appear on the current input frame, and release must create exactly one
  model/undo/save commit. Reopen the project and confirm saved cut boundaries
  restore their delete control.
- Repeat short drags inside one subtitle and across the first/last subtitles.
  The selected editor row must use the edit-mode focus mechanism before,
  during and after handoff: first row moves from top to center, middle rows stay
  centered, and the final row moves from center toward the bottom. Base editor
  UI must not change during drag; warnings remain visible and software-keyboard
  segment text remains one top-aligned line.
- At 0%, repeated 50% and 100% positions in both directions, capture exact
  model-frame commit, input-to-next-presentation, raw display interval stalls,
  first intermediate exact seek and release decoder settle separately. Require
  synchronous work within 4.167 ms, visible presentation p95 within 8.333 ms on
  the 120 Hz iPad and decoder settle below 100 ms without delaying UI truth.
- Verify actual `AVPlayerLayer` video pixels in the preview with a system screen
  recording or screenshot. App-internal `drawHierarchy` output is not video
  proof.
- Repeat shared layout, touch and software/hardware-keyboard behavior on iPhone
  rather than inferring it from iPad. Also verify long analysis through
  Home/lock and report OS expiration separately from app correctness.

### Release-seek and retained-surface gates still awaiting device proof

- Terminal decode cost is the open number: `209-242 ms` against the separate
  `100 ms` gate. The predictive release-seek path exists behind
  `AISS_RELEASE_SEEK_PRIMING` (`TimelineReleaseSeekPriming`, default **off**),
  so the remaining work is the device A/B, not the implementation. Keep the flag
  fixed across cycles or run both arms in one cycle; a constant-velocity sweep
  legitimately reports `priming_issued = 0`, so never read that field as proof
  the primer did or did not run.
- The 666 reverse transform is fixed in code: the redundant geometry writer in
  front of re-materialization settling ticks is removed while a display link is
  running (`TimelineTrackHostView.settlingTickOnMaterializedGeometry()` and
  `synchronizeRenderClockGeometry()`). The device still has to read the verdict:
  require `retained_subtitle_transform_reverse_count = 0` with the tick and
  transform counts still matching.
- The trim/retime stale resident-page hypothesis has its instrument
  (`TimelineRetainedLaneResidencyPolicy` plus its probe tests, which reproduce
  the reported `-5481.5` from a page 5,499 pt ahead of live) but no device
  verdict.
- The keyboard lanes were blocked by the promoted scrub surface swallowing
  accessibility, hidden in 663; a physical re-run decides.
- Two narrower XCUITest preconditions remain in the 9/9 suite.
- **Above all of the above: physical XCUITest cannot start.** Three consecutive
  builds each timed out enabling automation mode at 60.13 seconds — one
  hardcoded timeout expiring cleanly, with a fresh runner process each time,
  while the same iPad on the same OS build had established automation mode in
  under half a second earlier the same day and DDI, pairing and versions all
  check out. Note that `host-automation-mode.log` describes the Mac, not the
  iPad — `automationmodetool` is a macOS binary, and reading it as device state
  once sent this to the wrong owner.

### Performance

- Keep drag and playback frame work inside the active display budget on the
  current iPad and the oldest supported device.
- Keep synchronous per-input work within the 240 Hz work budget (`4.167 ms`)
  while judging input-to-visible presentation against the physical display
  interval (`8.333 ms` on a 120 Hz iPad). Report p50, p95, max, timeouts and raw
  display-link stalls as separate facts.
- Measure rather than infer improvements: p50/p95/max, invocation count, CPU,
  RSS and visible behavior must be correlated to one run.
- Do not accept a faster path that freezes playhead/video or delays clip edits.

### Compatibility and release

- Open
  `ios/Reports/ValidationEvidence/NLECompatibility-01.06.19-651/taption-perf-30m.lfpackage`
  in LumaFusion. Verify its packaged 1,805-second video, 1,000 editable title
  clips, linked media and first/middle/last text and timing. The local
  writer/importer summary is
  `ios/Reports/ValidationEvidence/nle_project_compatibility_report_20260728.json`;
  regenerate the focused xcresult if a run-count proof is needed, because the
  651 result bundle is no longer on disk.
- Export a Taption project and FCPXML/FCP bundle from the current build, then
  reopen the Taption project and open the Final Cut outputs in Final Cut Pro.
  Verify media relink, single-track clip order/in-out points and
  first/middle/last editable caption text/timing. Do not claim external-app
  compatibility from local schema tests alone.
- Review and approve the codec/Whisper/VAD notice packet at
  `ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json`.
  The pinned source/framework hashes, all 17 source and bundled notice files,
  notice index, app Help disclosure and no-VLC/FFmpeg gate pass. Owner/legal
  license approval, binary-size approval, App Store dependency-risk approval,
  current-device AV1 proof and final release-ready intent remain open.
- Complete the App Store release-quality closeout. The local text packet at
  `ios/Reports/ValidationEvidence/app_store_text_submission_packet_651.json`
  passes copy limits but stays fail-closed for account entry until both device
  screenshot families and the live URLs pass.
  - Publish
    `ios/Reports/ValidationEvidence/taption_help_support_page_candidate_661.html`
    (the current candidate: no-VLC/FFmpeg wording, current codec and
    audio-processing notices) to the marketing/support destination. The live
    page audited in
    `ios/Reports/ValidationEvidence/app_store_url_render_proof_651.json` still
    exposes removed SwiftVLC/libVLC copy and omits the current notices.
  - Publish
    `ios/Reports/ValidationEvidence/privacy_page_replacement_candidate_661.md`
    over the public privacy page's free-version, Remove Ads and Google Ads
    wording, resolve its `[OWNER CONFIRM]` fields (effective date, legal
    entity), then rerun the rendered URL audit.
  - Capture six clean current-build screenshots from the representative subtitle
    project for both iPad and iPhone under
    `ios/Reports/AppStoreScreenshots/app_store_submission_<version>/{ipad,iphone}`
    (no screenshot family exists on disk yet). Verify the accepted top-tier
    dimensions, no alpha channel, device layout, readable captions,
    synchronized video/timeline/subtitle state and absence of debug, touch or
    unintended warning overlays.
  - Rerun the submission packet with `--require-ready`, then verify in App Store
    Connect that the saved screenshots, review notes, paid-upfront price, no
    first-release IAP and Data Not Collected answers match the packet.

## P2 — retained feature work

- Re-evaluate rescued features against current `main` one feature at a time;
  never merge stale branches wholesale. Archive tags (`archive/*`) preserve
  the Batch Studio engine+panel and the TTS engine files.
- 2026-07-30 audit against main. **Remaining gap** — lasso: the N-range
  selection engine exists, but `beginLassoSelectionFromSpecialButton` only
  seeds an anchor/neighbor pair and the button is not in
  `SpecialButtonCatalog.defaultPlacements`. **Absent** — Batch Studio, TTS,
  `.taptionproj` package (native projects are `<name>.fcpxml` plus a
  `<name>.assets/` sidecar today) + iCloud project sync, Chatterbox.
- Suggested order when P2 opens: lasso completion → Batch Studio →
  `.taptionproj` → iCloud sync → TTS → Chatterbox.

### Chatterbox user-voice TTS in the Voice menu

- Base the spike on Resemble AI's official
  `resemble-ai/chatterbox` repository, pin the audited upstream commit and
  retain its MIT notice. Preserve the model's PerTh watermark in every
  generated artifact.
- Treat "voice learning" as explicit local voice-profile enrollment from a
  consented reference recording. Upstream Chatterbox performs zero-shot voice
  cloning from reference audio; do not present this as device-side model
  training unless a separate fine-tuning implementation is approved.
- Add `My Voice` to the existing Voice menu with record/import, quality check,
  preview, rename, re-record and irreversible delete actions. Store reference
  audio and derived conditioning data locally by default, never upload without
  a separate explicit consent step, and expose provenance/watermark disclosure.
- Introduce a `VoiceSynthesisEngine` boundary instead of coupling UI to
  PyTorch. First gate an iOS-native Core ML/Metal port: Chatterbox-Nano
  (110M, English) is the constrained-device candidate; Multilingual V3
  (500M, Korean and other supported languages) requires separate memory,
  thermal, model-download and latency acceptance. The upstream Python/PyTorch
  package is reference code and must not be embedded as an unsupported iOS
  runtime.
- Generate the selected subtitle or Script-mode range asynchronously, support
  cancel/retry, and install successful PCM/audio output as the existing
  `VoiceScriptRecordingArtifact` so current per-segment export and mixdown
  remain the single audio-document path. Generation must not alter subtitle
  frame timing, text, selection or timeline synchronization.
- Ship no model route until focused tests prove availability/fallback,
  consent/deletion, deterministic artifact ownership, project reopen and
  export. Physical iPad+iPhone gates must report first/warm generation latency,
  real-time factor, peak RSS, thermal state, output duration, interruption
  recovery, offline behavior and audible owner-approved voice similarity.

## Acceptance rules

- Current code and current-session evidence outrank historical documents.
- Build/install/readback does not prove user-visible behavior.
- Simulator proof does not replace required physical touch proof.
- Every changed physical-device install follows `VERSIONING.md`.
- Completed items are removed from this file.
