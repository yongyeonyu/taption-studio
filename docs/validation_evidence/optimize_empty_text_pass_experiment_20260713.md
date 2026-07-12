# Empty text-layout fast-path experiment and non-promotion

Date: 2026-07-13 KST

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

Final installed build: `01.02.03 (235)`

## Measured hypothesis

The 180-second / 320-subtitle fit-zoom playback trace on build 231 rebuilt the
text-layout pass even though all sampled text measurement counts were zero. The
experiment skips the detailed signature and payload build while no subtitle text
is renderable, but keeps the existing path whenever text is visible or being edited.

## Same-binary A/B on build 233

| Pair | Fast path | Text-layout hits | Text-layout misses | CPU p95 | Frame drops |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | OFF | 36 | 25 | 101.2% | 0 |
| 1 | ON | 64 | 1 | 100.8% | 0 |
| 2 | OFF | 37 | 25 | 99.5% | 0 |
| 2 | ON | 61 | 1 | 100.4% | 0 |

CPU p95 median was `100.35%` OFF and `100.60%` ON. The cache-work reduction is
real, but the required whole-process CPU improvement was not measured, so the
experiment is not promoted and remains default OFF.

Artifacts:

- `ios/Reports/BetaDeviceTest/20260713T-optimize-empty-text-ab-off-233/`
- `ios/Reports/BetaDeviceTest/20260713T-optimize-empty-text-ab-on-233/`
- `ios/Reports/BetaDeviceTest/20260713T-optimize-empty-text-ab2-off-233/`
- `ios/Reports/BetaDeviceTest/20260713T-optimize-empty-text-ab2-on-233/`

## Restored default-off checkpoint

- Connected-iPad focused tests: `75/75 PASS`.
- Result: `ios/Reports/XCResult/optimize-empty-text-dark-focused-235.xcresult`.
- Debug generic build: `ios/Reports/Logs/optimize-empty-text-dark-debug-235.log`.
- Release generic build: `ios/Reports/Logs/optimize-empty-text-dark-release-235.log`.
- Default OFF bypasses the eligibility scan itself and follows the original
  text-layout calculation path.
- Default-unset physical playback: workflow status `ok`, frame drops `0`, and
  normal text-layout rebuild behavior retained.
- Default-unset artifact:
  `ios/Reports/BetaDeviceTest/20260713T-optimize-empty-text-default-dark-235/`.
- Normal app launch after restoration: PASS
  (`ios/Reports/Logs/optimize-empty-text-dark-final-launch-235.log`).

## Remaining acceptance boundary

The flag may be re-tested on the oldest supported iPad because allocation cost can
matter more there. It must remain default OFF unless oldest-device Instruments and
scrub/open/playback A/B show an actual CPU/frame-time improvement without text,
editing or accessibility regression.
