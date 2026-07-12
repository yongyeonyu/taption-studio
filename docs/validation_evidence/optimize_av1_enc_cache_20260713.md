# Managed AV1 `_enc` cache — implementation and connected-iPad proof

Date: 2026-07-13 KST

Validated build: `01.01.98 (230)`; real transcode/reopen run executed on `01.01.96 (228)`

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

## Policy proof

- Connected-iPad focused cache tests: `8/8 PASS`.
- Covers successful store/hit, file size or modification invalidation, duration invalidation, LRU entry bound, Settings usage/Clear Cache inclusion, active `_enc` preservation during Clear Cache, and legacy unmanaged `_HEVC` default-OFF behavior.
- Result: `ios/Reports/XCResult/optimize-av1-cache-focused-230.xcresult`.

## Real media proof

- Source: 4K AV1, 10 seconds, 8.6 MiB.
- First open: cache miss, prompt shown, compatibility transcode completed in `13.2467s`.
- Output codec: `hvc1`; managed output: `taption-large-4k-av1-10s_enc.mp4`.
- Same-source reopen: cache hit, prompt absent, second transcode absent, same `_enc` selected, output still existed.
- Device plan: 7 assertions, failures `0`, workflow failures `0`, status `ok`.
- Artifacts: `ios/Reports/BetaDeviceTest/20260713T0222KST-optimize-av1-cache-228/`.

## Build and launch

- Debug generic build: `ios/Reports/Logs/optimize-av1-cache-debug-230.log`.
- Release generic build: `ios/Reports/Logs/optimize-av1-cache-release-230.log`.
- Device install/build/launch: `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`, `ios/Reports/Logs/device-launch.log`.
- Final normal-app launch: `ios/Reports/Logs/optimize-av1-cache-final-launch-230.log`.
