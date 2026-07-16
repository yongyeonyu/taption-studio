# RELEASE v01.02.65

Release app version: `01.02.65`
Document version: `01.02.65-ios`
App build number: `297`

Status: `DEVICE_S_PASS` / `PENDING_MERGE_GATE` / `NOT_UPLOADED`

## Changes

- Retains the phase1 V2/O2/low-zoom candidate and O2 physical-device pass.
- Aligns Home Exit UI coverage with owner option A: the hosting scene remains
  on the app home while secondary scene cleanup uses public API only.
- Uses the bundled sample for physical-device runs of the common UI fixture;
  host-path fail-fast checks remain simulator-only.

## Validation

- `01.02.64 (296)` installed; S unit/home coverage passed `6/6`, while the
  loaded-session UI test stopped before launch on the invalid host-path guard.
- `git diff --check`, `Scripts/validate_version.sh`, and generic iOS build PASS.
- Connected iPad S focused suite: `7/7 PASS`, failures/skips `0/0`
  (`AppExitControllerTests` 5 + Home Exit UI 1 + loaded-session Exit UI 1).
- Physical attachment review confirms Home Exit retains the app home scene
  without terminating or crashing the app.
- Installed-app readback: `Taption 01.02.65 (297)` Debug.
- Build/install, automated behavior, manual visual UX, and TestFlight state
  remain separate proof surfaces. Manual UX and TestFlight upload are not
  claimed.
