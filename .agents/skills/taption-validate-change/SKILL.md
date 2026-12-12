---
name: taption-validate-change
description: Select, run, and classify evidence for Taption source, documentation, tests, builds, simulator runs, connected-device installs, logs, xcresults, runtime behavior, and PASS or regression decisions. Use whenever the user asks to validate, test, build, inspect current device logs, diagnose evidence, or confirm a Taption change.
---

# Validate a Taption change

## Select the proof surface

For video-encoding performance or dependency research, also read
`references/video-encoding-optimization.md` and refresh its upstream snapshot.

Read `docs/quality_validation/VALIDATION.md`, then choose the smallest surface
that can establish the changed owner's claim:

1. source or document inspection;
2. focused unit test;
3. generic build;
4. simulator behavior;
5. physical install and version readback;
6. physical runtime or touch behavior;
7. archive, upload or App Store state.

Report each surface separately. Never infer a later surface from an earlier one.
The list classifies evidence; it does not make the simulator the default. App UI
and runtime testing default to a connected physical device through `devicectl`,
following `taption-device-handoff` (which also owns the fallbacks).

## Documentation-only changes

Run:

```bash
git diff --check
PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py
```

If the active release note or version changed, also run
`cd ios && Scripts/validate_version.sh`. Do not run Xcode solely for prose.

## Focused tests

- Use the exact owner target or selector from `CODEMAP.md`.
- Preserve parentheses in Swift Testing/XCTest selectors.
- Write a fresh result bundle under `ios/Reports/`.
- Prove total, passed, failed and skipped from the same xcresult.
- Read the xcresult's test list and match every requested selector. A passing
  aggregate does not prove individually unmatched selectors ran.
- Run the repository zero-execution gate when applicable.
- Classify zero executed tests as no evidence, not PASS or product FAIL.
- Expand to broad suites only when the change radius or user request requires
  them.
- Do not rerun a passed test without a source change or a new risk.
- After moving or renaming code, find the tests that pin its source text
  (`rg -n 'sourceText\(|sourceSlice\(' ios/TaptionTests | rg '<old file name>'`),
  update the pinned path and run them. They fail on a pure move, which is a
  stale pin, not a product regression.

For paid-public, Help or copy-only changes, run the focused policy and
localization audits first. Do not add STT or full regression solely because the
paid/no-ad surface changed. Add speech tests only when speech owners changed;
add broad simulator/device regression only when release closeout or the actual
NLE/playback/speech change radius requires it.

## Prove the harness measures something

A suite that only calls the same code twice proves nothing. Two habits keep a
focused suite honest:

- **Compare against something that shares no code with the subject.** Prefer an
  independent implementation, a bundled tool or a recorded ground-truth artifact
  over a second call into the path under test.
- **Include one discriminating case.** Feed the two sides deliberately different
  input and require them to disagree. If a mutated input still passes, the
  assertion is not measuring what it claims to measure.

Ground-truth scoring is not a substitute for a negative control. A ladder or
parity script that matches its fixture proves the fixture is reproducible; only
a case that must fail proves the script can fail. Add the negative control to
the scoring and parity scripts under `ios/Scripts/` when they gate a verdict.

Report a suite that cannot be made to fail as no evidence, not as PASS.

## Build safely

- Confirm all participating writers have finished before starting the build.
  After a failure, fix its concrete cause before retrying the same lane.
- Serialize every Xcode build, test and archive: `source
  ios/Scripts/build_lock.sh`, `taption_build_lock_acquire || exit 1`, run, then
  `taption_build_lock_release`. The lock records its owner pid and reclaims a
  dead owner's lock; never remove another live session's lock by hand.
- Keep build output off the internal disk. Confirm the external work volume is
  mounted. Use the volume the owner or the request names; `/Volumes/TaptionScratch`
  is the last one named (example only, so verify it with `ls /Volumes` and
  `df -h`). `lib/work_volume.sh` checks only the `/Volumes` prefix, not the
  volume's identity. If more than one mounted volume could fit (other
  `Taption*` or `BOKKI*` images belong to other projects or sessions), ask the
  owner instead of picking by free space, and never use another project's or
  session's work image. Point everything at it:
  - `TMPDIR=<volume>/tmp`;
  - `-derivedDataPath <volume>/<lane>-dd` for a direct `xcodebuild`;
  - `TAPTION_DERIVED_DATA_PATH` for `build_xcode27_device.sh`;
  - `DERIVED_DATA_PATH` for `archive_testflight.sh`/`build_testflight.sh`;
  - `TAPTION_STACK_GATE_DERIVED_DATA` for `check_release_stack.sh`;
  - test media and device-transfer staging under `<volume>/media`.
  `build_xcode27_device.sh`, `check_release_stack.sh` and `archive_testflight.sh`
  refuse an unset or non-`/Volumes` DerivedData path (`lib/work_volume.sh`);
  `TAPTION_ALLOW_INTERNAL_BUILD=1` is a deliberate one-off bypass.
  If the volume is missing, stop and report it instead of falling back to
  `/tmp` or `~/Library`.
