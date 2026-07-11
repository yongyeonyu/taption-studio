# ACTION_ITEMS.md

Taption의 남은 작업만 기록하는 live queue입니다. 완료 항목은 이 파일에
남기지 않습니다. 완료 증거는 release note, `docs/quality_validation/`,
`ios/Reports/`, Git 이력에서 확인합니다.

## Current truth

- canonical branch: `main`
- current validated candidate: `01.01.26 (158)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- iPad installed app: `01.01.26 (158)`
- next iPad app install: `01.01.27 (159)` 이상
- paid-upfront public release, no ads
- public v1 device scope: iPad landscape + portrait
- current executor/final integrator: Dex. KPD heartbeat/delegation is stopped.

## Proof already established for the current candidate

이 절은 작업 항목이 아니라, 중복 실행을 막기 위한 최신 기준선입니다.

- generic Taption build PASS; generic `Taption Tests` build-for-testing PASS.
- real-device full validation: assertions 25/25, failures 0, screenshots 7,
  duplicate evidence 0, paired SRT loaded.
- real-device multiclip validation: clip `<<`/`>>` navigation PASS with visual
  snapshot; workflow failures 0.
- selected real-touch XCUITest: cut-boundary drag/add + project video
  load/playhead 2/2 PASS.
- multitouch pinch: XCUITest PASS, two-or-more-touch rows 5, keyboard hide 0;
  first pinch preview p95 185.46ms, move-to-visual p95 0.38ms.
- two-finger slice replay: XCUITest PASS; request/mode/visual/model-commit all
  present, keyboard hide 0. This is deterministic replay proof, not a manual
  same-direction physical finger gesture.
- dense 320-subtitle retained/render-spine paired proof: assertion failures 0,
  frame drops 0/0, display 120Hz, seven cache ratios non-regressing, main-hop
  allocation/tick 0, CPU p95 100.1% -> 98.9%.
- Auto Caption preparation progress: visible 22% -> 24% -> 28%, monotonic,
  physical XCUITest PASS.
- managed storage reclaim: approximately 18.1GiB -> 0.58GiB measured; E5RT,
  beta-device artifacts, stale test artifacts and unused Whisper models covered.

## Priority 1 — current-session device inputs

### Project-browser open timing

- Need one real saved large-subtitle project and one Photos-backed project.
- Open each by tapping its project-browser row, not by launch fixture.
- Required chain: `project_row_touch_down` through one `project_open_trace_id`
  to shell, first paint, media ready, waveform ready and open complete.
- Capture pressed-row feedback and timing thresholds separately.
- Current fixture launch proves video load/playhead usability only; it does not
  close browser-row latency or Photos security-scope behavior.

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

## Priority 2 — implementable engineering work

### Project-browser deterministic automation seam

- Add an internal fixture that seeds a saved project and recent-project row,
  then taps the real browser row in XCUITest.
- Preserve the same production reader/store/security-scope route and emit a
  terminal lifecycle attachment even if the runner exits.
- Add a separate Photos-backed lane only when a real asset identifier can be
  supplied without fabricating account state.

### Clip-strip edge auto-scroll

- Wire the landed edge auto-scroll policy to clip-strip trim gestures.
- Preserve subtitle-track behavior and frame-exact trim/undo contracts.
- Validate focused policy tests, generic build and connected-iPad edge drag.

### Video-analysis ground-truth gate

- Hand-annotate real cut frames for a fixed fixture. Do not use the synthetic
  forced midpoint as truth.
- Run +10 detection with missing-cut count 0 and boundary error <= max(40ms,
  one source frame), including fast cuts and a dissolve.
- Run the explicit VAD menu lane: media open must not auto-run VAD; Apply must
  not start; Start must; VAD-only must not split clips; auto-cut must.

### Recognition lifecycle and quality

- Select a commercially acceptable Medium model route with exact license,
  checksum, byte size and device-resource fit.
- Prove Small/Medium/Large manifest acceptance and post-relaunch no-redownload.
- Benchmark progressive publishing and VAD-assisted accuracy before release
  enablement.

### Internal STT2 surface

- Build the approved internal-only model list/download surface.
- Keep every model fail-closed until license, checksum, size, runtime,
  privacy, quality and connected-device performance pass.

### iPhone lanes

- Fix phone editor File button, cursor-left keyboard behavior and landscape
  layout/popup budgets.
- Keep the Release target iPad-only until owner approval and a connected
  low-end iPhone proof cover memory, Recognition, playback and touch targets.

### Export performance proof

- Re-measure subtitle-only VFR sparse append and burned-subtitle export on the
  current implementation.
- Require duration within one source frame, exact cue timing, normal playback
  and external-app open, plus elapsed-time improvement.
- AVAssetExportSession-owned burned export does not need a hand-written
  audio/video queue split. Only parallelize a manual reader/writer path after
  profiling proves it is serial-bound.

### Performance measurement gaps

- Add a real interaction-level `XCTOSSignpostMetric` gate only after the
  current `PerfSignpost` vocabulary is wrapped around measurable intervals;
  a synthetic signpost test alone is not acceptance.
- Measure first-frame launch time and large AV1/HEVC peak memory on device.
- Keep `SubtitleEditorPanelView` on its custom `LazyVStack` until a `List`
  prototype proves scroll-position/edit-focus parity; do not switch from a
  generic benchmark alone.

## Priority 3 — external/legal/account gates

### FCPXML external compatibility

- Open a Taption export in real Final Cut Pro and LumaFusion.
- Verify clip count, in/out, order, cuts, editable titles and round-trip loss.

### App Store closeout

- Owner/account work: paid pricing, metadata, privacy, screenshots, review
  notes, support URL and future-version validation.

### RNNoise provenance

- Record official artifact license/provenance/checksum before integrating a
  hidden reviewed runtime path. Then require low-end CPU, memory, thermal,
  battery and Recognition-latency proof.

### TransNetV2 legal gate

- Complete training-dataset/weights commercial-use diligence before any
  CoreML conversion spike. The code license alone is insufficient.

## Release rules

- Each newly installed Taption app increments patch by `00.00.01` and build by
  one. Never reinstall the same app version/build as a new release.
- Tests/build/install/runtime/visual proof are different evidence stages.
- Do not close owner-touch, external-keyboard, Photos/account, legal or App
  Store gates with simulator or synthetic evidence.
- Merge and push only validated changes; keep unrelated dirty files and
  `아이패드 로그/` out of commits.
