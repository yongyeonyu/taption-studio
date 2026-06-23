# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은
`Reports/Logs/`, `Reports/Snapshots/`, `docs/releases/`, git history에 맡긴다.

## Current Verification Snapshot

- date: `2026-06-23`
- branch: `main`
- scope: build 63 playback invariant metric proof and TestFlight upload gate
- release baseline: `v01.00.15`
- latest accepted TestFlight baseline: build `63`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`

## Focused Proof For Playback Metrics And Invariants

- Metal full migration protocol first draw-loop patch passed:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -quiet`
- Metal draw-loop coverage:
  renderable `TimelineMetalSurfaceView` frames now schedule draw immediately
  instead of taking the old fixed 50ms delay; only layout-not-ready retries keep
  a short 120Hz frame retry delay.
- Metal surface cadence coverage:
  `TimelineMetalSurfaceView` now applies `MTKView.preferredFramesPerSecond`
  from the render packet display Hz, clamped by playback FPS cap, while keeping
  the existing on-demand draw model:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -quiet`
- Metal/Layer visual ownership coverage:
  `SegmentTimelineChromeOverlayView` now mounts only for the `swiftui` backend;
  `layer` and `metal` use the render surface segment fill/stroke path and
  report a lower SwiftUI overlay node estimate. Metal dashed segment chrome
  omits the base solid stroke so boundary-adjusted dashed primitives are not
  filled back in by the base segment stroke:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUINodeEstimateDropsChromeOverlayForLayerAndMetal -only-testing:TaptionTests/TimelineRenderPacketTests/packetCarriesBackendLayoutAndSegmentState -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
- UIKit input-overlay pass-through coverage:
  `TimelineInputOverlayUIView.point(inside:)` now captures only overlay-owned
  candidate targets and passes segment body/global-canvas/empty-area touches
  through to the existing SwiftUI/text-input/viewport path. Boundary handles
  also pass through until the router carries diamond/arrow/behavior ownership;
  playhead is the current overlay-owned route. The overlay also
  exposes a no-op-by-default `onCapturedInput` seam for later playhead/boundary
  commit routing without changing current callers. Captured `.playhead` input
  now routes through the existing trackpad playhead scrub callbacks with
  content-coordinate conversion, release-only `finished = true`, cancel cleanup,
  and duplicate in-flight frame filtering:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterPrioritizesPlayheadBoundaryAndSegmentTargets -only-testing:TaptionTests/TimelineRenderPacketTests/inputSampleKeepsPredictedTouchesOutOfCommitLocation -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayPlayheadRouteUsesContentCoordinateAndPhaseSemantics -quiet`
