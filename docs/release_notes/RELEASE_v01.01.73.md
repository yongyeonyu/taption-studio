# RELEASE v01.01.73

Release app version: `01.01.73`
Document version: `01.01.73-ios`
App build number: `205`

## Scope

- Carries the pinned Medium artifact bootstrap from `01.01.72 (204)`.
- Normalizes `/var` and `/private/var` aliases before hashing model-relative
  paths, keeping `sha256-directory-v1` stable across host and iPad containers.
- Logs expected and actual checksum and byte count on any remaining integrity
  mismatch.

## Validation

- Focused Medium gate tests compiled; the synthetic path-normalization test
  exposed that `resolvingSymlinksInPath()` alone does not normalize a
  nonexistent `/var/mobile` fixture.
- Generic iOS build: pending.
- Connected iPad download/recognition/relaunch: not run for this checkpoint.
