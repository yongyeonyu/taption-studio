import Foundation
import Testing
@testable import Taption

struct BatchStudioPolicyTests {
    // MARK: startBlockReason

    @Test func startAllowedWhenChargingWithRunnableItemsAndFolder() {
        #expect(BatchStudioPolicy.startBlockReason(
            isPowerConnected: true,
            hasFolder: true,
            runnableItemCount: 3,
            isRunning: false
        ) == nil)
    }

    @Test func startBlockedWhenAlreadyRunning() {
        #expect(BatchStudioPolicy.startBlockReason(
            isPowerConnected: true,
            hasFolder: true,
            runnableItemCount: 3,
            isRunning: true
        ) == .alreadyRunning)
    }

    @Test func startBlockedWhenNoFolder() {
        #expect(BatchStudioPolicy.startBlockReason(
            isPowerConnected: true,
            hasFolder: false,
            runnableItemCount: 3,
            isRunning: false
        ) == .noFolder)
    }

    @Test func startBlockedWhenNoRunnableItems() {
        #expect(BatchStudioPolicy.startBlockReason(
            isPowerConnected: true,
            hasFolder: true,
            runnableItemCount: 0,
            isRunning: false
        ) == .noRunnableItems)
    }

    @Test func startBlockedWhenNotCharging() {
        // Power requirement is checked last so the owner sees "plug in" only
        // once the folder + selection are otherwise valid.
        #expect(BatchStudioPolicy.startBlockReason(
            isPowerConnected: false,
            hasFolder: true,
            runnableItemCount: 3,
            isRunning: false
        ) == .powerNotConnected)
    }

    // MARK: stopReasonAfterCurrentItem

    @Test func continuesWhenChargingAndBatteryHigh() {
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: true,
            batteryLevel: 0.9
        ) == nil)
    }

    @Test func continuesWhenChargingEvenIfBatteryLow() {
        // While charging the queue keeps running per keep-awake policy; a low
        // reading does not halt a plugged-in run.
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: true,
            batteryLevel: 0.10
        ) == nil)
    }

    @Test func lowBatteryStopsWhenOnBattery() {
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: false,
            batteryLevel: 0.30
        ) == .lowBattery)
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: false,
            batteryLevel: 0.29
        ) == .lowBattery)
    }

    @Test func noLowBatteryStopJustAboveThreshold() {
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: false,
            batteryLevel: 0.31
        ) == nil)
    }

    @Test func unknownBatteryLevelNeverTriggersLowBatteryStop() {
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: false,
            isPowerConnected: false,
            batteryLevel: -1
        ) == nil)
    }

    @Test func backgroundPauseTakesPrecedenceOverLowBattery() {
        // A backgrounded low-battery device pauses (resumable) rather than
        // hard-stopping, so returning to foreground can resume.
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: false,
            hasEnteredBackground: true,
            isPowerConnected: false,
            batteryLevel: 0.10
        ) == .enteredBackground)
    }

    @Test func cancelTakesPrecedenceOverEverything() {
        #expect(BatchStudioPolicy.stopReasonAfterCurrentItem(
            isCancelled: true,
            hasEnteredBackground: true,
            isPowerConnected: false,
            batteryLevel: 0.10
        ) == .cancelled)
    }

    @Test func backgroundStopIsResumableButOthersAreNot() {
        #expect(BatchStudioStopReason.enteredBackground.isResumablePause)
        #expect(!BatchStudioStopReason.lowBattery.isResumablePause)
        #expect(!BatchStudioStopReason.cancelled.isResumablePause)
        #expect(!BatchStudioStopReason.completedAll.isResumablePause)
    }

    @Test func keepAwakeOnlyWhileRunning() {
        #expect(BatchStudioPolicy.shouldKeepAwake(isRunning: true))
        #expect(!BatchStudioPolicy.shouldKeepAwake(isRunning: false))
    }
}
