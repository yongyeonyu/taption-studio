# MEDMGR1104 — FEAT-009 Media Manager (iPad/iPhone, simulator proof)

Date 2026-11-04. Not committed; owner reviews and commits. No device touched.

## Cause

Recovery routes existed only as the open-time Missing Media sheet
(`finalierMediaRelinkRequest`): after "Later" nothing brought relink or
Consolidate back, relink accepted a differing file with only a post-hoc
warning, Consolidate had no cancel control or task handle, no unused-media
detection existed, and cache size lived only in Settings.

## Solution

- `UI/Release/Features/FinalierMedia/FinalierMediaManagerState.swift`,
  `FinalierMediaManagerCoordinator.swift`, `FinalierMediaManagerView.swift`,
  `FinalierMediaManagerStrings.swift`: popup state machine, intents and view.
  Project menu row `button.project_menu.media_manager` posts
  `.taptionPresentFinalierMediaManager`; `ContentView` mounts
  `FinalierMediaManagerOverlayView` (observes the coordinator, model-driven like
  `projectExportPopupOverlay`). Nothing was added to `EditorCanvasView`'s stored
  properties (main-thread stack budget); the only VM additions are one `let`
  coordinator and the narrow adapter `ContentViewModel+FinalierMediaManager.swift`
  (probe, reopen hook, log).
- List: filename, Linked/Missing, Linked file/Inside project, size, frames + fps,
  geometry, On timeline/Not on timeline (deleted-but-kept clips count as uses).
- Relink at any time: `FinalierMediaRelinkComparison`
  (`Core/Common/Project/FinalierMediaInventory.swift`) shows file name, frames,
  rational FPS, geometry and fingerprint side by side. Duration/FPS mismatch is
  rejected by the unchanged `validateReplacement`; any other difference, or a
  nil probe (audio-only), requires "Reconnect Anyway". Store path
  `relinkMedia` reused.
- Copy into project: `consolidateMedia` on a detached task whose handle the
  popup cancels; per-file progress bar; cancel publishes nothing.
- Unused media: `FinalierMediaInventory.unusedRecords`; removal needs explicit
  confirmation and goes through new
  `FinalierProjectStore.removeUnreferencedMediaRecords` (external records only,
  refuses referenced or managed records before publishing; never touches disk).
- Cache: shows `temporaryWorkspaceUsage` and reuses `clearTemporaryWorkspace`.
- The popup opts out of the video stage's window-level tap owner with the
  existing `VideoSurfaceControlExclusion` (first UI run showed taps on the card
  reaching the video underneath).
- Copy: 42 keys in `Language/screens/pkg_b.json` (en + ko), catalog rebuilt.
- Docs: `CODEMAP.md` project row, `boundaries/project-storage.md`,
  `ACTION_ITEMS.md` FEAT-009.

## Acceptance criteria and evidence

| Criterion | Proof |
|---|---|
| Unused detection is pure and ignores nothing a clip references | `unusedDetectionFlagsOnlyRecordsNoClipReferences()` — `unit-1.xcresult` |
| Wrong length/FPS rejected; name/geometry/content/nil-probe need confirmation | `comparisonRejectsAWrongLengthWithoutWarnings()`, `comparisonNeedsConfirmationForEveryNonFatalDifference()` — `unit-1.xcresult` |
| Cancelled copy leaves catalog, generation and original unchanged | `cancelledCopyLeavesCatalogAndOriginalUnchanged()` — `unit-1.xcresult` |
| Removal never deletes a source file; referenced/managed refused | `removalDropsOnlyTheReferenceAndNeverTheSourceFile()` — `unit-1.xcresult` |
| Existing relink behavior unchanged | `FinalierMediaRelinkTests` 3/3 — `unit-1.xcresult` |
| Popup opens from the Project menu on iPad simulator and closes from its own control | `FinalierMediaManagerUITests/testMediaManagerOpensFromProjectMenuAndCloses()` — `ui-1.xcresult` (see below) |
| Copy catalog complete | `build_localization.py write` + `check` passed |

`unit-1.xcresult`: 8 tests, 8 passed, 0 failed (`TaptionTests/FinalierMediaManagerTests` 5,
`TaptionTests/FinalierMediaRelinkTests` 3), all selectors present in the bundle.

`ui-1.xcresult`: 1 test, 1 passed, 0 failed, selector
`FinalierMediaManagerUITests/testMediaManagerOpensFromProjectMenuAndCloses()` present; app log
`ui-automation.jsonl` shows `finalier_media_manager_presented` then `finalier_media_manager_dismissed`.
Screenshot `media-manager-open-ipad-sim.png` reviewed: card with title, empty-state copy, cache row,
Copy into Project / Clear Temporary Files / Close and the close control, over the editor.
Two earlier UI runs failed (close tap reached the video stage under the popup) before the
`VideoSurfaceControlExclusion` fix; their xcresults were deleted.

## Not proved / open

- No `.finalier` project is loaded by the UI fixture, so the simulator screenshot
  shows the popup's empty state plus cache row; the populated list, relink
  confirmation, copy progress/cancel and removal UI are proved by unit tests of
  the state/store, not by on-screen interaction.
- Managed-blob removal: listed, not removable (no package API; format frozen).
- Proxy copy as a user action, Photos relink, external SSD, physical device:
  not done.
- Copy progress is per file (package API has no byte progress).
- Audio-only probe: the open-time relink sheet still accepts a nil probe
  unvalidated (unchanged); only the Media Manager asks for confirmation.
- Relinking a managed record still rewrites it as external (existing store
  behavior, unchanged).
- Not run on iPhone simulator; not run on device.


## Review after the first pass (2026-11-04)

The earlier evidence only showed the empty state. Running a real `.finalier` project found three defects, all fixed:

1. **Data loss.** Every change reopens the project from its package, and the manager is now reachable at any time, so
   edits still in memory would have been lost. `saveBeforeChange` saves first; a failed save changes nothing.
2. **Wrong package.** Saving a project opened from outside the library creates a new package. The change now follows the
   project there. A change aimed at one record stops and asks the user to retry, since ids can change.
3. **iPhone.** The card had a fixed 680 pt width and overflowed the screen, and the phone menu had no row. Both fixed.

Also: the status label is now Available, because Linked contradicted Inside project.

## Final evidence

- iPad 11 simulator, fresh install, `final-ipad.xcresult`: 18 of 18. `FinalierMediaManagerTests` 8,
  `FinalierMediaRelinkTests` 3, `TaptionArchitectureBoundaryTests` 5, `FinalierMediaManagerUITests` 2.
- iPhone 17 Pro simulator, `list-iphone.xcresult`: list and copy test, 1 of 1. Screenshot seen after the copy.
- Screenshots seen: list and copied row on iPad, and on iPhone.
- The Available label and the test's skip guard landed after these runs: copy and test-only.

## Still not proved

- A real unsaved edit surviving a copy on screen: covered by the save-first ordering test only.
- Undo history after the reopen: a reopen resets the session, so undo across a media change is not expected to work.
- Comparison sheet, copy cancel and removal on screen: unit tests of state and store only.
- Photos relink, external SSD, physical device.
