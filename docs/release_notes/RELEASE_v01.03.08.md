# RELEASE v01.03.08

Release app version: `01.03.08`
Document version: `01.03.08-ios`
App build number: `340`

Status: `OWNER_FEEDBACK_ROUND2` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope — owner 338 test feedback (items 1,3,4,5) over the 339 hotfix

- Palm rejection conservative retune: editing canvases only (timeline
  viewport + landscape editing frames); trackpad/rows/volume/undo/floating
  nav always accept fingers; arming window 5s -> 2s.
- Play button during an editing session saves, exits, keeps the soft
  keyboard, and starts playback in one press (scene gate retired).
- Pencil re-tap now fully exits: save + end session + soft keyboard down.
  Enter/soft-return keep the keyboard for continuous editing.
- (339, included) drag-during-editing keyboard-drop fixed via the edit-exit
  retention hold surviving navigation.
- Clip-boundary delete failure (item 2) under investigation — next delta.
