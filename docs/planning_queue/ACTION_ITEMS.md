# ACTION_ITEMS.md

Taption의 남은 작업만 기록하는 live queue입니다. 완료 항목은 이 파일에
남기지 않습니다. 완료 증거는 `docs/validation_evidence/`, release note,
`docs/quality_validation/`, `ios/Reports/`, Git 이력에서 확인합니다.

## Current truth

- canonical branch: `main`
- current source candidate: `01.01.87 (219)`
- latest device-validated candidate: `01.01.86 (218)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- iPad installed app: `01.01.87 (219)`
- current candidate Auto Caption proof: focused connected-iPad tests `29/29`
  PASS; runtime automation `11/11` assertions, recognition progress visible at
  `0.12` and advanced to `0.28`, workflow failures `0`.
- current candidate basic-feature proof: `23/23` assertions, four visual
  snapshots and workflow failures `0`; this does not replace the full
  `01.01.65 (197)` behavior baseline.
- current candidate WebRTC APM proof: focused physical tests `3/3 PASS`; real 180.05-second media processed in `1,804 ms` with `177` speech ranges and APM detector provenance. Visual/runtime evidence is in `docs/validation_evidence/webrtc_apm_vad_noise_suppression_20260712.md`.
- next iPad app install: `01.01.88 (220)` 이상
- paid-upfront public release, no ads
- public v1 device scope: iPad landscape + portrait
- current executor/final integrator: Dex. KPD heartbeat/delegation is stopped.
- current completed-proof baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`

## Priority 1 — current-session device inputs

### Manual same-direction two-finger touch latency

- Need one owner/manual same-direction two-finger slice on the installed build.
- Required fields: `touch_event_source=ui_touch`, physical slice mode, visual,
  request, drag summary, model commit and touch-to-photon p95.
- XCUITest pinch and deterministic slice replay remain useful but are not a
  substitute for this physical gesture.

### Keyboard owner repro

- Reproduce the reported unwanted/stuck software keyboard workflow once on the
  current build and retain the current-session log.
- Classify focus owner, retention state, pending hide, keyboard height and
  `text_focus` phases before changing source.

### Real external keyboard matrix

- Requires an actual connected hardware keyboard.
- 2026-07-12 `01.01.77 (209)` focused device gate: source/orientation policy
  tests `14/14` PASS, but the app reported `hardwareKeyboard 0`; the physical
  external-keyboard UI assertion correctly failed.
- 2026-07-12 `01.01.79 (211)` connected-keyboard proof closes the UI-layout
  contract: `hardwareKeyboard 1`, effective layout height `0`,
  `landscape_normal`, inline editing active, no software-keyboard landscape
  frame; focused result `15/15` PASS. Screenshot:
  `ios/Reports/XCResult/external-keyboard-normal-ui-211-attachments/A91CF137-EF93-497C-A1E4-E41AF24D8BF8.png`.
- The broader key-command matrix below remains separate from this closed layout
  regression.
- 2026-07-12 environment audit: `AULA F108 5.0` is connected to the Mac, not
  the iPad. Do not count the Mac Bluetooth state as iPad hardware-keyboard
  proof; pair a keyboard to the iPad before running this matrix.
- Prove Space, F2, Ctrl+Delete, Tab, arrow repeat, modifier-arrow boundary edit,
  Up/Down, Escape, Enter/Shift+Enter and text cursor/transfer routes.
- Prove inline subtitle edit retains focus without software-keyboard layout
  lift; also run a no-hardware control.

### Owner visual feel batch

- Cut-arrow ghost drag destination and zero-delta no-commit.
- Playhead/green-bean 50% detent and push-past delete feel.
- Single yellow highlight during drag and immediate playback handoff.
- VAD red-overlay dimming and ruler triangle-pin handling.
- Automated source/model proofs exist, but these tactile/visual judgments stay
  open until observed on the current build.

## Priority 2 — external/legal/account gates

### iPhone public Release enablement

