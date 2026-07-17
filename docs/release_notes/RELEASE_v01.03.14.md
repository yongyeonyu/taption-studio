# RELEASE v01.03.14

Release app version: `01.03.14`
Document version: `01.03.14-ios`
App build number: `346`

Status: `UI_ALIGNMENT_BATCH3` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (owner UI-alignment batch, implemented on dex/ui-batch-3, KPD-merged)

- Remove the pad top double-reserved blank (safe area already handled by GeometryReader).
- Unify the center vertical divider and the top-panel/waveform horizontal dividers
  to one palette + 2pt via a single `EditorPanelBoundaryLayer`.
- Remove the proportional inset between the Canvas rail and the video stage.
- Widen the subtitle start/end time-tag pair border to the full reserved column
  with symmetric 7pt inset; center the pair.
- Center NLE clip trim arrows within the full waveform clip surface (arrow size
  unchanged) to match subtitle-segment arrows.
- Shrink the video time/frame badge (regular 98×30, compact 82×30), drop the
  bottom-left outer padding.
- Apply the body `appBackground` to the Help header and prev/next rail.
- Align the subtitle-row marker flag to the same 14pt trailing column as the
  overlap warning icon.

Validation (Dex): targeted focused 7/7 PASS, generic iOS build PASS, `diff --check`
PASS. Wide-suite 1 FAIL (`subtitleEditorFollowsActiveSubtitleDuringPlayback…`) is
pre-existing on main and unrelated to these files.
