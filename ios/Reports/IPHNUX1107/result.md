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
