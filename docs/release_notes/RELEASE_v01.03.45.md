# RELEASE v01.03.45

Release app version: `01.03.45`
Document version: `01.03.45-ios`
App build number: `377`

Status: `OWNER_EDITOR_UI_AND_PROJECT_THUMBNAIL_REFINEMENT` / `CONNECTED_IPAD_INSTALL_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Shows each project card's last-edited video frame for both file-backed and
  Photos-library media, including projects moved between app containers.
- Keeps subtitle-editor text leading-aligned in editing mode, preserves one
  visible leading pixel around selected-row chrome and brings paired timestamp
  cells three percent closer.
- Retains the edit-mode touch-widget layout contract: the control surface owns
  the full lane, the divider is hidden, zoom and special controls share the same
  width, and the special-control top and bottom margins match.
- Removes verified unused editor, timeline, speech and transport helpers without
  changing their active behavior.

## Verification

- Connected-iPad focused editor UI and project-browser tests: **36/36 PASS**.
- Generic iOS build: PASS.
- Connected-iPad device build: PASS.
- `validate_version.sh`: PASS (`Version OK: 01.03.45`).
