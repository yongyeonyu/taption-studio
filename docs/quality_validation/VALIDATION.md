# Validation

Choose the smallest proof that can validate the changed owner. Expand only when
the failure or risk requires it.

## Proof surfaces

Report these separately:

- source or document inspection
- focused unit test
- generic build
- simulator behavior
- physical-device install/readback
- physical-device runtime or touch behavior
- archive/export/upload/App Store state

A PASS on one surface does not imply another.

## Docs-only changes

```bash
git diff --check
test ! -e docs/agent_communication
test ! -e docs/handoff
test ! -e docs/workflow_operations/AGENT_HARNESS.md
test ! -e ios/Scripts/cpd_delegate.sh
test ! -e ios/Scripts/jammini_delegate.sh
```

Check every changed Markdown link and ensure `ACTION_ITEMS.md` contains only
unfinished work. No Xcode build is required for documentation-only changes.

## Current performance and correctness gates

Quote these values. Re-check the source constant with `rg` before reporting a
different number; comments, chat history and old reports drift.

- **240 Hz synchronous input-work budget: `4.167 ms`**
  (`ios/Taption/Core/Engine/Policy/InteractionFrameBudgetPolicy.swift`'s
  `targetRefreshHz = 240`; consumed as
  `TimelineWaveformGPUScene.interactionBudgetMilliseconds`). This gates
  per-tick synchronous work and the GPU drawable-wait path. It is a
  different metric from the display-presentation p95 below; do not
  conflate the two or substitute one number for the other in a report.
