# Validation

This repo is a SwiftUI/Xcode iOS app wrapped inside the `ios/` workspace. The
safe validation path is therefore Xcode build/test/snapshot work, not Python or
PyQt validation.

All commands below are written from the repo root.

## Syntax and compile validation

Use these when Swift or Objective-C source changed:

```bash
cd ios && Scripts/build_simulator.sh
```

Before a release-facing commit or after any version bump, verify that Xcode,
`AppVersion.swift`, `AGENTS.md`, the live queue, the latest test snapshot and
release note agree. The audit keeps source/TestFlight, physical install,
device-validated behavior and the retained completed baseline as separate proof
surfaces:

```bash
python3 ios/Scripts/audit_active_release_snapshot.py --repo-root . --require-pass
```

When the simulator run itself is the thing you need to prove, or when duplicate
same-named devices / stale `xcodebuild` sessions have been causing noisy
failures, use the explicit-UDID runner:

```bash
cd ios && Scripts/run_simulator_app.sh
```

Safe direct alternative:

```bash
cd ios && xcodebuild build -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
```

`Scripts/build_simulator.sh`, `Scripts/run_simulator_app.sh`, `Scripts/run_ui_tests.sh`, `Scripts/install_connected_device.sh`, and snapshot/archive helpers now funnel `xcodebuild` through the shared quiet logger. Success paths stay short in the terminal; full raw logs still land under `Reports/Logs/`, and failures tail only the last error-relevant lines.

## Import validation

There is no separate Python import-validation step in this repo. Missing Swift
imports or target wiring problems are normally caught by the simulator build or
test commands above.

If the change touched only docs, this step can be skipped.

## Tests

> [!IMPORTANT]
> - **Simulation Testing Scope**: Perform full functional simulation tests only when explicitly requested by the user.
> - **Incremental Verification**: For ongoing changes, limit verification to unit tests and simulator run tests that specifically cover the modified code or parts directly impacted by it.
> - **Impact Radius Rule**: Treat the default validation radius as `modified owner + directly affected seams` only. Do not expand to broad simulator regression unless the user asks for it.
> - **Dex Task Notification**: Whenever a task is delegated or received from Dex (Codex) via the message packets, immediately record and log the task details in this active conversation to keep the user informed.


Primary safe test paths:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet
```

UI smoke path:

```bash
cd ios && Scripts/run_ui_tests.sh
```

The broad simulator UI runner is opt-in:

```bash
cd ios && Scripts/run_all_simulator_xcui_tests.sh
```

It resolves the requested simulator by exact ID or name/OS, builds once with
`build-for-testing`, installs the built app, grants only the named `photos` and
`microphone` services, then uses `test-without-building`. Set
`PREGRANT_SIMULATOR_PRIVACY=0` only when the permission dialogs themselves are
the behavior under test. This runner remains broad coverage and is not the
default proof for a narrow change.

Checkpoint path that chains fixtures, version check, unit tests, build, UI
tests, snapshot, and morning report:

```bash
cd ios && Scripts/run_progress_checkpoint.sh
```

Use the smallest proving test when working on a narrow slice. Use the checkpoint
runner before a broad handoff or release-facing closeout.

For the current `Taption` iOS repo, this means the default order is:

1. `git diff --check`
2. the smallest focused unit/build proof for the changed owner
3. only the adjacent impact path that is likely to regress because of that change
4. full simulator functional coverage only when the user explicitly requests it

## Real-device validation

Use this only when a connected iPad/iPhone proof is explicitly in scope. The
real-device validation runner is Debug/Beta-only and rejects `CONFIGURATION=Release`.

Basic device validation:

```bash
cd ios && DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh basic
```

Full device validation, including subtitle segment edit operations:

```bash
cd ios && DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh full
```

The runner stages a video plus same-basename SRT, launches with
`TAPTION_BETA_DEVICE_TEST=1`, records `real_device_validation_step` and
`beta_device_test_assertion` JSONL events, captures snapshots when enabled,
copies `Documents/test` back to `Reports/BetaDeviceTest/<run-id>/`, then
terminates the app automatically. The source checklist lives in
[`docs/real_device_testing/README.md`](../real_device_testing/README.md).

## PyQt or offscreen UI validation

Not applicable in the current repo.

No PyQt app entrypoints, Qt build files, or offscreen Qt validation scripts were
found. If a prompt assumes a Python/PyQt desktop app, re-check the repo before
running unrelated validation commands.

## Fixture validation

Before file-open, player, pairing, or snapshot work:

```bash
cd ios && Scripts/check_local_fixtures.sh
```

Fixture source files are configured through `ios/Config/` and reported in
`Reports/LocalFixtures/latest.md`.

## Snapshot validation

When UI changed or when a visual proof is required:

```bash
cd ios && Scripts/capture_simulator_snapshot.sh
```

Snapshots land under `Reports/Snapshots/`. If a session
creates one, it should be shown inline in the final report, not only linked.

## Version validation

When release/version files or app metadata changed:

```bash
cd ios && Scripts/validate_version.sh
```

This checks `Core/Common/AppVersion.swift` against Xcode `MARKETING_VERSION`.

## Docs validation

For docs-only or mixed code/docs tasks, verify the required router docs exist
and that the app workspace still points to them:

```bash
find docs -maxdepth 2 -type f | sort
rg -n "../docs/|repo root .*docs/|docs/" AGENTS.md docs/planning_queue/ACTION_ITEMS.md
cd ios && Scripts/check_agent_harness.sh
```

Also inspect the docs directly:

```bash
sed -n '1,220p' docs/README.md
sed -n '1,220p' docs/workflow_operations/HANDOFF.md
```

## Git diff review

Always review changes before claiming completion:

```bash
git status --short
git diff --stat
git diff
```

When the worktree is already dirty, separate your changes mentally and in the
final report instead of assuming everything in `git status` belongs to the
current task.

## Whitespace check

Use Git's whitespace check:

```bash
git diff --check
```

## Forbidden root-file scan

For docs/infrastructure work, make sure you did not leave stray files at the
repo root:

```bash
find . -maxdepth 1 -type f | sort
git ls-files --others --exclude-standard
```

Expected root files are minimal. New durable docs should live under `docs/`,
not as ad hoc root markdown files.

## Handoff check

Before ending a meaningful session, verify:

- `docs/workflow_operations/HANDOFF.md` reflects the current handoff workflow and latest baseline
- `Reports/Morning/latest.md` is updated when the work was
  more than trivial
- any behavior change also updated the product docs that own it

Useful inspection commands:

```bash
sed -n '1,260p' docs/workflow_operations/HANDOFF.md
sed -n '1,220p' Reports/Morning/latest.md
```

## Minimum validation before claiming completion

For a documentation-only task, the minimum bar is:

- inspect `git status --short`
- inspect `git diff --stat`
- inspect `git diff`
- run `git diff --check`
- confirm the new docs are present under `docs/`
- confirm `docs/README.md` links the read order
- confirm `docs/workflow_operations/HANDOFF.md` is updated
- run `cd ios && Scripts/check_agent_harness.sh` when agent workflow docs changed
- confirm any existing workflow docs you touched still reference the new router correctly

If source code or scripts changed in addition to docs, add the smallest relevant
build/test command from the sections above.
