# RELEASE v01.02.39

Release app version: `01.02.39`
Document version: `01.02.39-ios`
App build number: `271`

## Changes

- Adds DEBUG-only substage timing for the forced-cold timeline cache rebuild.
- Records quantization correction, timeline-row generation, overlap detection,
  both frame indexes and the subtitle index snapshot separately.
- Does not change timeline cache contents, D1 splice behavior, shipping feature
  flags or Release runtime behavior.

## Validation

- Profiled and unprofiled 1,000-subtitle cache builds are fully `Equatable`.
- Focused `TimelineCacheTimingSpliceTests` PASS.
- Generic Release iOS build and `git diff --check` PASS before the device gate.
- Connected-iPad 30-minute / 1,000-subtitle baseline is pending.
