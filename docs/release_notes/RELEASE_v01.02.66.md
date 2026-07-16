# RELEASE v01.02.66

Release app version: `01.02.66`
Document version: `01.02.66-ios`
App build number: `298`

Status: `IPHONE_S_PARTIAL_FAIL` / `DO_NOT_MERGE` / `NOT_UPLOADED`

## Changes

- Retains the phase1 V2/O2/low-zoom candidate and public-API Exit contract.
- Carries the physical-device bundled fixture route proven on iPad.

## Validation

- Connected-iPad S focused suite `7/7 PASS` on `01.02.65 (297)`.
- Connected-iPhone Home Exit `1/1 PASS`; the hosting scene stayed foreground
  without a crash.
- Connected-iPhone loaded-session Exit `FAIL`: the compact Phone footer's
  seven-button transport lane overlapped most of the Exit touch target
  (`Exit x=323...367`, transport x=31...362`). The synthesized tap did not
  close the loaded editor. Evidence:
  `ios/Reports/TestResults/phase1-s-v298-iphone-physical.xcresult`.
- The next physical fix candidate must be `01.02.67 (299)` or later.
- Build/install, automated behavior, manual visual UX, and TestFlight state
  remain separate proof surfaces.
