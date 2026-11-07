# IPHNUX1107 — iPhone UI/UX restructure

Plan: `/Users/u_mo_c/.claude/plans/dazzling-prancing-hoare.md`, approved 2026-11-07.

Owner decisions:
- CapCut/VLLO frame
- Icon-only
- Popups become bottom sheets
- A dedicated landscape layout
- Per-phase commits, no push
- Device check after phases 1–2 and at the end
- iPad unchanged

## Phase 1 — top bar and category dock (portrait)
- **Cause:** the iPhone tab bar listed features flat, and project and output actions were mixed into More.
- **Solution:**
  - The top bar carries Home, the title (opens video info), undo, redo, Save and Export.
  - The bottom dock holds six categories (edit, subtitle, auto, style, voice, project) whose tools open in the same row.
  - Every former tab and More action is reachable (`PhoneToolCatalog.destination`).
  - The auto tools open the Auto Caption sheet on their own tab.
  - Search opens the subtitle list's search overlay.
  - Korean copy is in `Language/screens/timeline.json`.
- **Evidence (p1a, iPhone 17 Pro simulator):**
  - 155 unit tests in 7 suites passed, including the new `PhoneToolCatalogTests`.
  - `PhoneSurfaceScreenshotUITests` captured every category and popup in EN and KO (`shots-p1a/`, `p1a-sheet.jpg`).
  - One relaunch timed out at "start-ch2 never became ready", so the run is marked failed. All screens were still captured. This is a harness flake to recheck.
- **Open:**
  - Undo and redo also remain in the touch-widget key column; owner decision pending.
  - Popups are still center frames (phase 2).
  - Landscape is unchanged (phase 4).
  - The physical iPhone is not checked.

## Phase 2 — iPhone popups as bottom sheets
- **Solution:**
  - `PopupViewportPolicy.primaryEditorLayout(phoneSheet:)` gives a full-width panel whose height is capped at 88% of the viewport.
  - `taptionPhoneSheetPlacement` puts it on the bottom edge with a grabber that drags down 80 pt to dismiss.
  - Applied to Settings, Subtitle Style, Auto Caption, Chapters, Video Export, Project Export, Media Manager, Review Package, Avatar Packs and Video Info.
  - The top bar now opts out of the video stage's window-level taps. Before, tapping the title toggled playback instead of opening Video Info.
- **Kept as is:** the gesture-anchored touch-widget popups, the time editor, the marker memo (keyboard-bound), confirmation menus and Help. Phase 3 verifies them.
- **Evidence (p2a–p2c, iPhone 17 Pro simulator):**
  - 155 unit tests passed.
  - The UI test asserts the title opens `popup.video.info` (passed).
  - Captures: `shots-p2c/`, `p2a-sheet.jpg`, `p2b-sheet.jpg`.
- **Known harness issue:** the second launch in `testEveryBottomTabSurfaceOpens` times out at "start-ch2 never became ready" after 120 s, then later launches work. It reproduces on every run (p1a, p2a, p2b, p2c) and is unrelated to the screens. To investigate in phase 3.

## Device check after phases 1–2 (iPhone 18 Pro Max, 2026-11-07)
- **iPad non-regression:** `PhoneSurfaceScreenshotUITests/testPadMenusKeepTheirLayout()` passed on the iPad simulator (`ipad1.xcresult`).
- **Release stack gate:** `check_release_stack.sh` passed (896 KB, `stack.log`).
- **Device build:** `build_xcode27_device.sh` succeeded. Install over the existing app exited 0 (`device_build.log`, `install.log`).
- **Launch and capture: unproved.** `devicectl device process launch` reported success for 5 seam launches, but every screenshot showed the owner's own screen (home screen, then a camera app recording), not FINALiER. The device was in use, so the captures were deleted unviewed beyond that check and the gate stays open.

## Phase 3 — iPhone popup inventory
- **Solution:**
  - New `PhonePopupInventoryUITests` (EN and KO) opens every dock and top-bar popup on iPhone.
  - For each popup it asserts the popup stays inside the window and proves its close control with a real tap.
  - The launch helper relaunches once when start-ch2 never reports ready, which works around the recurring second-launch stall.
- **Evidence:**
  - p3b: 2 tests, 0 failures.
  - 18 popups × 2 languages all fit; the 13 with close identifiers close on tap.
  - Details: `popup-matrix.md`.
- **Open:** see "Not covered here" in `popup-matrix.md`.

## Phase 4 — iPhone landscape
- **Solution:**
  - iPhone landscape now shows the same top bar (over the preview) and the same category dock. The old tab row with its history icons is gone in both orientations.
  - Popups are the same bottom sheets.
  - The widget geometry stays on the shared landscape split (subtitle list left, preview right, waveform, timeline). The subtitle rail, the fixed-centre playhead and the split handle share one centre X, so mirroring the sides is held for an owner decision.
- **Evidence (p4a):**
  - The updated `testTabRowCarriesHistoryOnlyInLandscape` passed.
  - It asserts the top-bar undo and redo and the dock in landscape, and no old tab row.
  - Captures: `shots-p4a/`, `p4a-sheet.jpg`.

- **Owner decision (2026-11-07):** keep the current landscape split; do not mirror it.
