# RELEASE v01.02.28

Release app version: `01.02.28`
Document version: `01.02.28-ios`
App build number: `260`

## Changes

- Limits the interactive NLE clip strip to the padded visible window instead of
  materializing every clip at every zoom level.
- Reuses the boundary-drag snap result during localized preview calculation so
  1,000-subtitle edits do not rescan all snap candidates twice per touch tick.
- Routes synchronized text and UTF-16 caret publishes to the two text-input leaf
  views instead of invalidating the complete editor canvas for every key event.
- Patches text-only timeline, script and playback caches in place and shares the
  timeline frame index with playback boundary lookup.
- Adds a connected-iPad interaction performance plan using a 30-minute HEVC/AAC
  video, 1,000 real SRT captions, 300 synthetic clips and five triangle-to-maximum
  zoom samples.

## Validation

- Connected-iPad baseline/candidate A/B at 120 Hz PASS: clip materialization
  `300 -> 2...5`, parent keyboard publishes `400 -> 0`, post-text-commit timeline
  refresh fell to `0.009 ms`, and cold timeline calculation p95 improved
  `17.564 -> 14.760 ms`.
- Subtitle boundary drag p50/p95 improves from `13.843/14.127 ms` to
  `5.855/6.075 ms` at triangle zoom and from `10.755/14.068 ms` to
  `5.255/5.917 ms` at maximum zoom. All five triangle-to-maximum samples stay
  below the 120 Hz `8.33 ms` p95 budget, and source subtitles remain unchanged
  on cancel.
- Focused regressions `268/268 PASS`; version/diff checks and generic/Release
  builds PASS. Final connected-iPad acceptance evidence is retained under
  `ios/Reports/BetaDeviceTest/01.02.28-260-interaction-performance-final2-30m-1000/`.
- Archive/export/upload PASS. App Store Connect is `VALID / INTERNAL_ONLY`,
  delivery UUID `c7d0ba5a-6cbe-4aa6-bb41-480eed7a4e8b`. Connected-iPad Release
  install/launch/readback PASS at `01.02.28 (260)`.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
