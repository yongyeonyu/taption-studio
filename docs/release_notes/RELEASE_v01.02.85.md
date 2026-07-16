# RELEASE v01.02.85

Release app version: `01.02.85`
Document version: `01.02.85-ios`
App build number: `317`

Status: `CANVAS_ADJUST_AND_MENU_BATCH_CANDIDATE` / `NOT_UPLOADED`

## Changes (owner batch, 9 items)

- Hides the L-shaped video resize handle while the canvas-settings popup is
  open, in both pad-landscape and landscape-editing modes (it rode an overlay
  layer no zIndex could sink below the popup).
- Tapping the Custom aspect preset now enters on-video adjust mode directly.
- Removes the numeric custom-adjust menu section (Scale/X/Y summary + editor);
  Reset survives at the end of the Fit section.
- Fixes the slight view shift after leaving adjust mode: the live preview now
  outlives the exit until the committed settings round-trip through the
  parent, instead of racing them by one frame.
- Faster adjust: subtitle/guide overlays read committed-derived geometry (the
  gesture never changes their inputs), so a 60Hz preview tick no longer
  re-lays styled subtitle text; gesture commits skip the status toast and the
  per-gesture FCPXML autosave schedule; the player view skips redundant
  CATransaction work via an equality guard.
- The video info label shows the project name (falls back to the source
  label); the info popup lists the videos actually used — split pieces of one
  source collapse into a single section with aggregated used duration.
- Hiding the subtitle end time narrows the time column to one cell so the
  text shifts left instead of leaving a dead gap.
- The editor bottom menu's rightmost "Exit" is now a leftmost-first "Home"
  (pad footer; phone menu lists it first). The action already rode the
  durable save-then-home path, so pressing Home auto-saves; the Home screen's
  own app-exit button keeps its "Exit" label.

## Validation

- Static: 15 edited files brace-balanced; deleted-symbol residual references 0;
  source-pinning layout test anchors verified against the new code.
- Tests updated/added: used-video popup expectations + same-source collapse
  case; single-cell time-column width regression; existing two-cell width
  arithmetic byte-identical.
