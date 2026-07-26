# Taption 01.05.30 (562)

- Release app version: `01.05.30`
- Document version: `01.05.30-ios`
- App build number: `562`

## Project folder interchange

- `Export Project` now includes a native Taption-project route. The current
  editor state is saved first, validated, and copied into an immutable folder
  snapshot containing the project FCPXML and its generated asset tree before
  Files presents the destination picker.
- `Import Project` now accepts a selected folder and resolves exactly one
  native Taption, Final Cut FCPXML, or LumaFusion project through an explicit
  route. Empty folders show `Project is empty.`; ambiguous, malformed, and
  unsupported folders fail before replacing the current editor document.
- Native project imports validate the complete manifest and hashes before
  copying. Name collisions restem the project folder, project file, asset
  directory, canonical subtitle/backup filenames, and manifest references as
  one coherent managed project.
- Third-party Final Cut and LumaFusion inputs open as imported editing sessions
  instead of becoming writable references to the selected source project.
- Project export/import labels, actions, options, statuses, and errors use the
  project language catalog with complete English and Korean entries.

## Validation carried into this candidate

- On the connected iPad Pro 12.9-inch (6th generation), the retained
  30-minute/1,000-cue speaker-recognition fixture completed in 49.16 seconds.
  It produced speaker IDs `00,01`, kept all 1,000 subtitles, and preserved the
  exact 0.0–1799.7 second timing envelope and editable text. The clustering
  processed 3,608 analysis windows, accepted two speakers at score 0.278
  against the 0.18 gate, and committed one undo step.
- Focused simulator coverage verifies two-speaker separation, background-music
  rejection, settings gating, timing-neutral attribution, project sidecar
  restoration, and project-first learned voice profiles.
- Subtitle-editor rows retain the long-press body drag-and-drop reorder path,
  including timing-preserving reorder, one-step undo, and save integration.
