# RELEASE v01.00.57

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_57
Base branch: `main`
Immediately previous release: `v01.00.56`
Release app version: `01.00.57`
Document version: `01.00.57-ios`
App build number: `114`

## Summary

v01.00.57 carries the current-head NLE/waveform responsiveness fixes onto a new
internal TestFlight build. It keeps release delivery, connected-device behavior
proof, and account-side App Store closeout as separate evidence surfaces.

## Changes

- Reduces static subtitle track fill assembly work by pre-resolving the static
  fill colors needed by the retained timeline surface instead of running the
  full chrome resolver for every render block.
- Reduces dense high-zoom playback CPU by using a 24Hz visual publish ceiling
  for high-zoom timeline render-clock updates while keeping video/source/
  observer timing at `120/30/30` and frame drops at `0`.
- Includes the current-head C145 NLE text-visible strict-gate fix from the
  preceding main commits: playback localized active/selected highlights no
  longer churn the retained visible layout cache, and retained static text
  source windows are biased toward playback direction.
- Keeps the waveform progress-publish fix in the release train: large waveform
  loads no longer publish large partial snapshots on every short progress tick.
- Records the current keyboard/touch proof boundary: latest device-inside logs
  show no stuck final keyboard state, while XCUITest closure remains blocked by
  host Automation Mode timeout and physical two-finger UITouch proof remains a
  separate manual gate.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.57`.
- `git diff --check` passed.
- Focused connected-iPad policy/cache/contract tests passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests/staticFillPrimitiveFactoryMatchesStaticResolverFillContract -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/staticFillSurfaceCacheReusesSameInputResolutionFastPath -quiet`.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected-iPad strict NLE text-visible proof passed:
  `ios/Reports/BetaDeviceTest/c148-highzoom-renderclock-24hz-text-visible-20260705T211252Z/`
  completed with `failures=[]`, app `01.00.57 (114)`, CPU p95 `77.4`,
  frame drops `0`, display/source/observer max `120/30/30`, target visual
  publish p95 `24.0Hz`, and waveform `partial/loaded` at `408ms/929ms`.
- Earlier same-build C146/C147 strict proof attempts are retained as failure
  boundary evidence: both installed and ran app `01.00.57 (114)` but failed
  only the strict CPU gate at `81.2` / `81.3` before the 24Hz high-zoom
  render-clock policy landed.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.57-114.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.57-114/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `114`; delivery UUID
  `fa650498-94e4-4258-8ec3-1d86dbe40bad`.
- IPA size: `27M`.

## Next Owner

Physical same-direction two-finger UITouch proof, affected-workflow keyboard
stuck closure proof, account-side App Store metadata/privacy/screenshots/pricing
closeout, Medium model lifecycle proof, and the deeper retained CALayer/Metal
timeline surface migration remain separate follow-up work.
