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
- The drag path is device-confirmed: build 661 showed all four retained lanes
  on one frame, and 665 closed the transport/open-restore case that had left
  the lanes up to a second behind the video. What no automated run can supply
  is physical touch — every lane in the harness is model-route equivalent, so
  direct owner touch at all zoom levels, in normal, software-keyboard and
  external-keyboard edit modes, remains the acceptance gate.
- On build 645, visually confirm that an active subtitle-editor row remains on
  one exact vertical center through drag and final retained-surface handoff,
  while its timeline segment presents exactly one top-aligned text surface
  with the software keyboard visible.
- Treat that full-surface live synchronization as the prerequisite for every
  240 Hz benchmark. Never trade it away to meet a frame budget.
- Before waveform loading completes, ruler ticks, empty waveform grid, clip
  blocks, subtitle blocks and playhead must already use the same frame-to-X
  transform.

### Large-project benchmark

- Use the exact long-video project from the latest owner device log as the
  repeatable fixture; do not substitute short synthetic media.
- Re-run main-menu `I` timing alignment on build 652 with the same representative
  project. The build 651 physical log fired all 23 measured actions before
  touch-up and passed the 4.167 ms work budget 23/23 times. Its publish, history,
  did-set and splice maxima were respectively 0.723, 0.142, 0.286 and 0.253 ms,
  with `timeline_splice_installed=true` 23/23. Build 652 must preserve those
  timings while direct screen evidence confirms exact one/two-row timing changes
  and synchronized visible surfaces in the same run.
- Preserve the bounded four-viewport retained ruler, waveform, clip-border and
  subtitle surfaces now on `main`. Any follow-up optimization must keep clip
  borders, subtitle text, selection highlights and fixed-center movement
  visible during every drag and playback frame.
- Release-frame decoder settle stays over the separate `100 ms` gate and is
  still measured apart from the synchronous commit, which lands immediately.
  Never hide decoder time inside the retained-timeline result or delay visible
  release-frame synchronization until decode completes.
- The 665/666 pair narrowed this to one branch rather than a magnitude. The
  terminal route decides everything: `reused_completed_seek` completes in
  `3.4 ms` with the main actor untouched, while `awaited_active_seek` takes
  `168 ms` and holds the main actor for `165 ms`. Exactly one lane per run
  falls into the slow branch. The open question is what makes
  `terminalScrubCanReuseCompletedSeek` refuse — narrowing that condition, if it
  can be shown safe against stale frames, is worth two orders of magnitude.
- Do not read the priming flag as the primer firing. The sweep is
  constant-velocity so `priming_issued` is legitimately zero; what the flag
  changed between those two runs was which terminal route was taken. Keep the
  flag fixed across cycles, or run both arms in one cycle — 665 and 666 differed
  in it by accident and that alone confounded the comparison.
- Recheck the 0% lane. Both build 634 environment-free runs kept synchronous
  input p95 at `0.35 ms`, but each observed one `14.41–14.47 ms` presentation
  interval. The repeated 50% and 100% lanes stayed within one 120 Hz display
  interval with no drops.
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

### Build 653 measured follow-up

- The 653 gaps are closed on device: the 490-node
  `subtitle_segment_vector_geometry` projection passed the `4.167 ms` budget on
  build 662 after the per-node write reduction, and the `5292.835 ms` 0%
  release wait decomposed into a 7.4 ms decoder settle plus a main-actor
  delivery gap (metric split landed in 660). What remains is the *new-issue*
  terminal decode cost itself, `209-242 ms` against the separate `100 ms`
  gate on 662 — a release-seek priming path is in progress behind
  `AISS_RELEASE_SEEK_PRIMING`.
- Keep waveform work unchanged unless a distinguishing measurement contradicts
  the current result: its build 653 Metal encode-submit maximum was
  `0.1525 ms` in the representative-project session.
- The three-way question about the playing clock is answered. On 665 and 666
  the playback record reads 207 live ticks against 205 and 207 applied
  transforms with zero settle transforms, so the clock reaches the surface on
  its own and SwiftUI settle work is not what moves it. `content_translation`
  is acknowledged; the CALayer acknowledgement is reported as *not
  instrumented* rather than false, which is the honest state and no longer
  reads as a failure.
- What remains on that gate is one term. Build 666 recorded a single reverse
  transform, attributed to the zoom-geometry write reaching playback and
  narrowed away in the next build; the device has not yet confirmed the
  narrowing. Require `retained_subtitle_transform_reverse_count = 0` with the
  tick and transform counts still matching.
