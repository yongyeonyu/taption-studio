# MRMANI1126 — device-only failure of `missingRequiredManifestReportsExactPath()`

Request (2026-11-26): the owner chose "기기 전용 실패 조사". The failure is
`BatchCaptionQueueStoreTests/missingRequiredManifestReportsExactPath()`. It
passes on the simulator and fails on the iPad (`CAP1126S01` baseline).

## Cause

The device fails with `BatchCaptionQueueError` code 7, which is
`.invalidSnapshot`: Swift numbers the payload case `stageFailed` first. The
error carries no `NSFilePathErrorKey` and no `NSUnderlyingErrorKey`.

`BatchCaptionQueueProjectProofs.capture` builds each entry as
`proofs[try relativeProjectPath(file:directory:)] = try captureProjectFileProof(...)`.
Swift evaluates the subscript key first. `relativeProjectPath` compares
`resolvingSymlinksInPath()` of the folder and of the file:

- An existing folder resolves its symlinks and drops the `/private` prefix, so
  the device's `/private/var/...` becomes `/var/...`.
- A missing file keeps its spelling, `/private/var/...`.

So the prefix check throws a bare `.invalidSnapshot` before
`captureProjectFileProof` can add the required-file path diagnostic. That
diagnostic already handles exactly this missing-leaf case.

The simulator's temporary folder has no symlinked component, so both paths
resolve the same way and the test passes there.

Mac measurement, 2026-11-26, `swift` script:
- `/private/tmp` resolves to `/tmp`;
- `/private/tmp/nope/missing.json` stays as it is;
- `link/sub` resolves to `real/sub`;
- `link/sub/missing.json` stays as it is.

## Solution

`capture` now computes the proof first and names its key afterwards.
`captureProjectFileProof` already turns a missing leaf whose containment
check fails into the checkpoint error that carries `NSFilePathErrorKey` and
`NSUnderlyingErrorKey`. An existing escaping file still throws
`.invalidSnapshot`, and the key spelling is unchanged.
The change is one statement in
`Taption/Core/Release/BatchCaptionQueue/BatchCaptionQueueProjectProofs.swift`.

Behavior test: `BatchCaptionQueueStoreTests/missingRequiredManifestUnderAliasedRootReportsExactPath()`.
It puts the store root behind a symlink, which gives the same split as the
device's `/private/var` on any file system.

## Evidence

- Simulator: iPad Pro 13-inch (M4) on iOS 27.0, run-owned and deleted
  afterwards; `run_sim.sh`, whole `BatchCaptionQueueStoreTests` suite.
  - `without-fix.log` (fix not applied): 31 passed. The new test fails with
    the device signature: no `NSFilePathErrorKey`, no `NSUnderlyingErrorKey`.
  - `with-fix.log`: 32 of 32 passed.
- iPad, run 1 (`device-run1-unavailable.log`, `device-build.log`): the build succeeded on HEAD
  `9584c9a8d` plus the dirty tree. `test-without-building` found no
  destination because devicectl lists the iPad as `unavailable` (locked or
  disconnected). 0 tests ran. This is an unmet precondition, not a verdict.

## Remaining gates

- The iPad run of `missingRequiredManifestReportsExactPath()` and the new
  alias test, after the iPad is unlocked and connected.
- Not committed.

## 2026-12-01 — iPad run (closes the device gate)

- Backup first: `/Volumes/TaptionScratch2/FINBAK1201` (12556 files, 3.08 GB, sizes match, `FINBAK1201.sha256`); models and caches excluded as regenerable.
- `run_device.sh` (Debug -O, `-onlyUsePackageVersionsFromResolvedFile`, installed over FINALiER): build exit 0; `device2.log` — `missingRequiredManifestReportsExactPath()` and `missingRequiredManifestUnderAliasedRootReportsExactPath()` passed on the iPad (2/2).
- Readback after the run: all 12556 backed-up user files still present with the same sizes (2 new files).
- Side effect: the owner's FINALiER slot now holds the Debug test host build; reinstall the TestFlight build before the owner's own hand checks.
