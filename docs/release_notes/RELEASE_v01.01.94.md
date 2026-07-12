# RELEASE v01.01.94

Release app version: `01.01.94`
Document version: `01.01.94-ios`
App build number: `226`

## Scope

- Carries the bounded managed `_enc` cache from `01.01.93 (225)`.
- Fixes the focused cache-test fixture so it creates its temporary source directory before writing source/encoded files.

## Validation

- Connected-iPad focused run: `6/7 PASS`; source mutation exposed cached `URL.resourceValues` metadata, so stale-source invalidation was not accepted. Superseded by `01.01.95 (227)` using fresh `FileManager` attributes.
- Debug/Release generic iOS builds: pending.
- Connected-iPad first-transcode/reopen cache-hit proof: pending.
