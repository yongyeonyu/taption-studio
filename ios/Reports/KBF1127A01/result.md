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

## Remaining gates

- iPad physical check (`test.md` 2A, KBF1127A01): hold-lift without typing,
  drop over the keyboard with the surrounding keys still typing, edge clamp,
  snap back, rotation/relaunch persistence, VoiceOver hint/action. Simulator or
  unit evidence does not close it. The overlay-above-keyboard window level was
  not observed on screen in this run.
- Not done (needs the owner's request): commit, version cut, install, upload.
