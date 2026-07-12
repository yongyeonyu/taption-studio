# KPD optimize appendix integration audit — 2026-07-12

## Scope

- KPD source commits:
  - `a1698a497` — test-automation research (Appendix A)
  - `af682e397` — consolidated checklist (Appendix B)
- Audit baseline: current `main`, Taption `01.01.65 (197)`.
- The source branch changed only `docs/optimize.md`; it contained research and
  unchecked proposals, not app code.

## Adopted in this integration

- `ios/Scripts/run_all_simulator_xcui_tests.sh` now builds once with
  `build-for-testing`, installs the built app on the exact resolved simulator,
  grants only `photos` and `microphone`, and runs with
  `test-without-building`. It never uses a `grant all` shortcut.
- `ios/Scripts/resolve_simulator_destination.py` resolves explicit IDs or exact
  name/OS pairs from `simctl` JSON and fails closed on unavailable devices.
- `ios/Scripts/lib/xcode_logging.sh` no longer crashes under macOS Bash when
  `TAPTION_XCODEBUILD_PACKAGE_AUTH_PROVIDER` is intentionally empty.
- `ios/Scripts/analyze_interaction_signpost_metrics.py` accepts optional mean
  frame-rate and hitch-ratio thresholds. The retained build-186 artifact passes
  a provisional mean gate of `>=45fps` and `<=10ms/s` (`47.732fps`,
  `6.797ms/s`). This is a re-analysis of retained evidence, not a new device run.
- Focused Python/shell integration coverage proves simulator resolution and the
  order `build -> install -> named grants -> test-without-building`.

## Appendix B disposition

| Proposal | Current disposition and evidence |
| --- | --- |
| Lower export/transcode/STT QoS | Already implemented through `AdaptiveResourceGovernor`, utility/background task priorities, and thermal-aware policies. Current AV1 and Recognition device proofs are retained in the live baseline. |
| Add `swift-snapshot-testing` | Adapted, without adding a third-party package. Taption already has first-party `compare_snapshot_regions.py`, `screenshot_diff_harness.py`, deterministic Help scenarios, and physical XCUITest screenshot attachments. Adding a second snapshot dependency would duplicate the active proof path. |
| Add hitch-ratio regression gate | Adopted as configurable mean thresholds. The research's fixed `<5ms/s` value was not hard-coded because the accepted five-run device baseline averages `6.80ms/s`; a threshold that rejects the baseline would be an invalid gate. |
| Pre-grant simulator permissions | Adopted for named `photos` and `microphone` services; `grant all` remains forbidden. |
| Split per-segment observation / extend dense reducer | Already implemented by the dense primitive reducer and its idle/fit-zoom extension (`b8139b2da`, `92c842c62`). Current dense baseline remains non-regressing. |
| Audit scrub clock | Already implemented: playback/timeline visual clocks use `CADisplayLink` and `PlaybackRefreshClock`; real scrub `XCTOSSignpostMetric` evidence is retained. |
| Measure large-media peak memory | Already completed for 4K AV1 and large HEVC cold/warm/cancellation runs; current values are summarized in `docs/optimize.md`. |
| Keep deterministic in-app and real-touch lanes separate | Already implemented. In-app beta plans drive command/model seams; XCUITest remains the Mac-hosted physical input lane. No private touch injection is shipped. |
| Replace large editor stack with `List` | Experimented and rejected in `7b3ad8314`; it regressed the editor surface and was not promoted. |
| Parallelize export tracks | Not promoted without a failing measurement. Current subtitle-only and burned exports pass timing, decode, visual, and Photos proof; speculative concurrency would widen ordering and memory risk. `TimelineRenderChunkPlanner` remains the tested pure sharding seam. |
| Add thermal hooks | Already implemented in `DeviceResourceManager`, `AdaptiveResourceGovernor`, burned-export policy, and Recognition diagnostics. |
| Audit launch/dyld | Already measured on current iPad: five-launch mean `0.827s`, median `0.806s`. No failing launch measurement remains. |
| Confirm VideoToolbox route | Already owned by `MediaCodecRouteOwner` and `CodecRouteDiagnostics`, with unit coverage and device codec-route fields. |
| Add SwiftMonkey | Not adopted. Random runner input does not close deterministic touch/keyboard requirements and adds another external dependency; existing deterministic model, replay, XCUITest and physical-touch lanes remain authoritative. |
| Reuse builds and shard tests | Build reuse is adopted in the full simulator XCUITest runner. Parallel sharding remains off for the shared-state suite; physical-only cases are explicitly excluded and real-device lanes remain serialized. |

## Result

All KPD Appendix A/B proposals have a current-main disposition. No unchecked
copy is retained in the live optimization queue. Future work is reopened only
by a failing current-session measurement or an owner/external gate in
`docs/planning_queue/ACTION_ITEMS.md`.

Validation for this script/document integration:

- focused Python/shell tests: `29/29` PASS.
- retained physical-device signpost re-analysis: PASS at mean `>=45fps` and
  `<=10ms/s`.
- version validation: PASS, unchanged `01.01.65 (197)`.
- generic iOS build: PASS,
  `ios/Reports/Logs/kpd-appendix-automation-generic-ios-197.log`.
- no iPad install was performed because no app-target source or release version
  changed; the next changed install remains `01.01.66 (198)` or later.
