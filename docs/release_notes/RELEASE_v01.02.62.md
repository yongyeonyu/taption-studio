# RELEASE v01.02.62

Release app version: `01.02.62`
Document version: `01.02.62-ios`
App build number: `294`

Status: `PENDING_DEVICE_VALIDATION` / `DO_NOT_MERGE_UNTIL_VALIDATED` / `NOT_UPLOADED`

## Changes

- Retains the phase1 V2/O2 candidate and the unresolved public-API S boundary.
- Adds a default-off per-widget timeline-interaction fence for controlled
  low-zoom A/B validation.
- Resets the subtitle-editor editing-gate reader when media duration or the
  configured detail window changes, preventing a stale cached editability gate.

## Validation

- `git diff --check` and `Scripts/validate_version.sh` PASS.
- Connected-iPad focused `EditorWidgetHostInteractionFencePolicyTests`:
  `6/6 PASS`, failures `0`, skips `0`.
- Installed-app readback: `Taption 01.02.62 (294)` Debug.
- Build/install evidence and low-zoom visual/interaction behavior remain
  separate gates. Flag-on A/B and owner-visible drag feel are OPEN. No
  TestFlight upload is claimed.
