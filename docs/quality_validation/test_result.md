# test_result.md

## Current verification snapshot

- date: `2026-07-13`
- validated candidate: `01.02.17 (249)` for TestFlight distribution; source/simulator behavior is `01.02.16 (248)`, physical install remains `01.02.15 (247)`, and behavior baseline remains `01.02.14 (246)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- connected iPhone: `C44AF739-127D-572D-AD83-417C7E879045`
- installed apps: iPad and iPhone `01.02.15 (247)`
- release note: `docs/release_notes/RELEASE_v01.02.17.md`
- completed baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Current 01.02.17 TestFlight distribution

- version validation: `Version OK: 01.02.17`; target family `1,2`.
- Generic Release build PASS:
  `ios/Reports/Logs/testflight-generic-release-build-01.02.17-249.log`.
- archive/export PASS:
  `ios/Reports/Archives/Taption-01.02.17-249.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.17-249/Taption.ipa`.
- IPA metadata: `01.02.17 (249)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `49613550380ff668d0961554a0514f411c6a02fa8c8cd0e91e8f8a3763e77259`.
- upload PASS; delivery UUID `47843da0-8727-4c3a-9bb0-428b4bc1ed3f`;
  App Store Connect `VALID` / `INTERNAL_ONLY`, errors `0`.
- This is distribution proof only; physical install/launch and live behavior
  remain OPEN.

### Retained 01.02.16 source and simulator delta

- iPad+iPhone Release target, Phone overlay menu/X/three-row layout, canonical
  FCPXML plus sibling assets, actual confirmed-cut clip splitting and Release
  `.aissproj` removal are implemented.
- `git diff --check`: PASS; version validation: `Version OK: 01.02.16`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/phone-playback-global-canvas-no-overlap-release-build-248.log`.
- iPad Air 11-inch (M4) simulator focused project suites: `21 PASS`, `7 SKIP`,
  failures `0`; UI Canvas smoke `1/1 PASS`.
- iPhone 16 simulator Phone layout/policy plus overlay menu/Canvas/X/Exit,
  three-row editor and playback-widget global-canvas/toolbar no-overlap checks:
  `42/42 PASS`, plus final focused placement rerun `1/1 PASS`.
- Final LoRA source hash matches the AI Subtitle Studio source byte-for-byte;
  Python `6/6`, Swift Package `1/1`, and iPad simulator Swift parity/layout
  `45/45` PASS.
- Physical iPad/iPhone `01.02.16 (248)` install/launch/visual proof is OPEN;
  both devices are unavailable and the iPad is away. Installed physical
  checkpoint remains `01.02.15 (247)`.

### Retained 01.02.15 install delta

- `docs/optimize.md` completed entries removed after source/Git/evidence audit;
  remaining oldest-device, adaptive-quality, render-surface, media-scheduling
  and touch/Pencil gates stay open.
- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.15`.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-cleanup-generic-build-247.log`.
- connected iPad build/install/launch and installed metadata: `01.02.15 (247)`
  PASS.
- connected iPhone build/install/launch and installed metadata: `01.02.15 (247)`
  PASS. This internal development install does not approve public iPhone support.
- No new focused behavior test or visual proof is claimed for this docs-only
  product delta; `01.02.14 (246)` remains the behavior source below.

### Retained 01.02.14 behavior proof

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.14`.
- generic iOS build: PASS,
  `ios/Reports/Logs/cut-snap-popup-visible-edit-generic-build-246-final.log`.
- connected-iPad focused cut-snap, progressive batch, popup-state, packaging
  and phone-layout tests: `13/13 PASS` after one fixed-ID test correction.
- simulator-only host-source popup guard: `1/1 PASS`; cut-snap merge/edge-revert
  supplement: `2/2 PASS`.
- connected-iPad build/install/launch: PASS; installed metadata and runtime log
  both report `01.02.14 (246)`.
- visual real-drag popup and full large-project clip-analysis synchronization /
  performance proof remain OPEN and are not implied by the tests above.

### Retained earlier source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.04`.
- VP8/VP9 codec/console focused connected-iPad tests: `49/49 PASS`.
- VP8 and VP9 real-WebM inspection plans: `3/3 PASS` each, including Opus
  audio metadata.
