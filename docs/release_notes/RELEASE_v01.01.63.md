# RELEASE v01.01.63

Release date: 2026-07-12
Phase: DEVICE_VALIDATED
Base branch: `codex/photos-project-browser-proof-194`
Immediately previous measurement candidate: `v01.01.62`
Release app version: `01.01.63`
Document version: `01.01.63-ios`
App build number: `195`

## Summary

Accept either a file URL or a Photos local identifier as a ready media source
for the Debug/internal project-browser automation fixture. This unblocks the
real Photos-backed save-and-row-tap proof without changing production behavior.

## Validation

- version validation and generic iOS build: PASS.
- connected-iPad fixture policy tests: `4/4` PASS.
- connected-iPad Photos project-browser XCUITest: `1/1` PASS.
- installed app metadata: `01.01.63 (195)`.
- Photos reopen analyzer: `status=passed`, failures `0`, missing required steps
  `0`, current trace present.
- row touch timing: shell `28ms`, first subtitle paint `35ms`, open complete
  `278ms`, player ready `441ms`.
- visual proof: real project row and opened playable Photos video both inspected.
- evidence: `docs/validation_evidence/photos_project_browser_v01.01.63.md`.
