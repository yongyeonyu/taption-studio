# RELEASE v01.02.68

Release app version: `01.02.68`
Document version: `01.02.68-ios`
App build number: `300`

Status: `IPHONE_S_PASS` / `IPAD_MULTISCENE_GATE_OPEN` / `NOT_UPLOADED`

## Changes

- Retains the v299 compact Phone Exit touch-ownership fix.
- Uses the actual device idiom for the Phone-versus-iPad post-Exit assertion,
  independent of portrait or landscape window width.

## Validation

- `git diff --check` and version validation: PASS.
- generic iOS build-for-testing: PASS.
- connected-iPhone loaded-session Exit: `1/1 PASS` in 15.53 seconds.
- installed iPhone readback: `01.02.68 (300)` Debug.
- Result bundle:
  `ios/Reports/TestResults/phase1-s-v300-iphone-exit-physical.xcresult`.
- Actual iPad multiwindow/app-switcher-card behavior remains OPEN.
- Build/install, automated behavior, manual visual UX, and TestFlight state
  remain separate proof surfaces.
