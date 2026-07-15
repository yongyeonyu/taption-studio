# Whisper launch hydration validation — 2026-07-15

## Scope

- Canonical commit migrated from KPD: `a3b9fcb45` -> `7a13be5c7`.
- Candidate: Taption `01.02.53 (285)` Debug on the connected iPad Pro 12.9-inch
  (6th generation), iPadOS 26.5.2.
- Installed model: real Large Multilingual WhisperKit package, 598 MiB on disk,
  install metadata byte count `626,718,238`.

## Build and focused gates

- `git diff --check`: PASS.
- version validation: PASS.
- strict-concurrency generic compile: PASS after making the disk-only restore
  call tree explicitly `nonisolated`.
- generic Debug and Release: PASS.
- M5 simulator focused tests: `10/10 PASS` across launch coalescing and stale
  snapshot rejection, restore/version/checksum repair, incomplete-model repair,
  recognition start and prewarm gates.
- Connected-iPad build/install/launch/readback: `01.02.53 (285)` PASS.

## Large-model launch timeline

Session `B62E4EBC-69E9-4B2C-BC6A-FAB29D854106`:

| Event | Relative to `app_launched` |
| --- | ---: |
| `screen_viewed(editor)` | 0.125 s |
| `whisper_menu_model_cache_restored` | 0.687 s |

The restore event reported `restored_model_count=1`,
`restored_model_ids=large_multilingual`, and
`checksum_verified_model_count=1`. The editor `screen_viewed` event was emitted
0.562 seconds before the full-directory verification and menu-state apply
completed. This event-order proof is not relabeled as real-touch responsiveness.

Evidence:

- `ios/Reports/LaunchHydration/01.02.53-285/collected/`
- `ios/Reports/LaunchHydration/01.02.53-285/device-large-model-cold-launch.json`

## Recognition and integrity

Physical recognition run `01.02.53-285-large-model-recognition`:

- model available: PASS;
- prewarm task started and UI responsiveness during prewarm: PASS;
- prewarm duration: 69.906 s;
- recognition started with `recognition_prepare_source=prewarm_task` and cache
  hit; prepare wait was below one microsecond;
- five live subtitles appeared 3.192 seconds after recognition start and the
  live subtitle editability assertion passed;
- terminal run status: PASS.

For the integrity probe, only the install metadata checksum was replaced with
zeros; the 598 MiB model payload was not changed. Session
`871FEF20-D17C-4D5A-A339-5E9F6CE1B3CC` reported one mismatch and one repaired
mismatch, retained the installed model, and rewrote checksum
`097c5bf2290cd2781ee057b98f5bacb064db2ff90686791a5c0f3f5aaca4ebcd`.

Evidence:

- `ios/Reports/BetaDeviceTest/01.02.53-285-large-model-recognition/`
- `ios/Reports/LaunchHydration/01.02.53-285/corruption-probe/`

## Editing-latency matrix

The v285 device run contains all 35 cases for the 1,800-second / 1,000-subtitle /
300-clip fixture. Missing cases, D1 rebuild regressions and scrub STEP1 contract
failures are all zero; maximum refresh is 120Hz and sustained thermal state is
nominal.

The absolute Tier-B gate remains OPEN, as it did before this launch-only change.
Examples versus the v284 run:

| Case | v284 Tier-B p95 | v285 Tier-B p95 | v284/v285 dropped |
| --- | ---: | ---: | ---: |
| A3 enter edit mode | 586.52 ms | 608.24 ms | 11 / 10 |
| B1 timeline fling | 372.45 ms | 368.77 ms | 44 / 40 |
| B2 1,000-row scroll | 250.09 ms | 205.96 ms | 46 / 45 |
| E1 boundary drag | 23.20 ms | 64.17 ms | 5 / 6 |
| E2 whole-subtitle move | 16.52 ms | 16.57 ms | 2 / 3 |

These are single internal input-to-display-link proxy runs and the candidate had
a real Large model installed while the v284 baseline did not establish the same
model condition. They prove matrix completion and contract preservation, not a
controlled latency improvement. Existing body-evaluation and real-finger
touch-to-photon work stays OPEN.

Evidence:

- `ios/Reports/BetaDeviceTest/01.02.53-285-launch-hydration-matrix-valid/`
- `ios/Reports/BetaDeviceTest/01.02.52-284-latency-remediation-full/`

## Explicit limitation

The physical `TaptionUITests.testLaunchPerformance` attempt failed before the
test body ran because the iPad timed out enabling UI automation mode. Therefore
the historical `0.806 s` `XCTApplicationLaunchMetric` baseline has no directly
comparable v285 sample. The app-event timeline above is retained as a separate
proof surface and is not relabeled as XCTest launch performance.
