# ACTION_ITEMS.md

Only unfinished work belongs here. Keep implementation history, completed
proof and logs in Git or `ios/Reports/`.

## P0 — editor correctness and responsiveness

### Project open, media restore and playback

- Open the owner's retained long-video test project quickly and restore its
  source media without leaving a blank player.
- Playback must render video and advance the exact project frame continuously
  while the complete playhead remains fixed at the horizontal center.
- Persist waveform peaks inside the project and restore them without a full
  source rescan.
- Persist subtitle-frame and clip-frame sidecars, load them into in-memory
  indexes at project open, and write only changed ranges on save.
- Benchmark cold/warm project open on the same physical-iPad project and log
  stage durations and invocation counts.

### Single-track NLE clip editing

- Support cut creation, movement, deletion and leading/trailing trim.
- Selecting a clip exposes trim arrows. Moving an arrow changes that clip edge
  and the subtitle touching the edge as one undoable operation.
- Unrelated subtitle ID/text/frame checksums must remain unchanged.
- Save, exit and reopen must preserve semantic clip ranges, subtitle timing and
  the cut-boundary delete control.
- A cut or trim must reuse existing waveform/VAD data and avoid rebuilding the
  whole timeline or composition per gesture update.
- Current synthetic connected-iPad trim proof is retained in `ios/Reports`;
  direct owner-finger shorten/extend proof remains open.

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
- Before waveform loading completes, ruler ticks, empty waveform grid, clip
  blocks, subtitle blocks and playhead must already use the same frame-to-X
  transform.
- Remove or replace legacy code, tests and benchmarks that require the visible
  playhead X to follow the finger; those expectations are superseded by the
  absolute fixed-center contract.
- Optimize viewport work with retained in-memory subtitle/clip indexes and a
  current viewport plus one-screen look-ahead/look-behind window.

### Large-project benchmark

- Use the exact long-video project from the latest owner device log as the
  repeatable fixture; do not substitute short synthetic media.
- Measure project open, pan, zoom, playback, cut and trim on the same source and
  exact source revision.
- Generate captions for the initially caption-free benchmark media, save them
  into the project and retain a large-caption variant for later A/B runs.
- Prioritize responsiveness over low memory/CPU usage, while retaining OS
  pressure and integrity safeguards.

### Project menu and interchange

- `Export Project`: export the current Taption project.
- `Import Project`: open Files and import a supported Taption, Final Cut Pro or
  LumaFusion project through an explicit compatibility route.
- `Open Project`: open an existing local Taption project.
- Unsupported or ambiguous project formats must fail with a clear message and
  must not partially mutate the current project.

### Speaker recognition

- Add license-compatible speaker diarization to `영상 분석`.
- Review the existing AISS implementation as behavior reference without
  copying incompatible code or models.
- Produce speaker-attributed, two-line subtitle presentation while preserving
  canonical subtitle timing and editable text.
- Record model/source license, device resource policy and focused quality
  fixtures before release.

## P1 — release gates

### Physical interaction

- Verify clip shorten/extend, cut deletion after reopen, global-canvas
  pan/pinch, playback and subtitle synchronization with current-session
  connected-iPad evidence.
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
- Measure rather than infer improvements: p50/p95/max, invocation count, CPU,
  RSS and visible behavior must be correlated to one run.
- Do not accept a faster path that freezes playhead/video or delays clip edits.

### Compatibility and release

- Validate Taption project, FCPXML/FCP bundle and LumaFusion interchange using
  real exported fixtures.
- Close permissive open-source license notices for codecs, Whisper/VAD and
  diarization resources.
- Complete iPad+iPhone release-quality checks, privacy/support URLs, screenshots
  and paid-upfront App Store metadata.

## P2 — retained feature work

- Re-evaluate rescued feature branches against current `main` one feature at a
  time; never merge stale branches wholesale.
- Candidate areas: Batch Studio, diarization, TTS, speech tools, lasso,
  translation, search/chapter/style presets and project synchronization.
- Each adopted feature must be reimplemented against current owners, focused
  tests and current-device behavior before its rescue branch can be deleted.

## Acceptance rules

- Current code and current-session evidence outrank historical documents.
- Build/install/readback does not prove user-visible behavior.
- Simulator proof does not replace required physical touch proof.
- Every changed physical-device install follows `VERSIONING.md`.
- Completed items are removed from this file.
