# test_result.md

## Current verification snapshot

- date: `2026-07-12`
- validated candidate: `01.01.50 (182)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app: `01.01.50 (182)`
- release note: `docs/release_notes/RELEASE_v01.01.50.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.50`.
- connected-iPad edge policy/state/clock tests: `50/50` PASS.
- connected-iPad clip edge integration replay: `1/1` PASS.
- focused video-analysis Python tests: `16/16` PASS.
- connected-iPad version and cut-detection policy tests: `21/21` PASS.
- generic Taption build: PASS,
  `ios/Reports/Logs/video-analysis-generic-build.log`.
- connected-device build, install and selected workflows: PASS.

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