- Current iPhone 14 Pro functional proof is complete, but public v1 remains
  iPad-only.
- The only connected phone is the already-proven iPhone 14 Pro; it does not
  satisfy the required low-end-device gate.
- Requires owner approval plus a connected low-end supported iPhone proof for
  memory, Recognition, playback, thermal behavior and touch targets.
- Only in that enablement batch add `CADisableMinimumFrameDurationOnPhone` and
  re-run the full phone device matrix; do not change the Release target earlier.

### Medium model artifact and lifecycle gate — technical gate closed

- Runtime download is enabled for the pinned `openai_whisper-medium` artifact.
  The 20-file bundle is `1,529,654,233` bytes with `sha256-directory-v1`
  checksum `63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae`.
- Provenance is pinned in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`:
  OpenAI's upstream Medium weights state MIT; the exact converted-artifact model
  card still has no explicit license field, so public Release enablement remains
  a separate owner/legal gate.
- Connected iPad `01.01.74 (206)` proof:
  `ios/Reports/BetaDeviceTest/medium-lifecycle-206-fixture-20260712T080615Z/`
  passes download, checksum, Core ML prepare and real recognition with 2
  generated subtitles; `medium-lifecycle-relaunch-206-20260712T080955Z/`
  restores Small/Medium/Large with zero redownloads.

### FCPXML external compatibility

- Owner deferred this validation on 2026-07-12; do not resume until requested.
- Final Cut Pro 12.3 stops at the Creator Studio subscription screen before an
  editing library can open; LumaFusion is not installed on the connected iPad.
- When resumed, verify clip count, in/out, order, cuts, editable titles and
  round-trip loss in both real external apps. XML well-formedness is not enough.

### App Store closeout

- Owner/account work: paid pricing, metadata, privacy, screenshots, review
  notes, support URL and future-version validation.
- Local App Store Text for `01.01.65 (197)` is generated as
  `docs/validation_evidence/app_store_text_submission_packet_20260712.json` and
  passes local text/copy/screenshot presence and `2732x2048` dimension gates.
- The last account probe is historical `01.00.64 (121)` and must not be reused;
  the current packet intentionally has no delivery UUID or verified account
  fields.

### WebRTC APM embedded RNNoise low-end performance and recognition-quality gate

- WebRTC APM v2.1 source, commit, device/simulator archive checksums, WebRTC
  BSD/PATENTS, Abseil Apache-2.0 and embedded RNNoise BSD provenance are
  recorded in `ios/ThirdParty/WebRTCAPM/` and bundled notices.
- The default-OFF VAD path is implemented and proven on the connected iPad.
- `RNNoiseSharedCacheDriftPolicy` is test-only policy code, not an existing
  standalone RNNoise product pipeline. The shipped APM binary contains its own
  upstream RNNoise RNN-VAD symbols; do not describe that as a separately
  reusable Taption RNNoise filter.
- Current proof covers APM-filtered VAD-window derivation, not Whisper WER or
  APM-filtered recognition PCM. Before expanding the processing scope, require
  same-content OFF/ON transcription A/B on noisy and clean media with measured
  WER/no-harm, selected-window, latency and failure-rate evidence.
- Before changing the default to ON, require a low-end supported iPad CPU,
  memory, thermal, battery and Recognition-latency comparison.

### TransNetV2 legal gate

- Complete training-dataset/weights commercial-use diligence before any CoreML
  conversion spike; the code license alone is insufficient.
- The pinned revision, source archive, weight hashes and paper-reported training
  sources are recorded in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`.
- The provenance gate requires this candidate to remain blocked and absent from
  the app target until owner/legal acceptance is recorded.

## Priority 3 — Runtime optimization (owner discussion 2026-07-11)

Owner-requested consolidation of the rendering / media / oldest-device / core
scheduling discussion. Profiling-first — do not rewrite before measuring.
Already-executed perf work (dense reducer, per-segment observation, CADisplayLink
clock, static-canvas pruning, QoS, hitch gate) is recorded in `docs/optimize.md`
(body + Appendix A/B); the items below are the remaining open levers.

