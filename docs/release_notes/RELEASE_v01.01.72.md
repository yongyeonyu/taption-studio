# RELEASE v01.01.72

Release app version: `01.01.72`
Document version: `01.01.72-ios`
App build number: `204`

## Scope

- Enables the pinned `openai_whisper-medium` runtime download.
- Verifies the exact 20-file, `1,529,654,233`-byte artifact with
  `sha256-directory-v1` checksum
  `63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae`.
- Removes an invalid pre-download proof dependency; connected-device download,
  recognition, and relaunch remain separate behavior gates.

## Validation

- Host artifact revision and checksum: PASS.
- Focused tests and generic iOS build: pending.
- Connected iPad install: PASS.
- Connected iPad download: reached artifact verification, then correctly
  rolled back because the directory checksum path included an unintended
  `/private` alias prefix.
- Recognition/relaunch: not reached; this build is not the validated behavior
  checkpoint.
