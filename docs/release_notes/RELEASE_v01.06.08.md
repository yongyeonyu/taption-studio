# Taption 01.06.08 (640)

- Release app version: `01.06.08`
- Document version: `01.06.08-ios`
- App build number: `640`

## Fixed subtitle-editor center handoff

- Normal-mode timeline drag keeps the retained subtitle transcript centered in
  the subtitle-editor frame.
- The final drag frame now re-centers the shipping subtitle list explicitly,
  even when the drag ends inside the already-selected subtitle and selection
  identity does not change.
- Intermediate drag frames remain on the retained lightweight surface; the
  final handoff adds no whole-document work to the 240Hz input path.
- `subtitle_editor_scrub_center_handoff_requested` records the final project
  frame, target subtitle and fixed-center contract for device-log validation.

## Validation

- The focused subtitle-editor follow selection passed `31/31`.
- Version validation and the generic iOS build passed.
- Connected-iPad install, launch and installed-app readback passed as
  `01.06.08 (640)`.
- Direct repeated-drag screen-pixel confirmation remains pending; build,
  install and readback are not treated as physical interaction proof.