- The five original XCUITest precondition repairs landed (660/661) and the
  suite executes 9/9. Two narrower preconditions remain, and one blocker now
  sits above both.
- The trim/retime stale resident-page question has its instrument: a
  debug-only probe reports the resident page's identity and build offset, the
  live offset, the accessibility frame and the implied drift from a single
  read, and its tests reproduce the reported `-5481.5` exactly from a page
  5,499 pt ahead of live. The hypothesis is still unconfirmed — the device has
  to read the verdict.
- The keyboard lanes were blocked by the promoted scrub surface swallowing
  accessibility, hidden in 663; a physical re-run decides.
- **Above both: physical XCUITest cannot start.** Builds 664, 665 and 666 each
  timed out enabling automation mode at 60.13 seconds — one hardcoded timeout
  expiring cleanly, three times, with a fresh runner process each time. The
  same iPad on the same OS build established automation mode in under half a
  second earlier that day and ran for up to thirty-eight minutes, and DDI,
  pairing and versions all check out. Note that `host-automation-mode.log`
  describes the Mac, not the iPad — `automationmodetool` is a macOS binary, and
  reading it as device state once sent this to the wrong owner.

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
  clips, linked media and first/middle/last text and timing; local production
  writer/importer proof is in
  `ios/Reports/NLECompatibilityFocused_01.06.19_651_20260728.xcresult`.
- Export a Taption project and FCPXML/FCP bundle from build 651, then reopen the
  Taption project and open the Final Cut outputs in Final Cut Pro. Verify media
  relink, single-track clip order/in-out points and first/middle/last editable
  caption text/timing. Do not claim external-app compatibility from local
  schema tests alone.
- Review and approve the build 651 codec/Whisper/VAD notice packet at
  `ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json`.
  The pinned source/framework hashes, all 17 source and bundled notice files,
  notice index, app Help disclosure and no-VLC/FFmpeg gate pass. Owner/legal
  license approval, binary-size approval, App Store dependency-risk approval,
  current-device AV1 proof and final release-ready intent remain open.
- Complete the build 651 App Store release-quality closeout. The local text
  packet at
  `ios/Reports/ValidationEvidence/app_store_text_submission_packet_651.json`
  passes copy limits but stays fail-closed for account entry until both device
  screenshot families and the live URLs pass.
  - Publish
    `ios/Reports/ValidationEvidence/taption_help_support_page_candidate_651.html`
    to the marketing/support destination. The current rendered proof at
    `ios/Reports/ValidationEvidence/app_store_url_render_proof_651.json` still
    exposes removed SwiftVLC/libVLC copy and omits current iPhone, codec and
    audio-processing notices.
  - Replace the public privacy page's free-version, Remove Ads and Google Ads
    wording with the paid-upfront, no-IAP, no-ad and Data Not Collected contract,
    then rerun the rendered URL audit.
  - Capture six clean build 651 screenshots from the representative subtitle
    project for both iPad and iPhone under
    `ios/Reports/AppStoreScreenshots/app_store_submission_v01.06.19/{ipad,iphone}`.
    Verify the accepted top-tier dimensions, no alpha channel, device layout,
    readable captions, synchronized video/timeline/subtitle state and absence
    of debug, touch or unintended warning overlays.
  - Rerun the submission packet with `--require-ready`, then verify in App Store
    Connect that the saved screenshots, review notes, paid-upfront price, no
    first-release IAP and Data Not Collected answers match the packet.

## P2 — retained feature work

- Re-evaluate rescued features against current `main` one feature at a time;
  never merge stale branches wholesale. Archive tags (`archive/*`) preserve
  the Batch Studio engine+panel and the TTS engine files.
- 2026-07-29 audit against main: **already complete on main** — diarization
  (first-party engine, settings toggles, speaker lane/avatars, learning,
  tests), voice tools (per-segment recording, export, mixdown), subtitle
  search, style presets. **Complete but gated** — translation: engine,
  bilingual track, export wiring and tests all live behind
  `SubtitleLearningFeature.isEnabled = false` (owner-directed release
  state; re-enabling is an owner decision, and its test pins the flag off).
  **Small gaps** — chapters (export done, no navigation list), lasso
  (N-range selection engine exists; the special button only seeds a pair
  and is not on the default rail). **Absent** — Batch Studio, TTS,
  `.taptionproj` package + iCloud project sync, Chatterbox.
- Suggested order when P2 opens: translation re-enable (owner call) →
  chapter list → lasso completion → diarization polish (3-speaker cap) →
  Batch Studio → `.taptionproj` → iCloud sync → TTS → Chatterbox.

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
