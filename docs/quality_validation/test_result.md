# test_result.md

## Current verification snapshot

- date: `2026-07-12`
- validated candidate: `01.01.57 (189)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app: `01.01.57 (189)`
- release note: `docs/release_notes/RELEASE_v01.01.57.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.57`.
- connected-iPad trackpad gesture policy tests: `49/49` PASS.
- two-finger decision analyzer focused test: PASS.
- connected-iPad XCUITest pinch decision trace: `1/1` PASS.
- connected-iPad trackpad gesture policy tests: `47/47` PASS.
- first-preview analyzer focused test: PASS.
- connected-iPad XCUITest pinch and internal slice replay: `2/2` PASS.
- connected-iPad PerfSignpost vocabulary tests: `6/6` PASS.
- interaction analyzer unit tests: `4/4` PASS.
- connected-iPad actual scrub metric: `1/1` PASS; metric/app-log analyzer PASS.
- connected-iPad scrub responsiveness: `1/1` PASS; six monotonic samples
  `64 -> 94 -> 125 -> 156 -> 186 -> 217`.
- connected-iPad memory accumulator tests: `7/7` PASS.
- media-memory analyzer unit tests: `5/5` PASS; current five-run device bundle
  PASS.
- generic Taption build and generic `Taption Tests` build-for-testing: PASS.
- connected-iPad compact layout/popup policy tests: `43/43` PASS.
- connected-iPad File, cursor/keyboard-retention and popup UI tests: `3/3`
  PASS; cursor keyboard-hide count remained `0 -> 0`.
- iPhone simulator File, cursor/keyboard-retention and popup UI tests: `3/3`
  PASS. Connected-iPhone proof remains open until the iPhone is unlocked.
- connected-iPad launch performance: `1/1` PASS; five AppLaunch samples, mean
  `0.827s`, median `0.806s`, range `0.804–0.902s`.
- connected-iPad edge policy/state/clock tests: `50/50` PASS.
- connected-iPad clip edge integration replay: `1/1` PASS.
- focused video-analysis Python tests: `16/16` PASS.
- connected-iPad version and cut-detection policy tests: `21/21` PASS.
- generic Taption build: PASS,
  `ios/Reports/Logs/video-analysis-generic-build.log`.
- connected-device build, install and selected workflows: PASS.

### Current 183 compact-device and export behavior

- The phone File control exposes the primary open action while retaining its
  long-press overflow menu.
- Vertical subtitle-row navigation transfers first responder through the
  keyboard-retention field; the connected-iPad run recorded no keyboard hide.
- Phone-landscape editor/style/settings budgets stay inside the available
  viewport in simulator and connected-iPad tests.
- Connected-iPad visual evidence:
  `docs/handoff/screenshots/v01.01.51-ipad-file-menu.png`,
  `docs/handoff/screenshots/v01.01.51-ipad-cursor-keyboard-retention.png`,
  `docs/handoff/screenshots/v01.01.51-ipad-landscape-style-popup.png`, and
  `docs/handoff/screenshots/v01.01.51-ipad-landscape-settings-popup.png`.
- Subtitle-only VFR export: `1.789s`, duration delta `0.0007s`, maximum cue
  boundary error `3.333ms`, `3597 -> 4` frames.
- Burned export: `24.118s`, duration delta `0.0007s`; full decode, upright
  subtitle visuals and Photos save PASS. QuickTime and AVFoundation accepted
  both outputs.
- Evidence: `docs/validation_evidence/export_performance_v01.01.51.md`,
  `ios/Reports/BetaDeviceTest/export-perf-183-subtitle/`, and
  `ios/Reports/BetaDeviceTest/export-perf-183-burned-r2/`.
- Launch evidence: `docs/validation_evidence/launch_performance_v01.01.51.md`
  and `ios/Reports/BetaDeviceTest/launch-performance-183.xcresult`.

### Current 184 media peak-memory behavior

- 4K AV1 -> HEVC cold/warm: `13.104/13.087s`, peak RSS `507.0/509.3MB`,
  software AV1 decode -> Apple VideoToolbox HEVC encode, thermal nominal.
- 4K AV1 cancellation: peak RSS `476.9MB`, progress `0.0392`, new temp files
  after cancel `0`, thermal nominal.
- 4K HEVC cold/warm open and playback: `56/62` samples, peak RSS
  `400.6/400.6MB`, player ready/keep-up, subtitle anomalies `0`.
- Evidence: `docs/validation_evidence/media_peak_memory_v01.01.52.md` and
  `ios/Reports/BetaDeviceTest/perf-memory-184-analysis.json`.

### Current 186 interaction metric behavior

- Actual global-canvas scrub drove five measured signpost intervals on iPad;
  frame-rate mean/range `47.73 / 43.42–54.86fps`.
- Hitch ratio mean/range `6.80 / 0–18.90ms/s`; interval duration mean/range
  `2.208 / 2.202–2.211s`.
- App JSONL recorded six matched start/completion pairs including warm-up.
- Independent functional scrub series advanced monotonically `64 -> 217` with
  matching video-frame samples.
- Initial `185` owner mismatch and first `186` automation-mode timeout are
  excluded and documented separately from the accepted `186-r2` product proof.
- Evidence: `docs/validation_evidence/interaction_signpost_v01.01.54.md` and
  `ios/Reports/TestResults/interaction-scrub-metric-ipad-186-r2.xcresult`.

### Current 188 first-preview breakdown

- XCUITest pinch: touch-down to first preview `186.79ms`; pending to first move
  `28.13ms`, first move to mode lock `155.46ms`, mode lock to preview `0.29ms`.
- Move-to-visual p95 was `0.053ms`, isolating classification rather than render
  propagation as the dominant stage.
- Internal two-finger slice replay: total `0.64ms`, classification `0ms`, visual
  after lock `0.58ms`, model commit `1`; it is not physical-input proof.
- Evidence:
  `docs/validation_evidence/first_preview_latency_breakdown_v01.01.56.md`.

### Current 189 decision-condition trace

- First delivered pinch decision: pending, scale `0.376%`, distance delta
  `2.97pt`; only `pinch_scale_met` was false.
- Locked decision: pinch, scale `2.045%`, distance delta `16.12pt`; all four
  pinch conditions true after 17 decision samples.
- Current-session classification window `153.39ms`, visual after lock `1.16ms`.
- No threshold changed; counterfactual crossing times and manual input remain
  the next gate.
- Evidence: `docs/validation_evidence/two_finger_decision_trace_v01.01.57.md`.

### Current 182 clip-strip edge auto-scroll behavior

- Raw trim-handle coordinate drag and model commit were proven separately;
  XCUI arbitration across the overlapping trim/merge/clip gestures is not used
  as proof of stationary edge consumption.
- Probe-only on-device replay drove the production trim preview, session,
  clock, fixed-center seek, ghost and model commit path.
- Edge x=`1362` in a `1366`-point viewport produced repeated consumed ticks;
  session frame advanced `900 -> 1110` and both ghost/model commits applied
  leading/shorten `210` frames.
- Evidence: `ios/Reports/BetaDeviceTest/clip-edge-auto-scroll-182/latest.jsonl`,
  `ios/Reports/Logs/clip-edge-auto-scroll-ui-test-182.log`, and
  `docs/handoff/screenshots/v01.01.50-nle-clip-edge-auto-scroll.png`.

### Current 182 internal STT2 surface

- Connected-iPad UI test `1/1` PASS: internal admin popup visibly contains
  Small, Medium and Large model rows, model-file controls, and `Use STT2`.
- Connected-iPad internal-allow/public-reject contracts `2/2` PASS.
- High-tier and regional catalog audits remain safely blocked: public/default
  exposure is off, Medium runtime download is off, and no regional slot is
  accepted without its complete proof bundle.
- Visual evidence:
  `docs/handoff/screenshots/v01.01.50-internal-stt2-surface.png`.

### Current 174 video-analysis behavior

- Hand-annotated 60-second real fixture: `+10` detected `11/11`, missed `0`,
  over-detected `0`, mean/max error `0ms`; repeat run produced the same 11
  boundaries and `-10` produced none.
- Deterministic real-footage fast-cut/dissolve fixture: hard cuts at frames
  `120, 240, 255, 270`; dissolve midpoint expected `387`, detected `385`
  (`33.37ms`); missed `0`, over-detected `0`.
- Explicit VAD contract: no media-open/Apply premature start; Start completed;
  VAD-only kept one clip; auto-cut changed `1 -> 5` clips.
- Split/delete preserved both subtitle rows; no whole-track wipe.
- Evidence:
  `ios/Reports/BetaDeviceTest/dex174-video-analysis-ground-truth/` and
  `ios/Reports/BetaDeviceTest/dex174-video-analysis-fastcuts-dissolve/`.
- Visual evidence:
  `docs/handoff/screenshots/dex174-video-analysis-progress-plus10.png`,
  `docs/handoff/screenshots/dex174-video-analysis-vad-auto-cut.png`, and
  `docs/handoff/screenshots/dex174-video-analysis-subtitles-preserved.png`.

### Current 172 project-browser behavior

- Production managed-project store/reader and actual browser row XCUITest:
  `1/1` PASS.
- Prefetch file/JSON/SRT load `14ms`; tap-to-shell `33ms`; first subtitle
  paint/media ready `39ms`; open complete `39ms`; analyzer PASS.
- Browser row and opened editor screenshots:
  `docs/handoff/screenshots/dex172-project-browser-row.png` and
  `docs/handoff/screenshots/dex172-project-browser-opened.png`.
- Photos-backed project behavior remains open until a real current-session
  Photos asset identifier is available.

### Retained 158 device behavior

- Full real-device plan: assertion failures `0`, workflow failures `0`, seven
  snapshots, duplicate evidence `0`, paired SRT loaded.
  Evidence: `ios/Reports/BetaDeviceTest/dex158-real-device-full/`.
- Multiclip plan: assertion failures `0`; clip forward/back transport changed
  selected clip and frames as expected, with a visual snapshot.
  Evidence: `ios/Reports/BetaDeviceTest/dex158-real-device-multiclip/`.
- Selected real-touch XCUITest: cut-boundary pin real drag + long-press add and
  project video load/playhead usability passed `2/2`.
  Evidence:
  `ios/Reports/AllTaptionTests/dex158-cut-project-selected/real-touch/taption-ui-tests.xcresult`.
- Dense 320-subtitle paired render-spine proof: both lanes assertion failure 0,
  frame drop 0, display max 120Hz; CPU p95 `100.1% -> 98.9%`, all seven cache
  rates non-regressing and main-hop allocation/tick 0.
  Evidence: `ios/Reports/BetaDeviceTest/dex158-reactive-off/`,
  `ios/Reports/BetaDeviceTest/dex158-reactive-on/`, and
  `ios/Reports/BetaDeviceTest/dex158-reactive-paired-analysis.json`.

### Immediately preceding 157 interaction/storage proof

- Auto Caption preparation visual progression `22% -> 24% -> 28%`, physical
  XCUITest PASS.
- Temporary/managed storage reclaimed approximately `18.1GiB -> 0.58GiB`;
  unused Whisper models reduced while retaining the selected model.
- Multitouch pinch XCUITest PASS: two-or-more-touch records 5, keyboard hide 0,
  first-preview p95 185.46ms, move-to-visual p95 0.38ms.
- Deterministic two-finger slice replay XCUITest PASS: request, mode, visual,
  drag summary and model commit present; keyboard hide 0.
- These 157 results remain valid evidence for unchanged production paths, but
  deterministic replay is not a substitute for a manual physical
  same-direction two-finger gesture.

### Proof boundaries still open

- Photos-backed project-browser row timing with a real asset identifier;
- manual same-direction two-finger `ui_touch` latency;
- real external-keyboard route matrix and hardware-keyboard inline layout;
- owner tactile/visual feel checks;
- model/license/account/legal gates listed in `ACTION_ITEMS.md`.

Build/install success, XCUITest success, runtime behavior, visual judgment and
release/account state are reported separately. A runner failure is not a product
failure, and synthetic/replay evidence does not close a physical-input gate.
