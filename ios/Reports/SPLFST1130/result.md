# SPLFST1130 — launch logo 100x faster

Request: owner 2026-11-30 "초반에 ... 로고 뜨는 거 왜 이렇게 느리냐? 100배 빠르게".

## Cause

`TaptionLaunchSplashView` played a 2.4 s "F." build animation, held 0.7 s and
faded 0.4 s: 3.5 s before Home.

## Solution

`Timing.playbackSpeed = 100` (`ios/Taption/UI/Common/TaptionLaunchSplashView.swift`).
The authored timeline keeps its seconds; the canvas reads elapsed × 100 and the
hold/fade waits are divided by 100. Total wall-clock time: 0.035 s (reduce
motion: 0.014 s). New `visibleSeconds(reduceMotion:)` / `fadeOutSeconds`
expose the wall-clock values.

## Acceptance and evidence

- `TaptionTests/LaunchSplashTimingTests` (2 tests): `spl1` passed, simulator
  `E71E995E`, `ios/Reports/PROPTS1130/spl1.log`.
- Negative: with `playbackSpeed = 1`, `spl2neg` failed both tests (2 issues);
  value restored to 100.

## Remaining

- Not seen on a device. The system launch screen (`UILaunchScreen`
  `LaunchBackground`) before the splash is drawn by iOS and unchanged.
- Not committed.
