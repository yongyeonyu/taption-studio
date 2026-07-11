> **OWNER DECISION (KPD-219, 2026-07-11): Option 2 — a separate "Taption Tests"
> home-screen app icon (`com.taption.tests`).** Dex: create the target below,
> sign, and install it. The unattended run then uses
> `APP_BUNDLE_ID=com.taption.tests DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh`.
> `TaptionTestsApp.swift` now reads `TAPTION_TEST_CONSOLE_AUTORUN` at launch
> (KPD-219), so the standalone app autoruns every plan unattended.

# Taption Tests app — Dex target-creation spec (KPD-151 slice ⑦)

This directory holds the **source** for the standalone **"Taption Tests"**
console app (`com.taption.tests`). Per KPD-151 "⑦ 첫 빌드·서명·설치는 Dex 몫",
the Xcode **target creation + first build / sign / install to the iPad is Dex's
job**. Claude deliberately did **not** touch
`ios/taption.xcodeproj/project.pbxproj` — Dex is about to build the whole app
(build 140) with the owner's landed features, and hand-edited pbxproj target
surgery with no compile to validate is too risky for the shared project.

The goal: consolidate every currently-implemented in-app test into ONE
"Taption Tests" app so KPD/Dex (not the owner) can run exactly the tests they
want and pull the logs — and **remove** the separate
`com.taption.appUITests` xctrunner app from the iPad.

---

## What Claude created (all NEW, nothing existing modified except additively)

