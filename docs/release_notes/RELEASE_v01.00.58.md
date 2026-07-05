# RELEASE v01.00.58

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_58
Base branch: `main`
Immediately previous release: `v01.00.57`
Release app version: `01.00.58`
Document version: `01.00.58-ios`
App build number: `115`

## Summary

v01.00.58 carries the waveform progress rendering gate and edit-mode keyboard
focus cleanup onto a new internal TestFlight build. It keeps iPad log root-cause
evidence, focused tests, package delivery, and remaining manual UX closure gates
as separate proof surfaces.

## Changes

- Stops progress-only waveform snapshots from replacing visible waveform cache
  state. Partial progress notifications no longer build low-resolution caches,
  and `ContentViewModel` logs bounded `render_applied=false` progress rows while
  reserving visible cache replacement for final `waveform_loaded`.
- Hardens waveform proof gates so `render_applied=false` partial rows no longer
  satisfy `waveform_first_visible` or media-open waveform proof.
- Clears stale explicit timeline subtitle focus targets when non-text popup,
  playback-stop, global scrub, or trackpad scrub cleanup normalizes edit mode,
  preventing keyboard re-acquisition behind non-text interactions.
- Makes the STT prewarm touch-overlap runner choose default media/subtitle
  fixtures as an atomic pair instead of mixing MP4/SRT files from different
  report directories.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.58`.
- `git diff --check` passed.
- Focused script/analyzer tests passed:
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_extract_keyboard_focus_incident.py`.
- Shell syntax passed:
  `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected-iPad focused waveform runtime tests passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/waveformProgressNotificationRecordsPartialWithoutReplacingVisibleCache -only-testing:TaptionTests/ContentViewModelTests/waveformProgressApplicationCapsNoisyPartialUpdates -only-testing:TaptionTests/ContentViewModelTests/waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -only-testing:TaptionTests/WaveformAsyncLoaderTests/testDetachedLoaderBuildsCacheWithInjectedExtractor -quiet`.
- Source-level keyboard cleanup guard passed on simulator:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -parallel-testing-enabled NO -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.58-115.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.58-115/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `115`; delivery UUID
  `3906a8cc-4e29-4228-932a-22f183b4ef95`.
- IPA size: `27M` (`26.8MB`); app bundle `43.2MB`; archive `98.9MB`.

## Next Owner

Fresh build `115` long-project visual proof for `내 프로젝트 (9).mp4`, physical
same-direction two-finger UITouch proof, affected-workflow keyboard-stuck
closure proof, account-side App Store metadata/privacy/screenshots/pricing
closeout, Medium model lifecycle proof, and the deeper retained CALayer/Metal
timeline surface migration remain separate follow-up work.