- remaining `optimize.md` regression checklist items passed:
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/mediaOpenCommitsWaveformBeforeSlowVADCompletesAndKeepsProgressVisible -only-testing:TaptionTests/TaptionTemporaryWorkspaceTests -quiet`
- final regression checklist coverage:
  slow-VAD media open now proves waveform cache/peaks commit before VAD
  completion, VAD display progress advances while loading remains visible, and
  Files-visible storage prerequisites stay enforced through both unit tests and
  `validate_version.sh` plist checks.
- build `63` prep checks passed:
  `git diff --check`
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- 11-inch and 13-inch 60-second playback metric UITests passed for `swiftui`,
  `layer`, and `metal` backends:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
- latest metric samples:
  11-inch `layer`: CPU p95 `69.1`, frame-drop p95 `38.25ms`, drop count `2`;
  11-inch `metal`: CPU p95 `72.0`, frame-drop p95 `25.32ms`, drop count `42`;
  11-inch `swiftui`: CPU p95 `57.0`, frame-drop p95 `123.77ms`, drop count `5`;
  13-inch `layer`: CPU p95 `61.5`, frame-drop p95 `18.48ms`, drop count `4`;
  13-inch `metal`: CPU p95 `56.9`, frame-drop p95 `17.45ms`, drop count `3`;
  13-inch `swiftui`: CPU p95 `51.8`, frame-drop p95 `0ms`, drop count `0`.
- default Metal switch decision:
  keep `.metal` feature-flagged. Latest simulator samples do not show a stable
  default-backend win across both iPad sizes.
- zoomed playback invariant UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- invariant coverage:
  center-locked playhead viewport position, non-collapsed playhead tail bounds,
  advancing playhead content position, and moving shared timeline content offset
  during playback.
- TestFlight archive/export/upload passed for build `63`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-63.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-63/Taption.ipa`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`.

## Focused Proof For Post-Build-61 Optimize Preservation Gates

- status:
  packaged in TestFlight build `62`.
- VAD async cache race fixed:
  `WaveformAsyncSpeechRegionMemoizer` now checks cached speech regions and
  registers shared in-flight extraction in one actor call so concurrent VAD
  requests for the same media cannot run duplicate extractors between cache
  lookup and in-flight registration.
- focused VAD dedupe test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused version and VAD dedupe test passed for build `62`:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused optimize Phase 8 preservation bundle passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/dirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/timingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/autosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/deleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile -only-testing:TaptionTests/ContentViewModelTests/saveWithoutLoadedSRTCreatesManagedProjectFile -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsFreeAdGateBeforeExportSheet -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsAdGateWhenSaveAdOverrideForcesAd -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportUses20PercentProbabilityHitWithoutOverride -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter -only-testing:TaptionTests/ContentViewModelTests/unavailableSRTExportAdFallsBackToExporter -only-testing:TaptionTests/LocalAISSProjectStoreTests/savesManagedProjectInProjectDirectoryAndReloadsFinalTrack -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -quiet`
- focused recent/mixed project restore tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/importingAISSProjectRecordsRecentProjectAndReopensFromHome -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -quiet`
- focused normal/edit mode and cursor sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -only-testing:TaptionTests/TimelineRenderPacketTests/normalSelectedSegmentRemainsSameEditingAndPacketTarget -quiet`
- focused boundary/diamond/merge/overwrite/split regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests -only-testing:TaptionTests/TouchWidgetPopupRoutingTests -only-testing:TaptionTests/SubtitleSplitDraftStateTests -only-testing:TaptionTests/SubtitleTextSliceTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/SubtitleTimelineRowsSingleEdgeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentClampsToMinimumFrameSpan -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText -only-testing:TaptionTests/ContentViewModelTests/diamondBoundaryAdjustmentMovesAttachedNeighborEdges -only-testing:TaptionTests/ContentViewModelTests/boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt -only-testing:TaptionTests/ContentViewModelTests/liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite -quiet`
- focused launch ad regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateForcesFreeInReleaseAndInternalChannels -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateRespectsDisableOverride -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialForcesLaunchAdPathForReleasePaidState -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -only-testing:TaptionTests/ContentViewModelTests/requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/ContentViewModelTests/onAppearRestoresFromPersistedPaidStateThenLaunchInterstitialPlays -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -quiet`
- focused 11-inch normal/edit drag UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/TaptionUITests/testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext -quiet`
- `optimize.md` updated:
  Phase 8 project load/save/autosave, ad/save popup, VAD cache/project restore,
  normal/edit mode sync, normal/edit drag workflows, boundary/diamond behavior,
  merge/overwrite/split behavior, launch ad behavior, and matching regression
  checklist items are now checked with focused XCTest/UI smoke evidence.
  Playback center-lock/tail visual proof, large-file waveform/VAD progress, and
  Files-visible folder gates were closed in later build `63` optimize proof.
  Real iPad ProMotion proof remains a separate device-performance evidence item.
- TestFlight archive/export/upload passed for build `62`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-62.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-62/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-62.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `29abb853-ab0c-4e7f-856f-16961c985d07`

## Focused Proof For `01.00.15 (61)` Metal Drawable Guard

- release commit:
  `08ebf4f8 Prepare build 61 Metal drawable guard`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused version and Metal drawable guard tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-61.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-61/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-61.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `a3ef7d60-203d-4e73-bb90-979e6d81c8e0`
- non-gating observation:
  exploratory trackpad UI smoke exposed an existing `button.trackpad.show_ten_seconds`
  / time-label automation issue, so the new UI smoke was not added to this release
  gate. Metal drawable crash was eliminated before upload.

## Focused Proof For `01.00.15 (60)` Metal Timeline Validation

- release commit:
  `a6d1717d Advance Metal timeline validation`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- version smoke test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-version-tests-20260623.log`
