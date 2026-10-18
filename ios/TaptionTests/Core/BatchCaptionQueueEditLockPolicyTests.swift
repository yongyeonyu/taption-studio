import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// QUE018 owner rule: a completely generated item is 100% editable while the
/// queue runs; the item being generated and the worker's live preview are
/// completely locked. QSET019 (2026-10-19): a not-yet-started, paused or failed
/// card is editable too, so its menus stay enabled.
struct BatchCaptionQueueEditLockPolicyTests {
    private static func item(_ phase: BatchCaptionQueueItemPhase, snapshot: Bool = false,
                             edited: Bool = false) -> BatchCaptionQueueItem {
        var item = BatchCaptionQueueItem(source: .photos("asset-\(UUID().uuidString)"), displayName: "Clip.mov")
        item.phase = phase
        item.hasProjectSnapshot = snapshot
        if edited { item.hasUserEdits = true }
        return item
    }

    @Test func completedAndNoSpeechItemsAreEditableEvenWhileActive() {
        for phase in [BatchCaptionQueueItemPhase.completed, .noSpeech] {
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase, snapshot: true), isActiveItem: false))
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase, snapshot: true), isActiveItem: true))
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase), isActiveItem: false))
        }
    }

    @Test func activeInFlightItemIsCompletelyLocked() {
        for phase in [BatchCaptionQueueItemPhase.preparing, .analyzing, .snapshotting, .exporting, .saving] {
            #expect(phase.isInFlight)
            #expect(!BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase, snapshot: true, edited: true), isActiveItem: true))
        }
    }

    @Test func notStartedItemsAreEditableWithOrWithoutAProject() {
        for phase in [BatchCaptionQueueItemPhase.ready, .paused, .failed] {
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase), isActiveItem: false))
            #expect(!BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase), isActiveItem: true),
                    "The worker's active card is being generated before its phase advances")
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase, snapshot: true), isActiveItem: false))
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(phase, edited: true), isActiveItem: false))
        }
    }

    @Test func staleInFlightPhaseOnAnInactiveItemIsEditable() {
        // A cold-recovered or superseded in-flight phase is not "being generated".
        #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(.analyzing), isActiveItem: false))
        #expect(BatchCaptionQueueEditLockPolicy.isEditable(Self.item(.analyzing, snapshot: true), isActiveItem: false))
    }

    @Test func presentationDecidesTheEditorLock() {
        let completed = Self.item(.completed, snapshot: true)
        let active = Self.item(.analyzing)
        let ready = Self.item(.ready)
        let items = [completed, active, ready]
        func locked(_ presentation: BatchCaptionQueueForegroundPresentation,
                    dismissed: Bool = false, opening: Bool = false, output: Bool = false) -> Bool {
            BatchCaptionQueueEditLockPolicy.isLocked(presentation: presentation, items: items,
                activeItemID: active.id, isPanelDismissed: dismissed, isForegroundOpening: opening,
                isOutputProcessing: output)
        }
        #expect(locked(.item(completed.id), output: true), "Explicit output runs keep the existing editor wait")
        #expect(!locked(.item(completed.id), dismissed: true, output: true))
        #expect(!locked(.none))
        #expect(locked(.processingPreview(active.id)))
        #expect(!locked(.item(completed.id)))
        #expect(locked(.item(active.id)))
        #expect(!locked(.item(ready.id)), "QSET019: an opened ready card keeps its menus enabled")
        #expect(!locked(.item(UUID())), "An orphaned document is not the queue's to lock")
        #expect(locked(.none, opening: true))
        #expect(locked(.item(completed.id), opening: true))
        #expect(!locked(.processingPreview(active.id), dismissed: true))
        #expect(!locked(.item(active.id), dismissed: true))
    }
}

struct BatchCaptionQueueSystemPausePolicyTests {
    @Test func onlyMemoryAndThermalPausesResumeAutomaticallyWithinTheAttemptBudget() {
        let limit = BatchCaptionQueueSystemPausePolicy.automaticResumeLimit
        #expect(BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.memoryPressure, attempts: 0))
        #expect(BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.thermalCritical, attempts: limit - 1))
        #expect(!BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.memoryPressure, attempts: limit))
        #expect(!BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.backgroundContinuationExpired, attempts: 0))
        #expect(!BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.backgroundWithoutGPU, attempts: 0))
        #expect(!BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(.stageBlocked, attempts: 0))
    }

    @Test func memoryResumeWaitsForNormalPressureAndNoShedding() {
        var conditions = BatchCaptionQueueSystemPausePolicy.Conditions()
        #expect(BatchCaptionQueueSystemPausePolicy.canResume(.memoryPressure, conditions: conditions))
        conditions.cacheSheddingLevel = 1
        #expect(!BatchCaptionQueueSystemPausePolicy.canResume(.memoryPressure, conditions: conditions))
        conditions.cacheSheddingLevel = 0
        conditions.memoryPressureStage = "warning"
        #expect(!BatchCaptionQueueSystemPausePolicy.canResume(.memoryPressure, conditions: conditions))
        conditions.memoryPressureStage = "normal"
        conditions.isBackgrounded = true
        #expect(!BatchCaptionQueueSystemPausePolicy.canResume(.memoryPressure, conditions: conditions))
    }

    @Test func thermalResumeWaitsBelowCritical() {
        var conditions = BatchCaptionQueueSystemPausePolicy.Conditions()
        conditions.thermalStateRawValue = ProcessInfo.ThermalState.critical.rawValue
        #expect(!BatchCaptionQueueSystemPausePolicy.canResume(.thermalCritical, conditions: conditions))
        conditions.thermalStateRawValue = ProcessInfo.ThermalState.serious.rawValue
        #expect(BatchCaptionQueueSystemPausePolicy.canResume(.thermalCritical, conditions: conditions))
        // Memory shedding does not gate a thermal resume and vice versa.
        conditions.cacheSheddingLevel = 2
        #expect(BatchCaptionQueueSystemPausePolicy.canResume(.thermalCritical, conditions: conditions))
        #expect(!BatchCaptionQueueSystemPausePolicy.canResume(.backgroundWithoutGPU, conditions: .init()))
    }
}