- current Debug and Release generic iOS builds: PASS,
  `ios/Reports/Logs/codec-inspection-generic-debug-236.log` and
  `ios/Reports/Logs/codec-inspection-generic-release-236.log`.
- optimize automation/analyzer/runner/sharding tests: `19/19` PASS.
- focused policy and visual snapshot tests: `18/18` PASS.
- generic Taption build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- installed app metadata verified as `01.02.04 (236)`; final normal-app launch
  PASS.
- connected-iPad package resolve, build, one-time install and basic-feature
  execution: PASS.
- latest app-container event records `app_launched`, `version=01.01.71`,
  `build=203`; this is current runtime-entry evidence.
- final launch without test environment succeeded with PID `27539` and left
  Taption open on the connected iPad.

### Current public-iPad visual proof

- Editor, project browser, subtitle text/background style, Settings and Help
  were captured on the connected iPad.
- all six normalized PNGs are `2732x2048`; Help displays
  `Version v01.01.65`.
- evidence:
  `docs/handoff/screenshots/app_store_submission_v01.01.65/`.
- screenshot presence and local packet readiness do not prove App Store Connect
  entry, pricing, privacy, review-note or screenshot approval.

### Current automation/optimization proof

- VP8/VP9 WebM routes are implemented and connected-iPad verified for HEVC/AAC,
  duration/audio preservation, managed `_enc` reuse, playback and cancellation
  cleanup. Evidence:
  `docs/validation_evidence/optimize_webm_hevc_execution_20260713.md`.
- The oldest-device Instruments harness is implemented and current-device
  rehearsal is fail-closed: SwiftUI was dominant, but the candidate increased
  CPU/main-thread/SwiftUI-update counts and was not promoted. Evidence:
  `docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`.
- Existing AV1 software-codec release audit is PASS after archived C79/C80/C81/
  C85 evidence references were corrected; this does not approve VP8/VP9.

- Completed optimization body/appendix dispositions remain in Git history,
  release notes and retained `docs/validation_evidence/` artifacts; completed
  checklist text was removed from the active `docs/optimize.md` worklist.
- deterministic randomized public-XCUI smoke: seed `20260712`, `32/32` actions,
  three action kinds, failures `0`, foreground retained.
- parallel simulator proof: two independent classes on Clone 1/Clone 2,
  `2/2` PASS; build reuse and optional retained-duration sharding are covered.
- retained physical scrub artifact re-analysis: PASS at mean `>=45fps` and
  `<=10ms/s`, actual `47.732fps` and `6.797ms/s`.
- current iPad basic-feature proof: `23/23` assertions, waveform/VAD idle,
  four valid screenshots and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- current subtitle-only export proof: `task_priority=utility`, 360 frames,
  `2060.8ms`, `174.7fps`, render `ok` and memory start/end,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- burned export was blocked before task creation by the intentional
  `hidden_in_current_surface` gate. It is not counted as a product failure or a
  current behavior pass; its retained `24.118s` proof remains the behavior
  source while the new priority policy is covered by unit/generic build.
- AV1 QoS/parallel experiments on builds 199–201 failed device proof three
  times and were removed. Build 202 retains the previous AV1 implementation;
  failed runner output is not counted as product completion.
- the historical `01.02.04 (236)` codec-inspection proof does not replace the
  full `01.01.65 (197)` behavior baseline. After the current `01.02.15 (247)`
  physical installs, the next changed iPad/iPhone install is `01.02.17 (249)`.

### Proof boundaries still open

- manual same-direction two-finger `ui_touch` latency;
- current-session software-keyboard owner repro;
- real iPad-connected external-keyboard matrix;
- owner tactile/visual feel checks;
- real boundary-crossing overwrite popup and full large-project cut-analysis
  global-canvas/performance proof;
- oldest-supported-iPad Instruments A/B from `docs/optimize.md`;
- low-end iPhone plus public Release approval;
- model/license/account/legal gates in `ACTION_ITEMS.md`;
- FCPXML external-app validation, explicitly deferred by the owner.

Build/install success, XCUITest success, runtime behavior, physical input,
visual judgment and release/account state remain separate evidence stages. A
runner failure is not a product failure, and synthetic/replay evidence does not
close a physical-input gate.
