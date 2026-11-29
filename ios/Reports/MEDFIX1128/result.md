# MEDFIX1128 — FEAT-009 Media Manager open items (relink)

Date 2026-11-29. Worktree branch `claude/priceless-rhodes-69ccb8`. 앱 테스트 미실행
(no app DerivedData by the disk rule); no device, no push.

## Cause

1. `ContentViewModel.probeFinalierMedia` returned nil both for an unreadable
   file and for a readable audio-only file, and `validateReplacement` returns
   early on a nil probe. The open-time Missing Media sheet therefore relinked a
   video record to an audio-only file without any check.
2. `relinkMedia` always wrote `mode: .external`. A managed record (bytes in
   `Media/<id>/`) became external: the project depended on an outside file
   again, and an intact managed copy stayed as orphan bytes no API removes.

## Decision (owner, 2026-11-29, multiple choice)

"안에 다시 복사": a managed record stays managed. Relink runs only when its copy
is missing and copies the replacement into `Media/<id>/`. An intact copy refuses
the relink with a message; existing managed bytes are never overwritten.

## Fix

- `Core/Common/Project/FinalierProjectStore+Media.swift`:
  `FinalierMediaProbe.hasVideoTrack` (default true) and `.noVideoTrack`;
  errors `noVideoTrack`, `managedCopyPresent(UUID)`; `validateReplacement`
  refuses a no-video probe when the record has a picture size (an audio record
  keeps the old behavior); `relinkMedia` refuses an intact managed copy, and for
  a missing one calls `FinalierPackage.addManagedMedia` (verified copy, origin =
  replacement bookmark). A copy made by a relink whose publish fails is removed.
- `Core/Common/Project/FinalierMediaInventory.swift`: the Media Manager
  comparison treats a no-video probe like an unreadable one (warning) and, for a
  video record, shows the store's rejection.
- `UI/Release/ContentViewModel+FinalierMediaRelink.swift`: the probe returns
  `.noVideoTrack` for a readable file with audio tracks and no video track.
- Copy: `finalierMediaRelinkRejectedNoVideoMessage`,
  `finalierMediaRelinkManagedCopyPresentMessage` (en + authored ko) in
  `Language/screens/pkg_b.json`; catalog rebuilt; `build_localization.py check`
  passed.
- Docs: `boundaries/project-storage.md` Relink bullet, `ACTION_ITEMS.md` FEAT-009.

## Tests (not run; run on main after merge)

```
-only-testing:'TaptionTests/FinalierMediaRelinkTests/relinkRefusesAnAudioOnlyFileForAVideoRecordWithoutPublishing()'
-only-testing:'TaptionTests/FinalierMediaRelinkTests/relinkOfAManagedRecordWithAMissingCopyCopiesTheReplacementIntoThePackage()'
-only-testing:'TaptionTests/FinalierMediaRelinkTests/relinkRefusesAManagedRecordWhoseCopyIsStillInsideThePackage()'
```
Regression: the whole `TaptionTests/FinalierMediaRelinkTests` and
`TaptionTests/FinalierMediaManagerTests` suites.

Negative checks (each makes its test fail):
- audio-only: make `probeFinalierMedia` return nil when there is no video track
  (old behavior) or delete the `!probe.hasVideoTrack` branch of
  `validateReplacement`.
- managed missing copy: delete the `if record.mode == .managed { … return }`
  branch in `relinkMedia` (record comes back external).
- managed intact copy: delete the `managedCopyPresent` guard in `relinkMedia`
  (a new generation is published).

Evidence so far: `swiftc -parse` on the five changed Swift files; localization
`write` + `check`. No compile, no test execution.

## Not proved

- Compile and all three tests: not run (manager runs them on main).
- The audio-only test uses a hand-written PCM WAV; AVFoundation's track report
  for it is assumed, not observed.
- A killed process after the managed copy but before publish leaves
  `Media/<id>/<name>`; the next relink with the same file name fails with
  `managedMediaDestinationExists` (generic message). Not cleaned automatically.
- An audio record (no picture size) relinked to an audio-only file still skips
  duration/FPS validation, as before; no fixture covers an audio record.
- On-screen behavior, iPhone, device: not checked.

## Follow-up (owner, 2026-11-29): hide Locate on an intact managed copy

- `FinalierMediaManagerState.swift`: `FinalierMediaManagerItem.canRelink`
  (`mode != .managed || !isResolved`); `FinalierMediaManagerView.swift` shows
  Locate only when it is true. The store refusal stays as the backstop.
- Test (not run):
  `-only-testing:'TaptionTests/FinalierMediaRelinkTests/mediaManagerHidesLocateOnlyWhileTheManagedCopyExists()'`
  Negative check: make `canRelink` return true.
- Evidence: `swiftc -parse` on the three changed files. No compile, no run;
  the hidden button on screen is not observed.

## iPad check route (owner, 2026-11-29)

The owner asked for a direct iPad check and chose (multiple choice, recommended
option) to run it on the manager's device build (`dd-dev-wired`, incremental)
instead of a second 17 GB worktree build (27 GB free on QUEHDR1125).
`FinalierMediaManagerUITests/testMediaManagerListsTheMediaOfAnOpenProject()`
now also asserts that the copied row has no Locate button and keeps a
`media-manager-locate-hidden`/`-shown` screenshot. A rerun with the media
already copied no longer skips; it goes straight to the Locate check.
Negative check: make `canRelink` return true; the UI test fails on
`XCTAssertFalse(locate.exists)`.
