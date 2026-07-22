# Taption 01.04.02 (434)

- Release app version: `01.04.02`
- Document version: `01.04.02-ios`
- App build number: `434`
- Bundle identifier: `com.taption.app`

## Changes

- Timeline navigation now has one window-level gesture owner, so pan and pinch
  can begin on the ruler, NLE clip lane, or subtitle segment lane without child
  hit testing swallowing navigation.
- Existing one-finger editing gestures continue through simultaneous recognition.
- Pure single-source project open asynchronously preloads long-file metadata,
  then creates the player on the main actor only for the still-current project
  generation. The timeline shell and in-memory frame indexes appear first;
  waveform loading remains independent.
- Added focused ownership checks and physical UI automation covering ruler,
  clip-lane, and subtitle-lane pinch/pan starts.

## Validation

- `Scripts/validate_version.sh`: PASS
- connected-iPad focused tests: `9/9 PASS`
- generic iOS build: PASS
- connected iPad build/install/launch/readback: PASS, `01.04.02 (434)`
- three-surface UI automation: runner blocked before test execution because
  iPad automation mode timed out twice; owner real-touch behavior remains OPEN
