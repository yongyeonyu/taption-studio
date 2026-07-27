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
- Before waveform loading completes, ruler ticks, empty waveform grid, clip
  blocks, subtitle blocks and playhead must already use the same frame-to-X
  transform.
### Large-project benchmark

- Use the exact long-video project from the latest owner device log as the
  repeatable fixture; do not substitute short synthetic media.
- Preserve the bounded four-viewport retained ruler, waveform, clip-border and
  subtitle surfaces now on `main`. Any follow-up optimization must keep clip
  borders, subtitle text, selection highlights and fixed-center movement
  visible during every drag and playback frame.
- Close the remaining 0% overview first-seek presentation hitch on the physical
  `How-to-Filter...` fixture. Build 620 kept repeated 50% and 100% lanes at
  zero drops and at most 7.99 ms, but the 0% first exact preview seek consumed
  one 18.39 ms display interval and resolved 17.93 ms after input. That slow
  tick had no subtitle-boundary crossing or AVPlayer seek-completion callback;
  other lanes observed decoder completions without exceeding 7.99 ms. The 619
  scrub-queue QoS experiment was inconsistent and is reverted. Isolate the
  first overview AVPlayer seek's output/display transaction next without
  weakening exact per-frame preview or retained-timeline synchronization.
- Reduce and remeasure release-frame decoder settle separately from the
  synchronous exact timeline/model commit. The current 620 long-GOP result was
  roughly 196–209 ms across all five lanes against the 100 ms decoder-settle
  gate; do not hide it inside the retained-timeline result or delay visible
  release-frame synchronization until decode completion.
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

## Acceptance rules

- Current code and current-session evidence outrank historical documents.
- Build/install/readback does not prove user-visible behavior.
- Simulator proof does not replace required physical touch proof.
- Every changed physical-device install follows `VERSIONING.md`.
- Completed items are removed from this file.
