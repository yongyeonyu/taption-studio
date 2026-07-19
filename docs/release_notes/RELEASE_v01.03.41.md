# RELEASE v01.03.41

Release app version: `01.03.41`
Document version: `01.03.41-ios`
App build number: `373`

Status: `OWNER_EDITOR_BATCH` / `CONNECTED_IPAD_INSTALL_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Removes retired ad, entitlement and public upsell routes while preserving the
  paid-upfront, no-ads product contract.
- Reduces playback-boundary work with indexed clip lookup, coalesced visual
  publication and stop-time selection synchronization.
- Keeps subtitle-segment taps, trackpad scrubs and previous/next subtitle
  navigation synchronized with the active editing caret.
- Preserves explicit line breaks in subtitle segment presentation and adds the
  owner-requested Cancel action to the subtitle split popup.
- Consolidates software-keyboard focus ownership and expands lifecycle
  diagnostics around pencil entry, playback, scrolling and responder changes.
- Removes the visible center seam from Home and normal mode without changing
  the shared 50-percent handle and playhead alignment contract.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.41`).
- Focused owner chrome contract: **1/1 PASS**.
- Version checkpoint test: **1/1 PASS**.
- Generic iOS build: PASS.
- Connected-iPad device build/install/launch: PASS.
- Installed metadata readback: `com.taption.app 01.03.41 (373)` PASS.
