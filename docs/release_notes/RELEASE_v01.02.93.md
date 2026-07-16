# RELEASE v01.02.93

Release app version: `01.02.93`
Document version: `01.02.93-ios`
App build number: `325`

Status: `EDITOR_UI_AND_PROJECT_SAVE_BATCH` / `NOT_UPLOADED`

## Changes

- Removes the unsupported Android project and keeps Taption iOS-only.
- Makes the visible Save action persist the current video project while
  coalescing repeated taps and presenting save progress/result feedback.
- Restores subtitle-editor row selection and playback synchronization at
  read-only timeline zoom without entering text editing.
- Assigns boundary markers to one subtitle row with half-open frame ownership,
  matching the ruler's single-marker source of truth.
- Centers detailed waveforms vertically within clip segments.
- Gives subtitle segments symmetric top/bottom spacing and keeps their text
  inside the boundary-arrow safe area.
- Centers the iPad main-menu text by proportional layout and pins the upper
  editor divider and Canvas controls closer to the top boundary.

## Validation

- `git diff --check`: PASS
- `Scripts/validate_version.sh`: PASS (`01.02.93`)
- Focused UI/layout/save/marker tests: PASS
- Generic iOS build: PASS
- Connected iPad install/readback: pending after source commit
