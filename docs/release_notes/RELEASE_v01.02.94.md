# RELEASE v01.02.94

Release app version: `01.02.94`
Document version: `01.02.94-ios`
App build number: `326`

Status: `PROJECT_SAVE_AND_EDITOR_TOP_RAIL_DEVICE_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Saves the complete native project package from the visible Save action:
  FCPXML, canonical SRT, Taption project state, and the validated asset manifest.
- Commits pending subtitle text edits before saving so the latest typed text is
  included even while the editor debounce is active.
- Shows Save in red only while the project is dirty and restores white after a
  successful save resets the persistence baseline.
- Places the subtitle search/close controls and video Canvas/Adjust/source/close
  controls in the top safe-area rail.

## Validation

- `git diff --check`: PASS
- `Scripts/validate_version.sh`: PASS (`01.02.94`)
- Focused project-save/assets/dirty-state tests: PASS
- Focused editor top-rail layout/UI tests: PASS
- Generic iOS build: PASS
- Connected iPad build/install/launch: PASS
- Connected iPad readback: `01.02.94 (326)` PASS
