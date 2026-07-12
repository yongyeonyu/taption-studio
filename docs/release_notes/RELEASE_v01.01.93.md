# RELEASE v01.01.93

Release app version: `01.01.93`
Document version: `01.01.93-ios`
App build number: `225`

## Scope

- Adds a bounded managed `_enc` cache for successful file-based AV1 to HEVC compatibility transcodes.
- Reuses a cached encode only when source size, modification time, and duration still match.
- Invalidates stale, missing, or empty outputs and caps retained data at three entries / 4 GiB using least-recently-used access time.
- Includes the encoded-media cache in Settings storage usage and Clear Cache reclamation.
- Keeps the legacy unmanaged `_HEVC` sibling copy default OFF and leaves the original media untouched.

## Validation

- Connected-iPad focused run: `4/7 PASS`; the three cache cases stopped in test-fixture setup because their temporary parent directory was not created. This is not counted as product behavior proof and is superseded by `01.01.94 (226)`.
- Debug/Release generic iOS builds: pending.
- Connected-iPad first-transcode/reopen cache-hit proof: pending.
