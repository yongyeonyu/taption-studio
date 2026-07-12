# test_result.md

## Current verification snapshot

- date: `2026-07-12`
- validated candidate: `01.01.65 (197)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app: `01.01.65 (197)`
- release note: `docs/release_notes/RELEASE_v01.01.65.md`
- completed baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.65`.
- focused App Store/provenance automation: `43/43` PASS.
- current screenshot XCUITest: `1/1` PASS.
- generic Taption build and generic UI build-for-testing: PASS.
- installed app metadata verified as `01.01.65 (197)`.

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

- KPD optimization appendix commits `a1698a497` and `af682e397` are integrated
  into main with a complete disposition audit.
- simulator destination/build reuse/privacy preflight, Xcode logger and
  interaction-threshold focused tests: `29/29` PASS.
- active release snapshot audit tests: `5/5` PASS; current repository version,
  build, next install, release note and baseline links pass `18/18` checks.
- retained physical scrub artifact re-analysis: PASS at mean `>=45fps` and
  `<=10ms/s`, actual `47.732fps` and `6.797ms/s`.
- generic iOS build through the shared quiet logger: PASS.
- no iPad install was performed for the script/document-only automation batch;
  the next changed install remains `01.01.66 (198)` or later.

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
