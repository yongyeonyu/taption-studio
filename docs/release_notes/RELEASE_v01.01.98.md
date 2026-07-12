# RELEASE v01.01.98

Release app version: `01.01.98`
Document version: `01.01.98-ios`
App build number: `230`

## Scope

- Carries the managed AV1 `_enc` cache and active-entry Clear Cache protection.
- Fully isolates the active-entry preservation test by overriding both Cache and Documents roots.

## Validation

- Active-cache preservation and prior cache policy tests: connected-iPad `8/8 PASS` (`ios/Reports/XCResult/optimize-av1-cache-focused-230.xcresult`).
- Real AV1 first-transcode/reopen reuse: inherited `7` assertion PASS from `01.01.96 (228)`.
- Debug generic iOS build: PASS (`ios/Reports/Logs/optimize-av1-cache-debug-230.log`).
- Release generic iOS build: PASS (`ios/Reports/Logs/optimize-av1-cache-release-230.log`).
- Installed metadata `01.01.98 (230)` and final normal-app launch: PASS (`ios/Reports/Logs/optimize-av1-cache-final-launch-230.log`).
