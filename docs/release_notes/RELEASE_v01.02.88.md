# RELEASE v01.02.88

Release app version: `01.02.88`
Document version: `01.02.88-ios`
App build number: `320`

Status: `LOD_AND_SPLASH_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Merges the low-zoom LOD session's first stage: a stable render window plus
  an Equatable static clip-box layer, so pan/scrub ticks at overview zoom stop
  rebuilding the full-content-width clip Canvas (input-jank recovery while
  blocks stay visible at every zoom).
- Launch splash: the lockup sits 10% of the screen height above center, and
  the wordmark uses iOS-bundled Avenir Next Demi Bold.
- Carries 01.02.87's marker undo, Rename focus-steal guard, and Swift 6
  isolation fix.