### Profile-first gate (oldest supported device)

- Goal: feel snappy on the oldest iOS-supported device in scope
  (`docs/project_reference/COMPATIBLE_DEVICES.md` is the source of truth). Other
  video apps feel instant; our baseline on a current iPad is scrub `47.73fps /
  6.80ms-s hitch / render-spine CPU p95 ~99%`, and will be worse on the oldest.
- Mandatory first step: profile scrub / open / playback on the actual oldest
  iPad with the Instruments SwiftUI instrument (Long View Body Updates) + Time
  Profiler. Classify the dominant cost: (a) SwiftUI per-segment view/layout,
  (b) text measurement, (c) AVFoundation decode/thumbnail (esp. AV1 software
  decode on chips without a hardware AV1 decoder), (d) memory pressure.
- Do not build a render engine before profiling confirms (a).

### Media path (likely oldest-device bottleneck)

- Proxy / low-resolution scrubbing media; full-resolution only for export.
- Move decode / thumbnail / waveform off the main thread.
- Avoid on-the-fly AV1→HEVC transcode on old devices (pre-transcode / cache).

### Device-tier adaptive quality

- Use existing `DeviceResourceManager` / `AdaptiveResourceGovernor` to lower
  preview resolution, cap refresh (e.g. 60Hz), and reduce overlay effects /
  waveform levels on old devices.

### Timeline render surface (only if profiling shows render-bound)

- Move segment VISUALS to one GPU/`Canvas` draw pass. ("Raw-level screen
  control" and "vectorize all segments" are two framings of this same axis; they
  fix rendering, not media decode.)
- Data model: segments in model space keyed by time/frame; fixed track height →
  a 1D frame interval `[startFrame,endFrame]` per segment (no 2-corner rect);
  a single viewport transform `(scrollOffset, zoomScale)` so scroll/zoom is O(1);
  cull to the visible frame range; guard float precision at high zoom (reuse the
  `frame_x` cache / boundary conventions). Reuse `TimelineRenderSurfaceOwner`
  seams — an extension, not a new engine.
- Hard rule: keep text editing native (`UITextView`/SwiftUI) for Korean IME,
  selection, VoiceOver, Dynamic Type, RTL. Hybrid: GPU-drawn track, native edit
  view only on the segment being edited.
- Do not: build a from-scratch 2D engine for editing; use `List` (already
  rejected, `7b3ad8314`); build before profiling.

### Concurrency / heterogeneous-core scheduling

- iOS exposes no manual core pinning. Express intent via GCD / Swift Concurrency
  QoS (`userInteractive` → performance cores, `utility`/`background` → efficiency
  cores); the OS places work. Use actors / `@MainActor` for isolation.
- Keep the main thread for touch input + UI + playhead only; offload decode /
  thumbnail / waveform / heavy compute to background queues; use
  `DispatchQueue.concurrentPerform` for data-parallel batches.
- Route work to specialized engines: Metal (GPU) for render, Core ML / Neural
  Engine for STT, VideoToolbox for decode/encode, Accelerate/vDSP for DSP.
- Export/transcode/STT QoS is already lowered (see `docs/optimize.md`); extend
  the same discipline to decode/thumbnail/waveform.

### Acceptance / gate

- Before/after A/B on the oldest device (and the retained scrub scenario): scrub
  fps up, hitch ms/s down, CPU p95 down, open/playback smooth. No regression to
  editor text-editing correctness or accessibility snapshots. Promote only on a
  measured improvement.

## Release rules

- Each newly installed Taption app increments patch by `00.00.01` and build by
  one. Never reinstall the same app version/build as a new release.
- Tests/build/install/runtime/visual proof are different evidence stages.
- Do not close owner-touch, external-keyboard, account, legal or App Store
  gates with simulator or synthetic evidence.
- Merge and push only validated changes; keep unrelated dirty files and
  `아이패드 로그/` out of commits.
