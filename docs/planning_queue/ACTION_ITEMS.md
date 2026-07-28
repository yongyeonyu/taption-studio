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
- Build 634 physical UIKit touch logs disproved the automated model-route
  result: changed targets `48100` and `48213` left the retained lanes at
  frame `48097` until release. Build 637 is installed on the connected iPad
  with ordinary physical pan routed through the live CALayer path and
  per-input retained-frame diagnostics. The remaining acceptance gate is
  direct owner touch at all zoom levels and in normal, software-keyboard and
  external-keyboard edit modes; automated paired captures remain model-route
  equivalent, not physical touch injection.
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
- Re-run main-menu `I` timing alignment on build 651 with the same representative
  project. Build 647 fired all 19 measured actions before touch-up, but passed
  the 4.167 ms work budget 0/19 times; lookup averaged 0.256 ms and model commit
  averaged 7.373 ms. Require the new publish/splice/history timing fields, exact
  one/two-row timing changes and synchronized visible surfaces in the same run.
- Preserve the bounded four-viewport retained ruler, waveform, clip-border and
  subtitle surfaces now on `main`. Any follow-up optimization must keep clip
  borders, subtitle text, selection highlights and fixed-center movement
  visible during every drag and playback frame.
- Reduce and remeasure release-frame decoder settle separately from the
  synchronous exact timeline/model commit. Two environment-free build 634
  runs kept the 100% release request at `3.77–4.01 ms` and committed the exact
  frame immediately, but a newly issued AVPlayer terminal decode completed at
  `226.31–228.49 ms`, over the separate `100 ms` gate. Do not hide decoder
  time inside the retained-timeline result or delay visible release-frame
  synchronization until decode completion.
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

### Physical interaction

- Verify clip shorten/extend, cut deletion after reopen, global-canvas
  pan/pinch, playback and subtitle synchronization with current-session
  connected-iPad evidence.
- On build 645, repeat two-finger zoom while paused and while
  playing across ruler, waveform, clip, subtitle and global-canvas start
  surfaces. Require `timeline_pinch_gpu_transform_budget` status `pass`, zero
  over-4.166ms callbacks, equal retained-surface frames/scales, live mini-map
  viewport motion and no trailing/ghost clip cut-delete `×`. A release-only
  update or playback pause is a functional failure regardless of timing.
- On build 645, confirm the first leading and final trailing clip-trim arrows
  are fully visible and accept direct touch across the supported zoom range.
- On build 645, confirm repeated short drags that remain inside one subtitle
  keep the selected subtitle-editor row at one exact vertical center before,
  during and after every retained-surface handoff.
- On build 645, confirm subtitle- and clip-boundary destination previews remain
  visible and frame-synchronized on every trim input, with one model/undo/save
  commit only when the gesture ends.
- Verify actual video pixels in the preview on the connected iPad. App-internal
  `drawHierarchy` screenshots omit `AVPlayerLayer` content and cannot establish
  either success or failure. Build 626 system-compositor UI capture attempts
  failed before app launch while enabling automation mode, so visible preview
  output remains unproved.
- On the retained `How-to-Filter...` project, verify fixed-center playhead
  geometry and synchronized content movement at every zoom step in normal,
  software-keyboard and real external-keyboard edit modes. Repeat layout and
  interaction correctness on iPhone; do not infer it from the shared build.
- Verify software and hardware keyboard editing behavior on iPad and iPhone.
- Verify long analysis through Home/lock and report OS expiration separately
  from app correctness.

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

- Validate Taption project, FCPXML/FCP bundle and LumaFusion interchange using
  real exported fixtures.
- Approve the bundled permissive notice set for codecs, Whisper/VAD and the
  first-party diarization disclosure in release evidence.
- Complete iPad+iPhone release-quality checks, privacy/support URLs, screenshots
  and paid-upfront App Store metadata.

## P2 — retained feature work

- Re-evaluate rescued feature branches against current `main` one feature at a
  time; never merge stale branches wholesale.
- Candidate areas: Batch Studio, diarization, TTS, speech tools, lasso,
  translation, search/chapter/style presets and project synchronization.
- Each adopted feature must be reimplemented against current owners, focused
  tests and current-device behavior before its rescue branch can be deleted.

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
