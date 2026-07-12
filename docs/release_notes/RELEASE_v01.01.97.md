# RELEASE v01.01.97

Release app version: `01.01.97`
Document version: `01.01.97-ios`
App build number: `229`

## Scope

- Carries the validated managed AV1 `_enc` cache and real same-source reuse proof from `01.01.96 (228)`.
- Clear Cache now preserves the currently selected `_enc` entry so active editing/playback does not lose its backing media, while reclaiming every other encoded-media entry.

## Validation

- Connected-iPad focused run: `7/8 PASS`; the new preservation test did not override its Documents directory, so unrelated test-container files were included in reclaimed-byte accounting. Product policy assertions remained green; superseded by isolated fixture `01.01.98 (230)`.
- Real AV1 first-transcode/reopen reuse: inherited `7` assertion PASS from `01.01.96 (228)`.
- Debug/Release generic iOS builds and installed launch: pending.
