# Taption 01.05.89 (621)

- Release app version: `01.05.89`
- Document version: `01.05.89-ios`
- App build number: `621`

## First overview subtitle-highlight movement

- Arms the retained subtitle-track highlight during the UIKit touch-began
  phase, before the first moving timeline input crosses a subtitle boundary.
- Prewarms the three reusable Core Animation highlight layers needed for the
  current, selected and active subtitle rows instead of allocating one on the
  first moving frame.
- Preserves exact per-frame subtitle, clip, video-preview and fixed-center
  timeline synchronization; no highlight or preview update is deferred.

## Physical iPad validation

- On the 643-subtitle, two-clip `How-to-Filter...` project, two default-path
  runs kept the 0% first moving input to 7.98 ms and 7.37 ms with zero dropped
  intervals while performing the real preview seek.
- Repeated 50% lanes stayed at or below 7.99 ms and 8.03 ms across the two
  runs; 100% stayed at or below 7.91 ms and 7.90 ms.
- Exact release commit, retained timeline movement, clip coverage, subtitle
  text and playback synchronization passed. Long-GOP release decoder settle
  remains a separate open item above the 100 ms gate.
