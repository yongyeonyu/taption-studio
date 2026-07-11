# Two-Lane Hybrid Test Architecture

Taption's tests are separated by **need** into two lanes. Each lane exists
because the other physically cannot cover its job.

| Lane | What it is | Runner | Where it runs |
| --- | --- | --- | --- |
| **A — real-touch** | XCUITest methods that need genuine physical input, or that verify owner-reported-broken behavior and screen motion | `ios/Scripts/run_connected_ipad_taption_ui_tests.py --lane real-touch` | Out-of-process, on a **connected physical iPad**, via the XCUITest runner app |
| **B — function-level** | Logic/state measurement that drives `ContentViewModel` in-process | In-app **Test Console** (`TAPTION_TEST_CONSOLE_AUTORUN=all`) → pulled with `ios/Scripts/pull_taption_tests_runs.sh` | In-process inside the app |

Lane B is **not** in scope of this document's manifest — its source of truth is
`TestConsoleCatalog.allPlans` (`ios/Taption/test/TestConsoleCatalog.swift`). Lane
A's source of truth is the manifest `ios/Scripts/lib/test_lane_manifest.py`
(`REAL_TOUCH_XCUI_TESTS`).

---

## Categorization criterion (the owner's rule, verbatim)

> - **new-release / has-test-record → function-level** (Lane B, console `=all`)
> - **owner-reported-broken → real-touch** (Lane A, XCUITest)

The split is **NOT** merely "uses a gesture API vs not." Features that are newly
released or already carry an established regression record run fast in-process on
the function-level lane. The things the owner reports as **"not working well"**
(`잘 안된다`) get **real physical-touch verification**, because a function-level
assertion can miss real-UI / real-interaction / **motion** bugs.

Concretely, Lane A therefore contains:

1. **The irreducible physical-gesture set** — `press(forDuration:thenDragTo:)`
   drags/scrubs, `XCUICoordinate` drags, multi-finger/trackpad `pinch`, real
   hardware keyboard (`typeText`/`typeKey`) plus the keyboard-visibility audit
   family, timeline touch-target selection (where the *touch* is the assertion),
   cross-app Files/Downloads/Photos document pickers, and screenshot capture.
2. **The owner's current reported pain points** — playback follow/freeze,
   cut-boundary pin drag, project-open video load, timeline scrub
   responsiveness — verified through real touch **plus motion capture**.

Function-level (Lane B) covers identifier-existence and forced-fixture
state-assertion checks that were migrated to console plans (KPD-187/190/191/199):
`testEditorAutomationIdentifiersExist`, the `testNLE*ForcedFixture` assertion
checks, `testModelStorageDeleteUnusedForcedFixture`, and the `testVoice*Panel`
apply/insert assertions.

---

## Lane A capability: motion / dynamic-behavior verification (동작성)

The real-touch lane must verify **screen motion**, not only end-state — e.g.
whether the playhead is actually **moving** during playback, whether the UI stays
responsive, whether scrubbing/animation moves. It does this with
**capture-then-analyze**:

1. **Capture over time** — a screenshot series (or screen recording) taken across
   an interaction (t0 → t1 → t2 …).
2. **Analyze the capture** for motion/responsiveness — e.g. did the playhead's
   x-position advance monotonically across frames, or is it frozen?

A pure function-level assertion cannot see "is it visually moving/smooth"; only
capture+analyze can. This is exactly how the playback-freeze bug (**KPD-211**)
should be verified: tap Play, capture a short screenshot series over ~2–3 s,
analyze that the playhead X advances monotonically **and** that a control tap
still registers.

**Existing building blocks to reuse:**

- XCUITest `XCTAttachment(screenshot: XCUIScreen.main.screenshot())` — already
  used throughout `TaptionUITests`.
- The Help-screenshot capture harness — `ios/Scripts/capture_help_screenshots.sh`
  / `HelpScreenshotCaptureUITests.testCaptureRequestedHelpScreenshot`.
- Perf/motion analysis precedents — `ios/Scripts/analyze_touch_to_photon_latency.py`,
  `ios/Scripts/analyze_nle_perceived_delay.py`.

---

## How Dex runs Lane A (owner-free)

