# KBF1127A01 — floating software-keyboard subtitle toolbar

Request (owner, 2026-11-27, iPad screenshot): make the red-boxed five-button
row (backspace, ←, line break, →, space) a floating widget that snaps
magnetically to its current spot and can be placed freely on screen, including
over the keyboard.

## Cause

`EditorCanvasView+SoftwareKeyboardToolbar.swift` drew the row as an overlay of
the editor canvas at one computed frame above the playback transport. Nothing
could move it, and the canvas sits in the app window, which is drawn under the
software keyboard, so the row could never appear over the keyboard.

## Solution

- `Core/Engine/Policy/SubtitleKeyboardToolbarPlacementPolicy.swift` (new): the
  shipped frame is home. Placement is a unit centre in the overlay's safe
  bounds; every drag input is clamped to the bounds (6 pt inset) and pulled onto
  home within the 44 pt magnet (`WidgetRepositionGesturePolicy.snapDistance`);
  a release near home stores "docked" (no value), so the docked toolbar follows
  home through layout changes.
- `UI/Release/SubtitleKeyboardToolbarOverlay.swift` (new): a pass-through window
  one level above every keyboard/text-effects window (minimum 10,000,001). Only
  the toolbar frame takes touches; it never becomes key, so the text view keeps
  first responder. A one-second hold on any button (the existing reposition
  hold, which also suppresses that button's action) lifts the toolbar; the
  position updates on every drag input and is saved once on release.
- `Core/Common/Utilities/SubtitleKeyboardToolbarPlacementStore.swift` (new):
  per-device `UserDefaults` key `editor.subtitleKeyboardToolbar.placement.v1`;
  never project data.
- `EditorCanvasView+SoftwareKeyboardToolbar.swift`: the canvas now mounts the
  overlay host at home instead of drawing the row itself. While lifted the
  border turns accent with a shadow, and a dashed outline marks home. No
  visible text.
- Copy: accessibility hint `editor.keyboard.toolbar.move_hint`, accessibility
  action `editor.keyboard.toolbar.reset_position`, and Help
  `help.practice.keyboardToolbar.point` now says how to move it and snap it
  back (English + Korean; `build_localization.py write` / `check` pass).
- Docs: `KEYBOARD_INPUT_SCENES.md`, `boundaries/editor-ui.md`, `CODEMAP.md`,
  `docs/planning_queue/test.md` (new iPad box).

## Acceptance criteria

1. Release within 44 pt of home snaps back; farther away is kept and restored.
2. Every drag input moves the frame; inside the magnet it shows at home.
3. It can rest over the software keyboard area.
4. It never leaves the safe bounds (drag, restore, rotation, corrupt value).
5. Placement is a per-device setting that round-trips and clears on dock.
6. The overlay window sits above keyboard windows, passes touches outside the
   toolbar through, and cannot become key.

## Evidence

- Simulator (iPhone, `7BE00E0E-…`, Debug, `dd-sim`, build lock held):
  `run1.sh` → `run1.xcresult`, `run1.log`: **156/156 passed in 10 suites**,
  `** TEST SUCCEEDED **`. Suites: `SubtitleKeyboardToolbarPlacementTests` (6 new
  behavior tests, all six selectors in the log), `SubtitleSoftwareKeyboardToolbarTests`,
  `HelpTourCatalogTests`, `HelpPracticeTutorialTests`,
  `TaptionArchitectureBoundaryTests`, `TaptionEngineImportBoundaryTests`,
  `TaptionRefactoringBoundaryTests`, `EditorInputScenePolicyTests`,
  `EditorTextInputNavigationControllerTests`,
  `EditorAccessibilityIdentifierSeamSourceTests`.
- The new tests reference the new policy, store and overlay window, so without
  this fix they do not compile (fail).
- `python3 ios/Scripts/build_localization.py check`: catalog and generated
  resources match.
- The build included the other session's uncommitted SOLGAP1127 files as they
  were at 08:23–08:36.

## iPad physical run (2026-11-29): FAILED over the keyboard

iPad Pro `00008112-000964980E45401E`, Debug `-O`, host "Taption Tests", worktree
at `0014215b1` plus the new XCUITest
`testPhysicalDeviceKeyboardToolbarFloatsSnapsAndPersists` (uncommitted),
`device.sh <run>`, evidence `device-run1..3/` in worktree `wired/kbf-a5`.

- run1: failed on a wrong identifier in the test (`line_break` for `lineBreak`).
- run2: 1 s hold lifted the toolbar (border lit, dashed home outline), the drag
  moved it, the subtitle text did not change and the keyboard stayed up. Frame
  after release `(258, 770, 307, 57)` inside keyboard `y 581…1021`, but **the
  toolbar is drawn under the keyboard and is not visible** (screenshot
  `kbf-02-over-keyboard`, screen recording). `button.subtitle_keyboard.space`
  is not hittable there. Test failed at that assertion.
- run3 (temporary probe, removed afterwards): a new launch restored the same
  hidden frame, so placement persists; a 1.4 s hold-drag at that spot did not
  move it, so **touches do not reach the hidden toolbar**.

Acceptance criterion 3 fails on device. A user who drops the toolbar over the
keyboard loses it, across relaunches, with no touch way back. Criterion 6's unit
test compares window level numbers only and cannot see this.

Inference (not measured): the iPad composes the system keyboard above every app
window, so raising `windowLevel` cannot put app UI over it.

Not reached: keys around the toolbar, screen-edge clamp, snap back, rotation,
VoiceOver.

Left behind: the "Taption Tests" host keeps the hidden placement (defaults key
`editor.subtitleKeyboardToolbar.placement.v1`). UI tests that use this toolbar
on that host will not find it hittable until the value is cleared. The owner's
FINALiER app was not driven.

## Fix: keep the toolbar above the keyboard (2026-11-29, owner: "네, 고치기")

This replaces acceptance criterion 3: the toolbar can rest anywhere above the
keyboard's top edge, never under it.

- `SubtitleKeyboardToolbarPlacementPolicy` (app adapter): `movableBounds` cuts
  the safe bounds at the keyboard top; `frame` holds a saved placement above it.
  The saved value keeps its meaning against the full bounds and is not
  rewritten, so an already hidden toolbar comes back into view. The package
  policy is unchanged (its doc comment still says the bounds include the
  keyboard).
- `SubtitleKeyboardToolbarOverlay`: drags and the kaomoji panel use the cut
  bounds; the host derives the keyboard top from the canvas keyboard height.
- Move hint (EN/KO), `boundaries/editor-ui.md`, unit test
  `toolbarNeverRestsUnderTheSoftwareKeyboard`, and the XCUITest rewritten for
  the new rule.
- A floating (undocked) iPad keyboard is not handled or tested.

Simulator (`sim.sh fix4`, SPKLAN1128-iPad `E71E995E-…`, `dd-sim`, build lock,
versions from `Package.resolved`): **163 tests in 11 suites passed**, including
the new one; `Package.resolved` unchanged. `fix1` and `fix2` failed to compile
`swift-collections`. `fix3` passed, but on newer dependency versions that Xcode
had written into the worktree's `Package.resolved`; that file was restored and
the pinned `fix4` supersedes it.

iPad `device-run4` (15:16–15:19): built, but the runner failed to start
("Timed out while enabling automation mode", the passcode prompt). No test ran,
so no test ran in that attempt.

iPad `device-run5` (17:19–17:21, same iPad, Debug `-O`, "Taption Tests",
`0014215b1` plus the uncommitted fix, pinned versions):
`testPhysicalDeviceKeyboardToolbarFloatsSnapsAndPersists` **passed, 1 of 1, 0
skipped**. Frames in points, landscape 1366×1024, docked keyboard:

- the placement left hidden by run2 came back in view at `(258, 463.5)`;
- home `(529.5, 369.5)`; a hold-drag onto the keyboard stopped at the same edge
  frame (bottom 520.5) without typing; all five edit buttons hittable, space and
  backspace each acted once, a software key still typed;
- bottom-right drag clamped to `(1053.5, 463.5)`;
- `(122.5, 177.5)` was restored identically after relaunch;
- a drop near home snapped to home exactly. The test host is left docked.

Screenshots `kbf-00`, `kbf-02`, `kbf-04`, `kbf-05` were looked at: the toolbar
is visible above the keyboard in each. The kaomoji button's panel was not
opened.

## Remaining gates

- By hand on iPad (`test.md` 2A, KBF1127A01): rotation, floating keyboard,
  kaomoji panel near the keyboard, VoiceOver hint/action, drag feel. iPhone not
  run on device.
- Committed on branch `wired/kbf-a5` (owner, 2026-11-29); not merged into main.
- Not done (needs the owner's request): version cut, install, upload.