Console app source (this directory, `ios/TaptionTestsApp/`, OUTSIDE the main
target's synced root):

- `TaptionTestsApp.swift` — `@main` (gated behind `TAPTION_TESTS_APP`).
- `Info.plist` — minimal iOS app (no iCloud, no usage strings — see below).
- `TaptionTests.entitlements` — minimal, no iCloud, no App Group.

Shared logic (added to the **main Taption target** under `ios/Taption/test/`, so
it links into both the app and this console, and is unit-tested by
`ios/TaptionTests`):

- `TestConsoleView.swift` — the SwiftUI console, `TestConsoleRootView` /
  `TestConsoleView` (DEBUG-only). **Moved** here from `ios/TaptionTestsApp/` so
  it compiles into the main Taption target for Option 1 (main-app internal
  entry). It still links into the separate console target too, because that
  target compiles the whole `Taption` synced root (see step 3) — so the
  standalone `@main` in `TaptionTestsApp.swift` still resolves
  `TestConsoleRootView()`.
- `TestConsoleCatalog.swift` — the 15 plans + Mac-lane flow list (pure).
- `TestConsoleResultsModel.swift` — run-store parsing + zero-execution verdict (pure).
- `TestConsolePreflight.swift` — Photos/storage/lock preflight decisions (pure).
- `BetaDeviceTestConsoleRunner.swift` — `ContentViewModel.runBetaDeviceTestPlanFromConsole(...)`,
  the additive hook that runs a plan through the existing runner + run store
  without the one-shot `didStartBetaDeviceTest` guard.

Tests: `ios/TaptionTests/TestConsole/TestConsoleModelTests.swift`.

---

## Xcode steps to create the `com.taption.tests` target

Match these to the existing `Taption` target (values read from the current
project):

| Setting | Value |
| --- | --- |
| `IPHONEOS_DEPLOYMENT_TARGET` | `18.0` |
| `SWIFT_VERSION` | `5.0` |
| `DEVELOPMENT_TEAM` | `4FWG8XXYM7` |
| `CODE_SIGN_STYLE` | `Automatic` |
| `MARKETING_VERSION` | `01.01.19` (current) |
| `CURRENT_PROJECT_VERSION` | `151` (current — match the app build) |

1. **Add target** → iOS → **App**. Product Name: `Taption Tests`. Bundle
   Identifier: `com.taption.tests`. Interface: SwiftUI. Language: Swift. Do NOT
   let the template generate its own `App.swift`/`ContentView.swift` — delete
   those template files; this directory already provides the entry point.

2. **Add this directory's files** to the new target: `TaptionTestsApp.swift`
   only. (`TestConsoleView.swift` is no longer in this directory — it moved to
   `ios/Taption/test/` and reaches this target through the `Taption` synced root
   added in step 3, so do NOT add it explicitly or it double-compiles.) Set:
   - **Info.plist** build setting → `INFOPLIST_FILE = ios/TaptionTestsApp/Info.plist`.
   - **Code Signing Entitlements** → `CODE_SIGN_ENTITLEMENTS = ios/TaptionTestsApp/TaptionTests.entitlements`.
   - `GENERATE_INFOPLIST_FILE = NO` (we ship an explicit Info.plist).

3. **Give the console the app's source** so it can call `ContentViewModel`, the
   runner, and the run store. Recommended (least churn on a synced-root project):
   add the existing **`Taption`** `PBXFileSystemSynchronizedRootGroup` to the
   new target's *Compile Sources*, **with `TaptionApp.swift` added as a
   per-target exception** (`PBXFileSystemSynchronizedBuildFileExceptionSet` →
   `membershipExceptions = (TaptionApp.swift)`), so the app's own `@main` is NOT
   compiled into the console. Result: exactly one `@main` in the console module
   (this directory's `TaptionTestsApp.swift`).
   - Alternative: compile `Taption` as a framework/static library the console
     links. Heavier; only do this if the shared-source route causes duplicate
     symbol issues.
   - The `Assets.xcassets`, `Resources`, model bundles, and the
     `Taption-Bridging-Header.h` the app needs must also be on the console
     target (add the same synced group / set
     `SWIFT_OBJC_BRIDGING_HEADER = ios/Taption/Taption-Bridging-Header.h`).

4. **Compilation conditions** (this is the `@main` safety switch — do not skip):
   - Debug: `SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG TAPTION_TESTS_APP $(inherited)`
   - Release: `SWIFT_ACTIVE_COMPILATION_CONDITIONS = TAPTION_TESTS_APP $(inherited)`

   `TAPTION_TESTS_APP` is what activates this directory's `@main`. If you forget
   it, the console links with **no entry point** ("no main") — a loud build
   error, by design, never a silent wrong launch. The console only *functions*
   in **Debug** (the beta device-test runner types are `#if DEBUG`); a Release
   build shows a "requires a DEBUG build" screen. **Install the Debug config.**

5. **Signing**: same team (`4FWG8XXYM7`), automatic signing, a development
   provisioning profile for `com.taption.tests` (registered to the test iPad).
   This is a dev-signed internal app; it resolves to the `.internalBuild`
   channel (Debug ⇒ internal), which is what unlocks the console at runtime.

### Why no iCloud / App Group / usage strings

- **No iCloud**: the main app's `iCloud.com.taption.app` entitlements are
  intentionally dropped. The run store writes to the app's own Documents.
- **No App Group**: `BetaDeviceTestRunStoreIO` writes to `.documentDirectory`
  (this app's own container), so no shared group is needed. Pull targets
  `com.taption.tests` directly (see below).
- **No `NSPhotoLibraryUsageDescription` / mic / Speech strings**: none of the 15
  console-run plans reach Photos, the mic, or Apple Speech at runtime (they use
  staged file media + local Whisper), and the Photos preflight only calls the
  non-prompting `authorizationStatus`. If a future plan reaches one of those
  APIs, copy the matching string from `ios/Taption/Info.plist`.

---

## Verify after install

1. Launch **Taption Tests** on the iPad. The console lists all 15 plans grouped
   (Basics / Editor & NLE / Speech-to-Text / Media & Codec), plus a "Mac lane
   only" section and a "Results (from run store)" section.
2. Tap **Run** on a lightweight plan (e.g. `touch_keyboard_fixture` or
   `basic_features`), or **Run all** in the toolbar. Watch the row show
   "Running…" then a result row appear with a verdict badge
   (PASS / FAIL / ABORTED / **ZERO-EXEC**).
3. Pull the run — note the **`BUNDLE_ID` override** (the pull script defaults to
   `com.taption.app`):

   ```sh
   BUNDLE_ID=com.taption.tests ios/Scripts/pull_taption_tests_runs.sh --latest
   ```

   Expect `run_id=console-<plan>-<UTC> status=ok dir=...` and a `run.json` in
   `ios/Reports/TaptionTests/<run_id>/`. `--list` prints the index; `--all`
   pulls everything. A locked iPad exits `3` (unlock and rerun); a container
   that has never recorded a run exits `0` with `status=empty_store`.

## Remove the old xctrunner (consolidation)

The separate `TaptionUITests-Runner` app on the iPad is the
`com.taption.appUITests` xctrunner. After the console is installed and verified,
delete it from the iPad (long-press → remove, or
`xcrun devicectl device uninstall app --device <id> com.taption.appUITests`).
The `TaptionUITests` **target stays in the project** — the real-touch XCUI suite
still runs on the Mac lane via `Scripts/*xcui*` / `run_*_device_test.sh`; only
the redundant installed app is removed.

**As of KPD-219 this uninstall is automatic.** `Scripts/run_all_taption_tests.sh`
removes the xctrunner at the end of every real-touch run (unless `KEEP_RUNNER=1`),
so the iPad's steady state shows **only "Taption Tests"** with no manual cleanup.
The runner is unavoidable *while* a real-touch test is executing — iOS synthesizes
real touches only through an xctrunner driven by `xcodebuild` on the Mac; no app
can inject touches into another from inside itself — but it no longer lingers.

## Run EVERYTHING in one command (KPD-219)

`Scripts/run_all_taption_tests.sh` is the single entry point that runs **both**
lanes and writes one unified report — so KPD/Dex pick exactly what to run and the
owner never touches the iPad:

```sh
DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh            # both lanes
LANES=console    DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh
LANES=real-touch DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh
KEEP_RUNNER=1    DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh

# Run EXACTLY the tests KPD/Dex want (owner ask "원하는 테스트를 정확하게"):
TESTS=TaptionUITests/PlaybackMotionUITests,TaptionUITests/CutBoundaryDragUITests \
  DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh          # selected real-touch
CONSOLE_AUTORUN=nle_playback LANES=console \
  DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh          # single console plan
```

> Real-touch (LANE A) is always driven by `xcodebuild` on the Mac — iOS does not
> let an app tap its own icon to launch XCUITest, so there is no on-iPad launcher
> for it. The owner never runs anything: KPD/Dex pick tests (whole lane or a
> `TESTS=`/`CONSOLE_AUTORUN=` subset), run this one command, and collect the
> unified log bundle. The console (LANE B) is the part that IS self-contained in
> the installed Taption Tests app.

- **LANE B (console)** launches `com.taption.app` with
  `TAPTION_TEST_CONSOLE_AUTORUN=all` (every BetaDeviceTest plan) plus the
  folder-prompt suppression, waits for the run store to quiesce, and pulls it.
- **LANE A (real-touch)** runs `run_connected_ipad_taption_ui_tests.py
  --lane real-touch` (finger/drag XCUITests), then uninstalls the xctrunner.
- **Unified output** lands in `ios/Reports/AllTaptionTests/<run_id>/`:
  `ALL_TAPTION_TESTS_REPORT.md` + `all-taption-tests-summary.json`, aggregated
  fail-closed by `aggregate_all_taption_tests.py` (an `unknown`/never-ran test
  can never make a lane pass).

Permission stalls are handled without the owner: the host Automation Mode gate
is enabled by `Scripts/enable_xcui_host_automation.sh` and preflighted by the
run script; the app's folder prompt is env-suppressed; and every owner-pain
real-touch test arms `installSystemDialogAllowMonitor()`
(`TaptionUITests/XCUITestSystemDialogHandling.swift`) to tap through any residual
system alert.

---

## Option 1 (host the console inside the main app) — NOW WIRED

Installing a *second* app kept hitting the storage-install rejection (the iPad
rejected three installs in a row near a full volume), so **Option 1 is now
implemented**: the same console is hosted inside the **main `com.taption.app`**
behind the internal channel, so **no second app is installed**. It ships with
the next main-app build — the runner already runs in the main app, and the
console now rides along with it. No pbxproj surgery, no separate Dex install.

How it is wired (all additive, DEBUG-only, internal-channel-gated):

1. `TestConsoleView.swift` moved into the main target (`ios/Taption/test/`), so
   `TestConsoleRootView()` compiles into `com.taption.app`.
2. `EditorSettingsPopupView.swift` adds a **"Test Console"** button in the
   existing internal-settings section (the footer block gated on
   `internalBuildConfiguration != nil`). The button is additionally wrapped in
   `#if DEBUG` and shown only when
   `EditorSettingsPopupView.shouldShowTestConsoleEntry(channel:)` is true
   (`channel == .internalBuild`) — the **same** gate the beta-device-test runner
   (`ContentViewModel.runBetaDeviceTestPlanFromConsole`) uses. Tapping it
   presents `TestConsoleRootView()` as a sheet. Release / non-internal users
   never see it (in a release build the entry is not even compiled, because
   `TestConsoleRootView` is `#if DEBUG`-only).
3. Reaching it: the owner (internal build) opens editor **Settings → Internal →
   Test Console**. (The internal section already requires the admin/secret
   activation that produces `internalBuildConfiguration`.)
4. Because it runs inside `com.taption.app`, its run store is the main app's
   Documents — so pull with the script's **default** bundle id (no `BUNDLE_ID`
   override needed): `ios/Scripts/pull_taption_tests_runs.sh --latest`.

**Option 2 (separate `com.taption.tests` app, the spec above) remains fully
available** for a distinctly-named app: the source in this directory plus the
moved `TestConsoleView.swift` (reached via the synced root, step 3) still build
that target unchanged. Its `@main` in `TaptionTestsApp.swift` stays inert in the
main app (no `TAPTION_TESTS_APP`), so both options coexist in the repo.

---

## Honest coverage

- **Runs in-app (console):** the 15 `BetaDeviceTestPlan` flows, which re-express
  the core logic of the editor / NLE / STT / video-analysis / AV1 paths as
  in-app runner steps writing to the unified run store.
- **Stays Mac lane:** real-touch XCUI flows that need a Mac driving
  `XCUIApplication` (physical trackpad multi-touch/two-finger slice, hardware-
  keyboard timeline/editor audits, playhead-snap drags, L-handle actual-drag
  no-steal proofs, physical video-info/analysis taps). The console lists these
  explicitly under "Mac lane only" and names the `Scripts/` harness for each.
  This is honest coverage, not a claim that the app runs XCUITest inside itself.