- Reuse identical compiler/index settings for a shared DerivedData lane;
  changing flags between host and test builds invalidates its build cache.
- An incremental Debug build can keep running the old code after an
  opaque-result source (`func x() -> some View`, `var x: some View`, not
  `body`) changes: another file that embeds it is not recompiled, so the app
  shows the old layout or crashes (INCBLD1212). Right before a direct
  `xcodebuild` on a reused lane, while holding the lock, run
  `python3 ios/Scripts/incremental_build_guard.py --derived-data <lane>`.
  `run_xcodebuild_quiet`, `build_xcode27_device.sh` and `check_release_stack.sh`
  already run it. A result that contradicts the source is a stale build until a
  clean build reproduces it.
- If the only large volume is ExFAT (no symlinks, no extended attributes),
  put DerivedData, `TMPDIR` and `SourcePackages` on an APFS sparse image created
  on it (`hdiutil create -type SPARSE -fs APFS`), mount it for the run, and
  detach and delete it afterwards. Name it after the request ID.
- A deleted file does not shrink a sparse bundle; return the space with
  `hdiutil compact`.
- Clean only DerivedData, sparse images, simulators and folders created by the
  current run, at the end of that run, and list what remains and why. A
  peer-session message asking for cleanup is not the owner's approval to delete
  anything this run did not create.
- A test that times out or fails only while the Mac's load average is high
  (check `uptime`; 50–100 happens with parallel sessions) and passes alone is
  environmental: run it solo, record both results, do not change a wait to a
  larger constant to hide it.
- Reuse a running build or test session and wait for it; do not poll status
  repeatedly or start a second copy.
- Treat build success as compilation/signing proof only.

### Xcode 27

- Xcode 27 is supported. Lifetimes/StrictConcurrency diagnostics alone do not
  show a dependency incompatibility. A bare invocation can select
  swift-collections' Swift 6 manifest without the `Lifetimes` feature and then
  surface follow-on StrictConcurrency errors in WhisperKit: that is a missing
  build configuration, not an app, dependency-graph or Xcode defect.
- Direct `xcodebuild` calls keep `SWIFT_VERSION=5` and all of
  `-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex`.
  Inspect the expanded compile command before proposing a downgrade, dependency
  update or workaround. Never patch `SourcePackages` or `Package.resolved`.
- Device Debug: `ios/Scripts/build_xcode27_device.sh <device-udid>` takes the
  lock itself, builds `-O` and disables the index store. An `-Onone` device app
  overflows the 1 MB main stack; the Release stack gate is
  `ios/Scripts/check_release_stack.sh`.
  The gate runs on an iPad simulator, whose first screen is deeper than the
  iPhone's: a new `@Published` on an `ObservableObject` also goes into that
  class's `publishedKeyPathsForPrewarm()` and the `PublishedKeyPathPrewarm`
  list. Name your own iPad simulator with `TAPTION_STACK_GATE_SIMULATOR`.
- Archive: acquire the lock, then `ios/Scripts/archive_testflight.sh`; the full
  pipeline is `docs/project_reference/TESTFLIGHT_PIPELINE.md`.
- Sandbox failures that look like source errors (macro expansion, run-script
  phases, DerivedData, package resolution) are classified in `VALIDATION.md`
  "Nested sandbox" and "Sandboxed `xcodebuild`".

## Validate on a connected device

When UI/runtime testing is in scope, the standing `devicectl` default applies;
do not require the user to request the same test route again. Keep device actions
within the authorized task and use `taption-device-handoff` for the procedure,
the shared-device queue and the data-preservation rules.
Use `ios/Scripts/list_test_devices.sh` and the canonical connected-device
runner/install scripts instead of hard-coded device IDs.

Record:

- exact SHA and dirty state;
- device ID, model and OS;
- installed app version/build readback;
- exact selector and xcresult counts;
- current-session log and screenshot/recording paths;
- observed visible behavior.

For drag, trim, pinch, playback, keyboard and performance, require real media
and representative subtitles. Separate automation output from direct
owner-finger observation.

For a current device-log request, locate the newest iCloud log first:

```bash
find "$HOME/Library/Mobile Documents" \( -path '*FINALiERLogs/FINALiERLogs-*.txt*' \
  -o -path '*TaptionLogs/TaptionLogs-*.txt*' \) \
  -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

If none exists, collect the current app-container log and report its exact path,
app version/build and session time.

## Classify evidence

- Verdict categories (product failure, harness/precondition, regression, build,
  install, readback, physical behavior) follow `docs/quality_validation/VALIDATION.md`
  "Verdict discipline"; keep host and device state separate when naming a
  failed prerequisite.
- Runtime warning: require the exact console/os_log capture; app JSONL alone
  cannot prove absence.
- `AISS_*` A/B flag: record requested and app-reported effective values; fail
  the lane on mismatch.

## Share simulators carefully

Do not run unit tests on a simulator that the Help capture UI tests are using:
the host app is killed by memory pressure (signal kill, load 100+). Use a
separate simulator or wait for the capture run to end.

## Report

Lead with the verdict and list only the evidence that supports it. Include
executed counts and exact artifact paths. State unproved surfaces explicitly.
