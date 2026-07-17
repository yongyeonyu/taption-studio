# RELEASE v01.03.06

Release app version: `01.03.06`
Document version: `01.03.06-ios`
App build number: `338`

Status: `OWNER_FAST_VERIFY_CANDIDATE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope

- merge: dex/ui-batch2 — owner 17-item UI batch (ui1–ui17) including the
  scissors long-press device fix (ui17), accent theme transform (ui10),
  split-playhead touch-widget scrub (ui15).
- feat(keyboard): input-scene redesign — 2 screens x 4 modes
  (docs/product_behavior/KEYBOARD_INPUT_SCENES.md). Pencil/F2-only editing
  entry, Enter/ESC/soft-return save+exit, hardware-keyboard soft-KB
  suppression (inputView swap + synthetic-lift gating), drag-exits-editing,
  editing-only centering. Also fixes the trackpad drag sluggishness — the
  editing session re-entry storm (152 begin_committed in 25s in the
  2026-07-17 device log) is structurally removed.
- feat(markers): row-flag tap opens memo; memo/YouTube-chapter kind split,
  chapter export filtered to chapter markers.
- Owner verifies UX directly on device this cycle (fast-verify); Dex gate =
  build/install/readback.