```bash
# Full real-touch lane on the connected physical iPad:
python3 ios/Scripts/run_connected_ipad_taption_ui_tests.py --lane real-touch
# (equivalent alias: --all-real-touch)
```

The runner:

- Loads `REAL_TOUCH_XCUI_TESTS` from `ios/Scripts/lib/test_lane_manifest.py` and
  passes each as an `-only-testing:` filter.
- Keeps the **physical-iPad-only gate**: with no connected iPad it records
  `status=skipped_no_connected_ipad` (never a simulator substitution).
- Keeps the **Host Automation Mode preflight**: on host failure it records
  `status=skipped_host_automation_preflight` and does **not** run `xcodebuild`.
- Writes a per-test summary (`passed`/`failed`/`skipped`/`unknown`, where
  `unknown` = the test never ran, so there is no false pass).

**Where logs land** (under `ios/Reports/BetaDeviceTest/<run_id>/`):

| Artifact | File |
| --- | --- |
| Run manifest (status, filters, `test_summary`) | `connected-ipad-taption-ui-tests.json` |
| Per-test pass/fail/skip summary | `real-touch-lane-summary.json` |
| xcodebuild output | `taption-ui-tests-xcodebuild.log` |
| xcresult bundle | `taption-ui-tests.xcresult` |
| Host preflight logs | `host-developer-tools-security.log`, `host-automation-mode.log`, `host-automation-mode-preflight.json` |

The default lane (single `testEditorAutomationIdentifiersExist` filter) is
unchanged for backward compatibility unless `--lane real-touch` /
`--all-real-touch` is passed.

## How Lane B runs

Set `TAPTION_TEST_CONSOLE_AUTORUN=all` to auto-run every plan in the in-app Test
Console, then pull the results:

```bash
ios/Scripts/pull_taption_tests_runs.sh
```

---

## Recommended NEW real-touch tests (owner pain — to add next)

These do **not** yet exist as real-touch XCUITests. They are specified here so
they can be added to `ios/TaptionUITests` (Swift not written by this task). Once
added, append their `TaptionUITests/<Class>/<method>` filters to
`REAL_TOUCH_XCUI_TESTS`.

### 1. `playback playhead-motion` (KPD-211, playback freeze)
- **Interaction:** tap Play.
- **Capture:** N screenshots at ~200 ms intervals over ~2–3 s to Reports/.
- **Analyze:** playhead x-position is **strictly increasing** across the series
  (catches freeze); AND a mid-run control tap (e.g. pause) toggles playback state
  (verifies buttons stay responsive during playback).

### 2. `cut-boundary pin drag` (KPD-199/201, "안 됨")
- **Interaction:** `press(forDuration:thenDragTo:)` the ruler cut-boundary pin;
  long-press to delete; long-press to add a new boundary.
- **Capture:** before/after screenshots of the ruler.
- **Analyze:** the pin's x-position moved to the target; a deleted pin is gone; an
  added pin appears at the pressed x. (The handlers are covered function-level;
  this proves the **real gesture** path.)

### 3. `project-open video-load` (KPD-197/203)
- **Interaction:** open a saved project.
- **Capture:** screenshot series from tap → up to a load timeout.
- **Analyze:** the video frame becomes non-blank within budget AND the playhead is
  usable (a scrub moves it).

### 4. `large-project scrub responsiveness`
- **Interaction:** drag the playhead / global-canvas scrub on a large project.
- **Capture:** screenshot series across the drag.
- **Analyze:** the playhead **tracks the finger** without stalls (x advances in
  step with the drag, no frozen gaps).

### Recommended capture+analyze harness (to build next — not built by this task)

A lightweight harness would make the above repeatable:

- **`ios/Scripts/capture_playhead_motion_series.sh`** — drives the interaction
  through the XCUITest runner and captures a timestamped screenshot series into
  `ios/Reports/.../playhead-motion/` (frame_0000.png … frame_NNNN.png + a
  `frames.json` with per-frame capture timestamps).
- **`ios/Scripts/analyze_playhead_motion.py`** — reads the frame series, locates
  the playhead marker's x-position per frame (by known accessibility-anchored
  crop or template match), and computes: is x strictly increasing, max stall gap
  (ms with no movement), and total travel. Emits a JSON verdict
  (`moving` / `frozen` / `stalled`) — mirroring the `analyze_*` precedents.
