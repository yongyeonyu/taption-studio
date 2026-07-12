# test_result.md

## Current verification snapshot

- date: `2026-07-12`
- validated candidate: `01.01.65 (197)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app: `01.01.71 (203)`
- release note: `docs/release_notes/RELEASE_v01.01.71.md`
- completed baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.71`.
- optimize automation/analyzer/runner/sharding tests: `19/19` PASS.
- focused policy and visual snapshot tests: `18/18` PASS.
- generic Taption build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- installed app metadata verified as `01.01.71 (203)`.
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

- KPD optimization body/appendix commits `a1698a497` and `af682e397` have a
  complete implementation/proof/rejection disposition in `docs/optimize.md`.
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
- the installed `01.01.71 (203)` basic-feature proof does not replace the full
  `01.01.65 (197)` behavior baseline. The next changed install is
  `01.01.72 (204)` or later.

### Proof boundaries still open

- manual same-direction two-finger `ui_touch` latency;
- current-session software-keyboard owner repro;
- real iPad-connected external-keyboard matrix;
- owner tactile/visual feel checks;
- low-end iPhone plus public Release approval;
- model/license/account/legal gates in `ACTION_ITEMS.md`;
- FCPXML external-app validation, explicitly deferred by the owner.

Build/install success, XCUITest success, runtime behavior, physical input,
visual judgment and release/account state remain separate evidence stages. A
runner failure is not a product failure, and synthetic/replay evidence does not
close a physical-input gate.
