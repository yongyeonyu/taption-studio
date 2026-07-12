# RELEASE v01.01.99

Release app version: `01.01.99`
Document version: `01.01.99-ios`
App build number: `231`

## Scope

- Replaces the ineffective local-file `preferredMaximumResolution` hint with real generated preview media.
- Generates 720p proxies for medium resource tier and 540p proxies for low tier after the first direct open; high tier remains direct-original by default.
- Reuses a source-signature and target-resolution keyed bounded proxy cache on later opens.
- Keeps the original URL and full-resolution asset as metadata, waveform, NLE/project and export ownership while using the proxy only for editor playback.
- Includes proxy bytes in Settings usage/Clear Cache and preserves the currently active proxy entry during cache clearing.
- Adds a dedicated connected-device `preview_proxy` plan.

## Validation

- Focused proxy policy/cache/player/cache-clear/console tests: connected-iPad `14/14 PASS` (`ios/Reports/XCResult/optimize-preview-proxy-focused-231.xcresult`).
- Real 4K HEVC device plan: `4/4` assertions PASS, failures `0`. Generated 960x540 / 2.86MB proxy in `1.70s`; reopen reused it with no generation task while selected URL, timeline source and 3840x2160 metadata stayed original.
- Debug generic iOS build: PASS (`ios/Reports/Logs/optimize-preview-proxy-debug-231.log`).
- Release generic iOS build: PASS (`ios/Reports/Logs/optimize-preview-proxy-release-231.log`).
- Installed metadata `01.01.99 (231)` and final normal-app launch: PASS (`ios/Reports/Logs/optimize-preview-proxy-final-launch-231.log`).
- Evidence: `docs/validation_evidence/optimize_preview_proxy_20260713.md`.
