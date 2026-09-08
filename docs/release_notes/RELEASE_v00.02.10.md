# Taption 00.02.10 (212)

- Release app version: `00.02.10`
- Document version: `00.02.10-ios`
- App build number: `212`
- Request: `REL909A001`, main commit/push and Internal TestFlight upload.
- Candidate source: commit introducing this version set; exact archive SHA recorded under ios/Reports/REL909A001.
- Development checkpoint, not completion of TMP908P001 or stable public release.

## Changes

- Main Help returns to its reference-topic list without four guide tabs; context-only topics are excluded.
- Trackpad Help opens the four-tab guide. Other context Help popups retain their existing behavior.
- Existing text, theme rendering and recorded UI assets are reused.

## Evidence status

- Final pre-cut Help tests: 26 executed / 26 passed / 0 failed / 0 skipped, exit 0 (`ios/Reports/HLP908R001-routing-r2.xcresult`); includes 24 unit and 2 UI tests for main and trackpad routes.
- Localization check, candidate archive/export, upload/processing and Internal group readback are independently recorded during this cycle.
- Full synchronization, overview terminal-frame highlighting, cut candidate/recovery, Help variants and physical performance remain open in temp.md/test.md.
- Device installation and physical Help behavior are not established by archive or TestFlight processing.
