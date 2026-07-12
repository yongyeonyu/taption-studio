# Progressive cut application — connected iPad proof

Date: 2026-07-13 KST

Build: `01.01.92 (224)`

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

Device id: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`

## Result

- Connected-device Video Analysis plan: `passed`, failures `0`.
- High-precision run 1: 11 resolved boundaries, 11 applied splits.
- High-precision run 2: 11 resolved boundaries, 11 applied splits.
- In each run, `clip_analysis_boundary_applied_progressively` appeared before `clip_analysis_scan_completed`.
- Every progressive event reported `split_applied=true`.
- `clip_count_after` increased one boundary at a time from `2` through `12`.
- Low-precision control returned `empty_no_cuts` and applied no split.

## Artifacts

- Analysis: `ios/Reports/BetaDeviceTest/20260713T0200KST-progressive-cut-224/video-analysis-device-analysis.json`
- Runtime log: `ios/Reports/BetaDeviceTest/20260713T0200KST-progressive-cut-224/automation-latest.jsonl`
- Progress screenshot: `ios/Reports/BetaDeviceTest/20260713T0200KST-progressive-cut-224/device-test-output/beta-device-test-video_analysis_progress_plus10.png`
- Device focused result: `ios/Reports/XCResult/progressive-cut-video-only-focused-224.xcresult`
- Device focused log: `ios/Reports/Logs/progressive-cut-video-only-focused-device-224.log`
- Debug build: `ios/Reports/Logs/progressive-cut-debug-224.log`
- Release build: `ios/Reports/Logs/progressive-cut-release-224.log`
- Final normal-app launch: `ios/Reports/Logs/progressive-cut-final-launch-224.log`

## Proof-boundary note

The focused result contains three passing product-logic tests and one failed source-structure test. The failed test attempted to open the Mac workspace path from the physical iPad sandbox and therefore does not indicate an app behavior failure. The callback wiring was compiled in Debug and test builds; the actual device automation log independently proves the progressive events and one-by-one clip-count changes.
