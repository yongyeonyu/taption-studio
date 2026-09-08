# Taption 00.02.10 (212)

- Release app version: `00.02.10`
- Document version: `00.02.10-ios`
- App build number: `212`
- Request: `REL909A001`, main commit/push and Internal TestFlight upload.
- Candidate source: `edd2230ff049055036e2a9da2a9617de9f7ceb0c`; later documentation-only commits are not app source.
- Development checkpoint, not completion of TMP908P001 or stable public release.

## Changes

- Main Help returns to its reference-topic list without four guide tabs; context-only topics are excluded.
- Trackpad Help opens the four-tab guide. Other context Help popups retain their existing behavior.
- Existing text, theme rendering and recorded UI assets are reused.

## Evidence status

- Final pre-cut Help tests: 26 executed / 26 passed / 0 failed / 0 skipped, exit 0 (`ios/Reports/HLP908R001-routing-r2.xcresult`); includes 24 unit and 2 UI tests for main and trackpad routes.
- Localization/version/documentation checks: PASS. Clean-source serialized Release archive, strict/deep signing and Internal-only IPA export: PASS.
- Upload/processing: PASS; UUID `0050f50d-03dc-44c5-b25b-612e542c7bc9`, `VALID / INTERNAL_ONLY / IN_BETA_TESTING`. Evidence: `ios/Reports/REL909A001/`.
- Internal group `bd60bcb3-e583-4915-b605-6b1deb16712b` already grants all builds and includes 212. API relationship and browser group build row `00.02.10 (212)` / testing: PASS; tester screen shows 1 tester. No access settings were changed.
- Tester installation display still shows 209; 212 TestFlight-client download and physical Help behavior are not proved.
- Full synchronization, overview terminal-frame highlighting, cut candidate/recovery, Help variants and physical performance remain open in temp.md/test.md.
- Device installation and physical Help behavior are not established by archive or TestFlight processing.
