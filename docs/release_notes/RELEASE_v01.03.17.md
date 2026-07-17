# RELEASE v01.03.17

Release app version: `01.03.17`
Document version: `01.03.17-ios`
App build number: `349`

Status: `RECENT_NAME_AND_TIMESTAMP_FIT` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (owner 349 device-feedback — KPD UI fixes)

- fix(recents): Recent Projects now shows the PROJECT name, not the raw video/SRT
  file name — `subtitleAutosaveSourceDisplayName` strips the extension
  ("MyClip.mp4" -> "MyClip"), matching managed projects.
- fix(subtitle-row): the start/end timestamp text was truncating to "…"; render
  it at (editor text size - 2) at the glyph only (cell width still derives from
  the full size) so the times fit.

Keyboard items (caret-at-end on stop / hide-key sometimes swallowed) are
root-caused from the owner's device log and handed to Dex (owns the keyboard
state machine) for implementation + device sweep; will land as a later version.
