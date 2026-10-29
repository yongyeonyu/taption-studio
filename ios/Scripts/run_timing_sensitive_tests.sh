#!/bin/zsh
cd "/Users/u_mo_c/Documents/taption studio/ios"
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
sel=(
 "SubtitleMultilineTextInputViewTests/focusRetryClaimsFirstResponderAfterDelayedWindowAttachment()"
 "SubtitleMultilineTextInputViewTests/focusRetrySuppressesStaleQueuedRefocusAfterExplicitKeyboardHide()"
 "MainActorAvailabilityProbeTests/idleMainActorReportsNoStall()"
 "CollectionQueueOutputCoordinatorTests/outputPreparationProgressAndCenteredLogStayLiveUntilDelivery()"
 "BatchCaptionQueueImportMetadataTests/timeoutCancelsPendingMetadataRead()"
 "CollectionDeletionPreflightTests/twentyDistinctThirtyMillisecondResolvesWaitAtMostCeilNOverWidthInTurn()"
 "NLESubtitleTrimSyncTests/thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip()"
 "AV1EncodedMediaCacheTests/cancelledStoreDoesNotPublishAfterStagingCopy()"
 "BatchCaptionQueueRunCoordinatorTests/allOffSavesSeparateSRTFilesIncludingSilenceWithoutRecognition()"
 "CollectionQueueOutputCoordinatorTests/individualSRTFilesExportIncludesEmptyNoSpeechResult(_:)"
 "CollectionQueueOutputCoordinatorTests/individualOutputDeliversFirstFileBeforePreparingSecond()"
 "WaveformExtractionMainActorOffloadTests/mainActorStaysAvailableWhileWaveformExtractionRuns()"
 "AutomationLoggerTests/interactionDiscardInvalidatesTheIdleDeadline()"
 "TimelineRetainedSurfaceAccessibilityFrameTests/retainedSurfaceReportsAccessibilityFramesAtViewportPositions()")
args=(); for s in $sel; do args+=("-only-testing:TaptionTests/$s"); done
xcodebuild test -project taption.xcodeproj -scheme Taption -destination "platform=iOS Simulator,id=C7695EEE-597E-4943-BD21-A29355C89425" -derivedDataPath "$PWD/Reports/BRD015N502/DerivedData" -resultBundlePath "$PWD/Reports/BUG005/serial2.xcresult" $args -parallel-testing-enabled NO SWIFT_VERSION=5 'OTHER_SWIFT_FLAGS=$(inherited) -Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' > Reports/BUG005/serial2.log 2>&1
echo rc=$? > Reports/BUG005/serial2.rc
taption_build_lock_release
