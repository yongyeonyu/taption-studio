# Device-tier preview proxy — implementation and connected-iPad proof

Date: 2026-07-13 KST

Build: `01.01.99 (231)`

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

## Policy and focused proof

- Connected-iPad focused result: `14/14 PASS`.
- Covers 720p/540p tier plans, no-proxy high tier/small media, source signature and target-resolution cache identity, stale-source invalidation, LRU bound, Settings usage/Clear Cache, active proxy preservation, local-player resolution-hint removal and console-plan completeness.
- Result: `ios/Reports/XCResult/optimize-preview-proxy-focused-231.xcresult`.

## Real media proof

- Source: HEVC 3840x2160, 10 seconds, 46,412,996 bytes.
- Forced low-tier target: 960x540.
- First open used the original immediately and generated the proxy asynchronously.
- Generation elapsed: approximately `1.70s`; output 960x540 and 2,860,086 bytes.
- Same-source reopen hit the proxy cache with no generation task.
- Selected media URL and NLE clip source remained the original file; presented metadata remained 3840x2160.
- Device plan: four assertions, assertion failures `0`, workflow failures `0`, status `ok`.
- Artifacts: `ios/Reports/BetaDeviceTest/20260713T0253KST-optimize-preview-proxy-231/`.
- Visual snapshot: `ios/Reports/BetaDeviceTest/20260713T0253KST-optimize-preview-proxy-231/device-test-output/beta-device-test-preview_proxy_reused.png`.

## Build and launch

- Debug generic build: `ios/Reports/Logs/optimize-preview-proxy-debug-231.log`.
- Release generic build: `ios/Reports/Logs/optimize-preview-proxy-release-231.log`.
- Final normal-app launch: `ios/Reports/Logs/optimize-preview-proxy-final-launch-231.log`.

## Remaining acceptance boundary

This proves functional routing and current-device safety, not the final
oldest-device performance gain. The runtime optimization section in
`docs/planning_queue/ACTION_ITEMS.md` still requires before/after Instruments
and scrub/open/playback metrics on the oldest supported iPad tier.
