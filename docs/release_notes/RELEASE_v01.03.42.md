# RELEASE v01.03.42

Release app version: `01.03.42`
Document version: `01.03.42-ios`
App build number: `374`

Status: `OWNER_EDITOR_PALETTE_AND_PLAYBACK_BATCH` / `CONNECTED_IPAD_INSTALL_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Expands the editor accent selector to ten complete semantic palettes: four
  dark, four light and two high-contrast choices.
- Routes diamond handles, subtitle and clip boundary arrows, inactive waveform
  colors and clip waveform surfaces through the selected palette.
- Preserves the legacy blue palette as the default and keeps persisted legacy
  theme values migration-safe.
- Coalesces duplicate playback publications while preserving stop-time subtitle
  selection and software-keyboard editing focus.

## Verification

- Localization source/shipped-string parity: PASS.
- Focused palette, handle, playback and editor-focus tests: **28/28 PASS**.
- Generic iOS build: PASS.
- `validate_version.sh`: PASS (`Version OK: 01.03.42`).
