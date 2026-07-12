# ACTION_ITEMS.md

Taption의 남은 작업만 기록하는 live queue입니다. 완료 항목은 이 파일에
남기지 않습니다. 완료 증거는 release note, `docs/quality_validation/`,
`ios/Reports/`, Git 이력에서 확인합니다.

## Current truth

- canonical branch: `main`
- current source candidate: `01.01.65 (197)`
- latest device-validated candidate: `01.01.65 (197)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- iPad installed app: `01.01.65 (197)`
- next iPad app install: `01.01.66 (198)` 이상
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
- real saved-project browser row: XCUITest `1/1` PASS; prefetch load `14ms`,
  tap-to-shell `33ms`, first subtitle paint/media ready `39ms`, open complete
  `39ms`; row/open screenshots retained on `01.01.40 (172)`.
- clip-strip leading-trim edge auto-scroll: device policy/state/clock tests
  `50/50` PASS and on-device integration replay `1/1` PASS. The fixed-center
  driver consumed repeated edge ticks from frame `900 -> 1110`; ghost and
  model commit both applied `210` frames. Raw coordinate drag/hit proof and
  deterministic replay proof remain separate evidence surfaces.
- internal STT2 surface: connected-iPad UI `1/1` PASS with Small/Medium/Large
  model rows, model-file controls and `Use STT2`; internal-allow/public-reject
  device unit contracts `2/2` PASS. Public/default exposure remains fail-closed.
- export performance: current iPad subtitle-only VFR `1.789s`, duration delta
  `0.0007s`, cue error max `3.333ms`, `3597 -> 4` frames; burned export
  `24.118s`, duration delta `0.0007s`, full decode/visual/Photos PASS. Both
  outputs opened in QuickTime and loaded as playable AVFoundation assets.
- iPad launch performance: `XCTApplicationLaunchMetric` `1/1` PASS across five
  launches; mean `0.827s`, median `0.806s`, range `0.804–0.902s`. A regression
  threshold remains intentionally unset until repeated-candidate variance is
  known.
- 4K media peak memory: AV1 -> HEVC cold/warm peak RSS `507.0/509.3MB`, large
  HEVC cold/warm playback peak RSS `400.6/400.6MB`; 4K AV1 cancel peak
  `476.9MB` with temp files `0`. All AV1 thermal end states were nominal and
  the five-run fail-closed analyzer passed.
- real interaction metric: global-canvas scrub `XCTOSSignpostMetric` `1/1`
  PASS, five iterations; frame-rate mean `47.73fps`, hitch-ratio mean
  `6.80ms/s`, duration mean `2.208s`. App JSONL recorded six complete interval
  pairs including warm-up. Independent responsiveness test advanced six
  monotonic samples `64 -> 217`. No regression threshold is set from one
  candidate.
- first-preview decomposition: XCUITest pinch total `186.79ms`; pending to
  first move `28.13ms`, first move to mode lock `155.46ms`, mode lock to preview
  `0.29ms`, move-to-visual p95 `0.053ms`. Internal replay total `0.64ms` and is
  kept separate from physical input.
- two-finger decision trace: first decision pending at scale `0.376%`, distance
  delta `2.97pt`; distance/centroid/vertical guards passed and only the `2%`
  scale condition failed. Lock occurred at scale `2.045%` after 17 samples;
  current-session classification window `153.39ms`.
- pinch threshold counterfactual: on the current iPad XCUITest gesture, all
  non-scale pinch guards had passed when scale crossed `0.5/1.0/1.5/2.0%` at
  `8.29/50.01/150.17/158.55ms` after the first move. This is measurement only;
  production remains at `2.0%` on build 190.
- production pinch threshold optimization on `01.01.59 (191)`: scale threshold
  `2.0% -> 0.5%`, with distance and dominance guards unchanged. Connected-iPad
  policy tests `52/52`, pinch XCUITest `1/1`, and slice replay `1/1` passed.
  First preview improved `186.23ms -> 40.55ms`; first move to mode lock improved
  `158.78ms -> 10.45ms`. Manual same-direction slice remains a separate gate.
- subtitle editor `List` reuse experiment on iPad build 192: a real 104-row SRT
  scrolled from the first rows to row 89, but selection/edit-focus parity could
  not be proven because iPad XCUITest exposed nested row text/buttons as
  non-hittable in both prototype and baseline containers. Adoption was rejected
  before performance comparison; production remains on the custom `LazyVStack`.
- iPhone 14 Pro build 193 proof: File menu, portrait cursor-left/keyboard row
  navigation, and landscape Settings/Subtitle Style popup budgets each passed
  `1/1` on the connected device. Phone popup/layout/keyboard policy suites passed
  `3/3`, `40/40`, and `52/52`. Visual captures show no viewport clipping.
- real Photos-backed project-browser reopen on iPad build 195: one current
  PhotoKit asset was resolved from stored edit sidecars, saved as a production
  `.aissproj`, and opened by tapping its real project row. Policy `4/4` and UI
  `1/1` passed; log analyzer status `passed`, failures 0, missing steps 0.
  Row touch to shell/first paint/open complete/player ready measured
  `28/35/278/441ms`, and screenshots show the row and playable video.
- current public-iPad screenshot capture on build 197: selected physical-device
  XCUITest `1/1` PASS; editor, project browser, two subtitle-style tabs,
  settings and Help exported as six `2732x2048` PNGs and visually inspected.
  This is local visual evidence, not App Store Connect approval.
- KPD automation appendices `a1698a497`/`af682e397` are fully audited. The
  simulator XCUITest runner now resolves the exact simulator, builds once,
  installs before granting named `photos`/`microphone` services, and executes
  with `test-without-building`; no `grant all` or app-injected private touch is
  used. Completed/rejected proposals are recorded in
  `docs/validation_evidence/kpd_optimize_appendix_audit_20260712.md`, not kept as
  live checkboxes.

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

## Priority 3 — external/legal/account gates

### iPhone public Release enablement

- Current iPhone 14 Pro functional proof is complete, but public v1 remains
  iPad-only.
- 2026-07-12 environment audit: the only connected phone is the already-proven
  iPhone 14 Pro. It does not satisfy the required low-end-device gate.
- Requires owner approval plus a connected low-end supported iPhone proof for
  memory, Recognition, playback, thermal behavior and touch targets.
- Only in that enablement batch add `CADisableMinimumFrameDurationOnPhone` and
  re-run the full phone device matrix; do not change the Release target earlier.

### Medium model artifact and lifecycle gate

- Owner/legal must select and accept a commercially usable Medium artifact and
  its exact license before runtime download can be enabled.
- Candidate provenance is pinned in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`:
  OpenAI's upstream Medium weights state MIT, but the exact 1,529,654,233-byte
  `argmaxinc/whisperkit-coreml` conversion at the pinned revision has no license
  field in its model card and no complete downloaded-bundle checksum. It remains
  blocked; upstream license alone is not acceptance of the converted artifact.