- focused render-only drag preview, render packet, VAD silence fill, boundary
  primitive, and normal/edit sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-focused-tests-20260623.log`
- 11-inch and 13-inch backend diagnostic UI tests passed for `swiftui`,
  `layer`, and `metal`.
- 11-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.0, RSS p95 554418176, frame-drop p95 18.48 ms
  - `layer`: CPU p95 58.2, RSS p95 553844736, frame-drop p95 0.00 ms
  - `metal`: CPU p95 51.5, RSS p95 491372544, frame-drop p95 19.87 ms
- 13-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.4, RSS p95 477085696, frame-drop p95 20.03 ms
  - `layer`: CPU p95 63.0, RSS p95 443514880, frame-drop p95 31.00 ms
  - `metal`: CPU p95 50.6, RSS p95 499728384, frame-drop p95 26.68 ms
- Phase 8 conclusion:
  Metal lowers simulator CPU p95 on both iPad simulator sizes, but it does not
  satisfy the default-switch frame-drop criteria. Keep Metal feature-flagged
  until connected iPad ProMotion proof exists.
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-60.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-60/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-60.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `b9de9b4d-2468-45f0-aa69-f1743178e46a`

## Focused Proof For `01.00.15 (59)` Playback And Waveform Coalescing

- release commit:
  `fbb7d916 Advance playback waveform coalescing`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused playback sync, waveform memoization, render packet, and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncDoesNotCoalescePendingOverrideExpiration -only-testing:TaptionTests/ContentViewModelTests/playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel -only-testing:TaptionTests/WaveformLowResolutionCacheTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-focused-tests-20260623.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-59.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-59/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-59.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `fd644c1d-c84f-478d-a551-d90028421c77`

## Focused Proof For `01.00.15 (58)` Render-Only Drag Preview Decoupling

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render-only drag preview and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveFeedsTimelineRenderPacketPreviewState -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSelectionMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/mergeSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/ContentViewModelTests/overwriteSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TaptionTests -quiet`
- focused gesture manager regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-58.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-58/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-58.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `5d742d9a-e939-4412-9935-381b008d8834`

## Focused Proof For `01.00.15 (57)` Metal Timeline Preview Visibility

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render packet, gesture-manager, and version smoke tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/TaptionTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-57.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-57/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-57.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `0000a1d8-c6fc-4eb9-8753-6321db1d59b0`

## Focused Proof For Fullscreen Ad And P0/P1 Safety Hardening

- static diff check passed:
  `git diff --check`
- fullscreen ad dedupe focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests/fullScreenAdGateBlocksConcurrentAndCoolOffRequests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/fullscreen-ad-dedup-cooloff-tests-20260623.log`
- ad adapter / launch interstitial adjacent tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSRTExportAdRetriesWithSampleInterstitial -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSubtitleVideoExportAdRetriesWithSampleRewardedAd -quiet`
  log: `ios/Reports/Logs/ad-adapter-and-launch-ad-tests-20260623.log`
- Photos / AVAssetWriter / ad adapter focused safety tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PhotoLibraryVideoPlaybackPipelineTests -only-testing:TaptionTests/AVAssetWriterFeasibilityTests -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-focused-tests-20260623.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-safety-build-20260623.log`
- Latest connected iPad install / launch proof for this line succeeded on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

## Focused Proof For Project Delete And Autosave Recovery

- static diff check passed:
  `git diff --check`
- focused project/autosave/monetization/string tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/RecentProjectStoreTests -only-testing:TaptionTests/ContentViewModelTests/testProjectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/testDeleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/testDirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/testTimingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/testAutosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/testLaunchSkipsAutosaveRecoveryPromptWhenBackupHasNoSubtitles -only-testing:TaptionTests/ContentViewModelTests/testRequestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/MonetizationStateTests -only-testing:TaptionTests/AppUIStringsTests -quiet`
- focused playback/render performance tests in the same worktree passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackBlockCacheTests -only-testing:TaptionTests/SubtitleGlobalCanvasSnapshotTests -only-testing:TaptionTests/PlaybackRefreshClockTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackSubtitleSyncTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Jammini review adopted:
  `.agents/sentinel/handoffs/review_project_browser_delete_autosave_recovery_20260622.md`
  and
  `.agents/sentinel/handoffs/review_autosave_recovery_project_delete_qa_20260622.md`
- project deletion is limited to managed `.aissproj` files directly under
  `Documents/project`; normal-mode timing edits and edit-mode text edits share
  the same `refreshSubtitleUnsavedChanges()` autosave scheduler.

## Focused Proof For Playback Render Publish Trim

- static diff check passed:
  `git diff --check`
- focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-focused-tests-20260622.log`
- 13-inch focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-13inch-focused-tests-20260622.log`
- viewport playback-center and scrub coalescer tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineViewportStateTests -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-viewport-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed. Playback display-link
  interpolation remains active, while playing time-only `videoState` ticks no
  longer republish the whole ViewModel state.

## Focused Proof For VAD Waveform Speech-Region Evidence

- static diff check passed:
  `git diff --check`
- focused VAD/waveform speech-region tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/AudioSpeechRegionExtractorTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderPublishesDetectedRangesAndProgress -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderClearsRangesWhenDisabled -only-testing:TaptionTests/ContentViewModelTests/playheadScrubSnapsToVADSpeechRanges -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-focused-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed in this evidence packaging patch.

## Focused Proof For `01.00.15 (52)` Release Prep

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-11inch-volume-keyboard-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-13inch-volume-keyboard-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-52.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-52/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-52.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `d5aca64c-55a9-4bc4-960b-15a507289f4a`
- Jammini review handoffs for video overlay deactivation, volume delayed
  cleanup, and volume window gesture removal were reviewed before this prep.

