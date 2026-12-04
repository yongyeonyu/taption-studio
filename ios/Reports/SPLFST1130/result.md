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

## 2026-12-04: logo animation restored (replaces the 100x speed above)

- Owner: keep the logo assembly animation, load faster while it plays.
- `TaptionLaunchSplashView` plays at 3x (about 1.17 s) as Core Animation
  keyframes, drawn by the render server so main-thread work cannot freeze it.
  `LaunchSplashGate` mounts the editor after the first logo frames; a document
  opened during the splash waits in `LaunchDocumentInbox`.
- Simulator `sim1204`: `LaunchSplashTimingTests` passed in the 293-test run.
- Remaining: never watched on a simulator or iPad; load time not measured;
  Release main-stack check not run; no failing-without-it proof. Not committed.

Update 2026-12-04 02:27 KST, simulator (Debug, second launch, 8 frames/s contact
sheet, `/Volumes/TaptionScratch2/RVNOTE1202/splash-ZpIN1s/s.mov`):

- The logo pieces join, the dot lands, the wordmark appears, then Home fades in.
  No frozen frame seen at that sampling rate. About 0.6 s dark before the logo
  and about 2 s from launch animation end to Home; not a before/after measure.
- On a fresh install the editor shows for about 0.3 s before the first-start card
  covers it. Whether older builds did the same was not checked.
- Negative: `sim1204neg` (speed 1, no mount on start, inbox never cleared)
  failed 4 splash tests; `sim1204pos` passed after restore.

Release stack gate (2026-12-04 02:52 KST, simulator, 896 KB): passed, 1 of 1 test.

Release stack gate with the BYOA screen too (2026-12-04, simulator, 896 KB): passed, 1 of 1.

Update 2026-12-04 03:32 KST: the first-start card overlapped Home and the fading
logo (20 frames/s sheet). It now appears while the logo still covers the screen
(`splashPlayed`, 0.25 s before the fade; same total time). `splashcover` 39 of 39
passed; `splashcoverneg` failed 1 test; passed after restore. iPad test build
succeeded. Not seen on screen; the stack gate was not rerun after this edit.
