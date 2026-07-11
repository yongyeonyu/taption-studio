# test_result.md

## Current verification snapshot

- date: `2026-07-12`
- validated candidate: `01.01.40 (172)`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app: `01.01.40 (172)`
- release note: `docs/release_notes/RELEASE_v01.01.40.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.40`.
- project timing/lane script tests `34/34`; focused fixture/prewarm/project-open
  unit tests `6/6` remain valid for the unchanged production source.
- generic Taption build: PASS,
  `ios/Reports/Logs/dex172-generic-build.log`.
- connected-device build-for-testing, install and selected XCUITest: PASS,
  `ios/Reports/BetaDeviceTest/dex172-project-browser-open/`.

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