## Focused Proof For Project Browser / Touch Responsiveness

- static diff check passed:
  `git diff --check`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-13inch-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/project-browser-touch-generic-build-20260622.log`

## Focused Proof For Agent Harness Wiring

- source boundary: LazyCodex-style workflow was adapted as local Taption
  documentation and script wiring only; no external harness was installed and no
  external prompt/script code was copied.
- harness wiring check passed:
  `cd ios && Scripts/check_agent_harness.sh`
  output: `Agent harness wiring OK`
- static diff check passed:
  `git diff --check`
- Jammini architecture review arrived at
  `.agents/sentinel/handoffs/review_project_browser_latency_agent_harness_20260622.md`.
  Adopted: tiered evidence gates and clean-room local workflow. Deferred:
  always-on Xcode pre-build hooks and fixture expansion because they change
  developer workflow beyond this docs/script harness batch.

## Focused Proof For This Structural Refactor Step

- static diff check passed:
  `git diff --check`
- long-file audit passed:
  `find ios/Taption ios/TaptionTests -type f \( -name '*.swift' -o -name '*.m' -o -name '*.h' -o -name '*.c' \) -print0 | xargs -0 wc -l | awk '$2 != "total" && $1 > 2000 {print}'`
  produced no over-limit files.
- focused split tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -only-testing:TaptionTests/SubtitleTimelineRowsTests/singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand -quiet`
- focused mode/folder tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
- 11-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-11inch-tests-20260622.log`
- 13-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-13inch-tests-20260622.log`
- Jammini-requested version check passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.14`
- 11-inch `SubtitleTimelineRowsTests` full suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
  log: `ios/Reports/Logs/refactor-completion-11inch-timeline-rows-full-20260622.log`
- 13-inch structural suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/completingSRTExportAdGateClearsPendingSaveAdRequirement -quiet`
  log: `ios/Reports/Logs/refactor-completion-13inch-structural-tests-20260622.log`
- Full `ContentViewModelTests` owner suite was attempted on 11-inch and failed in
  a broad mixed batch; the failing import/recent-project group and monetization
  group passed when run directly:
  - failed broad log: `ios/Reports/Logs/refactor-completion-11inch-owner-tests-serial-20260622.log`
  - direct pass logs: `ios/Reports/Logs/refactor-completion-import-failing-group-20260622.log`, `ios/Reports/Logs/refactor-completion-monetization-failing-group-20260622.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log`

## Behavior Coverage

- `Project` now opens an in-app project browser backed by the managed
  `Documents/project` folder; external `.aissproj` file import remains available
  as a secondary `Import Project File` action inside that browser.
- Trackpad touch point visual binding updates are coalesced on the main run loop
  while gesture callbacks remain immediate, reducing SwiftUI redraw pressure
  during fast finger movement without changing gesture policy.
- UI/UX and feature behavior were intentionally left unchanged.
- `ContentViewModelTests+Edit.swift` was split into `ContentViewModelTests+Boundary.swift` for boundary/split/playhead cases.
- `SubtitleTimelineRowsTests.swift` was split into `SubtitleTimelineRowsSingleEdgeTests.swift` for single-edge/boundary move cases.
- Low-risk mode/orientation app source files were physically moved into:
  - `UI/Release/Landscape/EditMode`
  - `UI/Release/EditMode`
  - `UI/Release/NormalMode`
  - `UI/Release/Mode`
  - `UX/Common/Orientation/{Landscape,Portrait}`
  - `UX/Common/Mode`
- `EditorMode.swift` now lives under `UI/Release/Mode`.
- Existing normal playback/scrub timeline navigation functions now live under
  `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift` with
  unchanged function names, call sites, and bodies.

## Device / Runtime Notes

- The 2,000-line limit is now satisfied for source/test code under `ios/Taption` and `ios/TaptionTests`.
- Orientation/mode physical folder separation now has explicit `Landscape`,
  `Portrait`, `EditMode`, `NormalMode`, and shared `Mode` owners for the low-risk
  files moved in this batch.
- Jammini structure audit arrived at
  `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md` with
  `ACCEPT (with caution on PBXProj Membership)`.
- Xcode file-move membership risk was checked through `PBXFileSystemSynchronizedRootGroup`
  project structure plus simulator test execution and generic iOS build proof.
- Any future physical source move should be followed by Xcode target membership proof plus focused compile/tests.

## Historical Pointers

- Detailed `01.00.15` release note: `docs/releases/RELEASE_v01.00.15.md`
- Previous `01.00.14` TestFlight upload proof remains in
  `docs/releases/RELEASE_v01.00.14.md` and prior git history.
- Previous edit-mode stabilization reference: `01.00.13 (48)`, archived in
  `docs/releases/RELEASE_v01.00.13.md` and git history.