- **120 Hz display-presentation p95: `8.333 ms`** (`1_000.0 / 120.0`,
  `BetaDeviceTestRunner+EditingLatencyMatrix.swift`'s `tierAPassed` check).
  This is the current pass bar for editing-latency Tier A p95 numbers and
  for the timeline zoom/scrub p95 in the contract below.
- **Release decoder settle: `<= 100 ms`**
  (`TimelineScrubSeekCoalescerTests`, `VideoPlaybackUXControllerTests`).
- **Playback heartbeat: p95 `<= 50 ms`, max `<= 120 ms`**
  (`BetaDeviceTestRunner.swift`). Valid only when the recognized, non-gap
  subtitle count is `>= 1`. With 0 recognized subtitles the run is recorded
  as `status: "precondition_unmet"` and must be excluded from the measured
  set — an empty-timeline number is never a passing heartbeat.

## Simulator limits

The Simulator SDK does not declare `MTLDrawable.addPresentedHandler`
(`TimelineWaveformGPUScene.swift`). Any drawable-presentation acknowledgement
path gated on that callback (backpressure exit counters, presented-latency
telemetry) cannot execute in the simulator by construction. A simulator run
reporting `0` for those fields proves only that the simulator was used, not
that the path is dead, fixed or passing. Those numbers must come from a
physical device.

## Console / runtime-warning capture

The app-container JSONL log (and the newest iCloud Taption log pulled by the
command below) never contains SwiftUI runtime warnings — nothing in the app
process intercepts them (no `dup2`/`freopen`/`OSLogStore` reader in the
runner). A `0`-count field read from that JSONL is not proof a warning did
not fire. A gate that depends on "no SwiftUI runtime warning" requires an
actual console/os_log capture taken during the exact interaction window
(`devicectl device process launch --console`, or an XCUI run with its
xcresult console attached). Without that capture, report the gate as
**전제 미충족**, not PASS.

## Version

```bash
cd ios
Scripts/validate_version.sh
```

The release note, `AppVersion.current`, `MARKETING_VERSION` and
`CURRENT_PROJECT_VERSION` must agree.

## Focused tests

Use an exact test target or selector. Preserve selector parentheses in
reports. A selector missing its parentheses (e.g. `.../OwnerTests/testCase`
instead of `.../OwnerTests/testCase()`) matches zero Swift Testing methods;
`xcodebuild` still exits `0` and prints a summary, so the run looks green
while nothing ran. Run `Scripts/taption_tests_zero_execution_gate.py` (or
read the xcresult's total/passed/failed/skipped counts directly) before
reporting PASS, and state the counts as "실행 N / 통과 N" — never "통과" alone.

```bash
cd ios
xcodebuild test \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:'TaptionTests/OwnerTests/testCase()' \
  -resultBundlePath Reports/Focused.xcresult \
  -quiet
```

Use `xcresulttool` or the repository result summarizer to prove total, passed,
failed and skipped counts. Console text alone is not an executed-count proof.

## Generic build

```bash
cd ios
xcodebuild -project taption.xcodeproj -scheme Taption \
  -destination 'generic/platform=iOS' build -quiet
```

Build success proves compilation/signing only.

## Connected iPad

Run physical-device work only when requested or when device behavior is part of
the acceptance criteria.

```bash
cd ios
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```

Record:

- exact Git SHA and dirty state
- device ID/model/OS
- installed bundle version/build readback
- exact test selector and xcresult counts
- current-session log, screenshot or recording path
- visible behavior result

For trim, drag, pinch, keyboard, playback or performance work, retain a
recording or current app log that shows the requested behavior. Synthetic XCUI
and direct owner-finger proof are separate results.

Run headless physical XCUITest through
`Scripts/run_connected_ipad_taption_ui_tests.py`. The runner uses
`-collect-test-diagnostics never` so a completed run cannot block on
`devicectl diagnose` requesting a host `sudo` password. Collect a device
diagnostic archive separately only when its additional evidence is required.

### Automation-mode timeout: device daemon, not configuration

A `Timed out while enabling automation mode` failure at a fixed ~60 s
ceiling, across repeated fresh runner processes on the *same* iPad/OS build
that established automation mode in well under a second earlier the same
day, is a **wedged device automation daemon**, not a project, script or flag
problem (confirmed across three consecutive runs). Do not re-litigate
Xcode/DDI/pairing/flags once that pattern holds; report it as a device-side
infrastructure failure (reboot/re-pair needed) and move on.

`host-automation-mode.log`, written by
`Scripts/audit_xcui_automation_mode_preflight.py` from
`/usr/bin/automationmodetool status`, reports the **Mac host's** Automation
Mode state — `automationmodetool` is a macOS binary. A clean/enabled
`host-automation-mode.log` proves only that the Mac side is fine; it is not
evidence the iPad itself is responding, and does not contradict a
wedged-device diagnosis.

### `AISS_*` flag propagation

`Scripts/run_beta_device_test.sh` forwards `AISS_*` environment variables by
**prefix**, not by a hand-maintained name list: any `AISS_*` variable present
in the script's environment is passed through verbatim in addition to the
explicitly-handled names. A flag absent from the old explicit list used to
be silently dropped from the app's launch JSON, so both arms of an A/B could
run with the flag OFF while the report still printed numbers. For every
`AISS_*` flag in a lane, record the requested value and the app-reported
effective value, and hard-FAIL the lane on any mismatch — do not trust the
shell invocation alone.

### Local performance-fixture precondition

The canonical 30-minute/1,000-caption fixture
(`ios/Reports/Fixtures/Performance/taption-perf-30m.mp4` /
`.srt`) is Git-ignored and exists only in fixture-provisioned checkouts.
Before running XCUI/device benchmarks that depend on it in a worktree,
either copy the pair into place or set `TAPTION_UI_TEST_BENCH_VIDEO` /
`TAPTION_UI_TEST_BENCH_SRT` to machine-local copies; otherwise the run fails
on a missing-fixture precondition, not a product regression.

### Absolute timeline synchronization contract

This contract applies without exception in normal mode and in edit mode with
either the software keyboard or an external keyboard:

- The complete center playhead—handle and full-height clip-to-subtitle
  tail—remains permanently fixed to one shared horizontal center X during
  playback and every timeline navigation, seek, scrub and drag interaction.
  Moving any part of it away from center is a failure.
- Playback and timeline navigation move the ruler, waveform, clip segments and
  subtitle segments together underneath the fixed playhead as one timeline
  from the same AVPlayer timebase and exact frame-to-X transform.
- Every touch-navigation-widget drag input updates the video preview, waveform,
  clip segments, subtitle segments and active subtitle editor to the same exact
  frame in the same interaction update. The subtitle and clip containing that
  frame are highlighted immediately. Waiting for touch release to synchronize
  any surface is a failure.
- This live drag behavior is the editor's non-negotiable default, not an
  optional detail level: the active subtitle-editor row, clip block, subtitle
  block and both containing-frame highlights must all change on every input
  frame. An optimization that freezes, defers, hides or release-only updates
  any one of those four surfaces is a functional regression regardless of its
  measured frame rate.
- At every playback time, every subtitle entering the visible main timeline
  keeps both its segment block and its internal text. A populated subtitle
  list, video burn-in/preview or global overview does not substitute for this
  proof. Any blank or textless main-track interval while a timed cue exists is
  a failure.

For timeline scrub performance, test every supported zoom-button step in both
directions. At every scale and in every interaction state, the green playhead
handle and its full-height tail must stay on one fixed center X while the ruler,
waveform, clip and subtitle content move monotonically underneath via one
frame-to-X transform. Direct timeline touch must change the exact current frame
and all synchronized surfaces in the same interaction update without changing
the playhead X, then commit the exact release frame. On a 120 Hz device,
input-to-visible movement p95 must be at most `8.333 ms`; report
display-interval drops separately instead of converting a p95 pass into a
zero-drop claim.

Measure the synchronous input route, next visible presentation, first actual
intermediate AVPlayer preview seek and release-frame decoder completion as four
separate intervals. The shipping path must still request the exact preview
frame during the gesture; a DEBUG seek bypass may distinguish a hypothesis but
cannot pass behavior. On finger-up, record the immediate exact
timeline/model-frame commit before awaiting long-GOP decoder completion, then
report decoder settle against its own gate. Harness-only lane teleports and
their SwiftUI cleanup must finish before the gesture probe is armed.

Long-form playback must also cross more than two initial viewport widths. Use
the physical `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` project
as the current candidate and prove the absolute subtitle block/text contract
continues after repeated materialization-window refreshes.

## Current log diagnosis

Prefer the newest iCloud Taption log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt*' \
  -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

If unavailable, copy the current app-container log. Correlate user action,
monotonic start/end events, duration and invocation count before changing code.

## Closeout

Before reporting completion:

1. Recheck `git status --short --branch`.
2. Run `git diff --check`.
3. Name the exact tests/build/device actions that ran.
4. State all unrun proof surfaces.
5. Confirm unrelated dirty files were preserved.
