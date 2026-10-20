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
For app UI and runtime testing, use the Device Hub default and fallback procedure
in `taption-device-handoff`. The list above classifies evidence; it does not make
simulator behavior the default before physical testing. Keep focused unit tests,
build checks and the documentation-only exception appropriate to the change.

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
- Reuse identical compiler/index settings for a shared DerivedData lane;
  changing flags between host and test builds can invalidate its build cache.
- Serialize every Xcode build by sourcing `ios/Scripts/build_lock.sh` and
  calling `taption_build_lock_acquire`.
- Never replace the owner-aware lock with a bare `mkdir`.
- Release the lock through the script and clean only DerivedData created by the
  current run.
- Treat build success as compilation/signing proof only.

## Validate on a connected device

When UI/runtime testing is in scope, the standing Device Hub default applies;
do not require the user to request the same test route again. Keep device actions
within the authorized task and use `taption-device-handoff` for the procedure.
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
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt*' \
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
separate simulator or wait for the capture run to end, and keep taking the
build lock for every Xcode build or test.

## Report

Lead with the verdict and list only the evidence that supports it. Include
executed counts and exact artifact paths. State unproved surfaces explicitly.