- Then pin the Taption manifest checksum and byte count, produce a
  manifest-accepted connected-iPad download, and prove Small/Medium/Large all
  survive relaunch without redownload.
- Current audits intentionally pass only in blocked mode: Medium runtime
  download is off and every regional STT2 slot remains fail-closed.

### FCPXML external compatibility

- Owner deferred this validation on 2026-07-12; do not resume until requested.
- Open a Taption export in real Final Cut Pro and LumaFusion.
- 2026-07-12 environment audit: Final Cut Pro 12.3 is installed on the Mac, but
  launch stops at the Creator Studio subscription screen before an editing
  library can open. No subscription or purchase was authorized. LumaFusion is
  not installed on the connected iPad. XML well-formedness alone must not close
  this external-app gate.
- Verify clip count, in/out, order, cuts, editable titles and round-trip loss.

### App Store closeout

- Owner/account work: paid pricing, metadata, privacy, screenshots, review
  notes, support URL and future-version validation.
- Local App Store Text for `01.01.65 (197)` is generated as
  `docs/validation_evidence/app_store_text_submission_packet_20260712.json` and
  passes local text field/copy/screenshot-presence and `2732x2048` landscape
  dimension gates with six current iPad captures. The last read-only account
  probe is historical `01.00.64 (121)`
  evidence and must not be reused as current delivery/account proof; the current
  packet intentionally has no delivery UUID or verified account-side fields.

### RNNoise provenance

- Record official artifact license/provenance/checksum before integrating a
  hidden reviewed runtime path. Then require low-end CPU, memory, thermal,
  battery and Recognition-latency proof.

### TransNetV2 legal gate

- Complete training-dataset/weights commercial-use diligence before any
  CoreML conversion spike. The code license alone is insufficient.
- The pinned repository revision, MIT source archive, three LFS weight hashes,
  and the paper's reported IACC.3/ClipShots training sources are recorded in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`.
  The automated provenance gate requires this candidate to stay blocked and
  absent from the app target until owner/legal acceptance is recorded.

## Release rules

- Each newly installed Taption app increments patch by `00.00.01` and build by
  one. Never reinstall the same app version/build as a new release.
- Tests/build/install/runtime/visual proof are different evidence stages.
- Do not close owner-touch, external-keyboard, Photos/account, legal or App
  Store gates with simulator or synthetic evidence.
- Merge and push only validated changes; keep unrelated dirty files and
  `아이패드 로그/` out of commits.
