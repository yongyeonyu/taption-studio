# MDLSTR1126 — run the model-storage tests that could not run (W9, BUG-008)

Request (2026-11-26): "다음 액션아이템 진행". W9 lists two tests that never ran:
`testModelStorageDeleteUnusedForcedFixture` and the `BetaDeviceTestRunner`
model-storage assertions.

## Cause it could not run

`TaptionUITests.launchAppWithLocalFixture` defaults to
`Reports/Fixtures/Performance/taption-perf-30m.mp4`, which is absent on this Mac.
The test checks only the forced model-storage fixture and the delete-unused
flow, not the media, so any editor fixture works.

## Solution

No source change. `run_ui.sh` points the runner at the repository fixture
`Reports/Fixtures/no_audio_fallback_8s.mp4` / `.srt` with
`TEST_RUNNER_TAPTION_UI_TEST_BENCH_VIDEO` / `_SRT`.

## Evidence

- 2026-11-26, HEAD `9584c9a8d` plus the dirty tree (BGXPOS1126, MRMANI1126),
  Debug, iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned and deleted
  afterwards.
- `run1.xcresult`: `TaptionUITests/testModelStorageDeleteUnusedForcedFixture()`
  Passed, 1 of 1, 37.2 s. The xcresult names exactly that selector.
  - The test asserts that the fixture shows 2 models installed and 1 unused
    (`large_multilingual`).
  - Delete-unused removes `large_multilingual`, and the selected
    `large_v3_turbo_stt2` stays.
- The load average was 52 at the end of the run.

## Remaining gates

- `BetaDeviceTestRunner` model-storage assertions
  (`.modelStorageDeleteUnusedAssertions` in the in-app Test Console). They
  back up, remove and restore real model folders inside the app container,
  so they run on the iPad under `taption-device-handoff`, not on the simulator.
- Not committed.
