# RELEASE v01.02.91

Release app version: `01.02.91`
Document version: `01.02.91-ios`
App build number: `323`

Status: `SUPERSEDED_DIAGNOSTIC_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Narrowed the physical-iPad crash when opening Settings and selecting Display.
- Splits the Display settings rows into smaller SwiftUI result-builder trees
  and type-erases the newly added Accent Theme picker so Swift's generic
  metadata resolver cannot overflow while constructing the tab.
- Preserves the existing Display controls, order, values, and behavior.
- Adds a focused physical-device regression test for opening the Display
  category and keeping the app alive.
- Adds an environment-gated forced settings category for direct connected-device
  runtime proof when the XCUITest runner is unavailable.
- Superseded by `01.02.92 (324)`: physical-device crash logs showed the remaining
  generic metadata recursion had moved into the duplicated waveform slider row.
- Carries 01.02.89 phase6 theme and launch-mark changes.
