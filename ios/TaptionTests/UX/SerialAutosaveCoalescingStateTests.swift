import Testing
@testable import Taption

struct SerialAutosaveCoalescingStateTests {
    @Test func FirstRequestRunsImmediately() {
        var state = SerialAutosaveCoalescingState()
        #expect(state.requestSave() == .run)
        #expect(state.isInFlight)
        #expect(!state.hasPendingRerun)
    }

    @Test func RequestWhileInFlightCoalescesInsteadOfStartingASecondSave() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave() // .run — now in flight

        // No matter how many edits arrive during the save, none start a second
        // concurrent save; they collapse into one pending re-run.
        #expect(state.requestSave() == .coalesceIntoPending)
        #expect(state.requestSave() == .coalesceIntoPending)
        #expect(state.requestSave() == .coalesceIntoPending)
        #expect(state.isInFlight)
        #expect(state.hasPendingRerun)
    }

    @Test func FinishReschedulesExactlyOnceWhenEditsArrivedDuringTheSave() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()
        _ = state.requestSave() // coalesced
        _ = state.requestSave() // coalesced

        // One reschedule for the whole coalesced batch.
        #expect(state.finishSave())
        #expect(!state.isInFlight)
        #expect(!state.hasPendingRerun)
    }

    @Test func FinishWithoutPendingEditsDoesNotReschedule() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()

        #expect(!state.finishSave())
        #expect(!state.isInFlight)
    }

    @Test func RescheduledSaveRunsAgainThenSettlesWhenIdle() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()   // run
        _ = state.requestSave()   // coalesced
        #expect(state.finishSave()) // reschedule

        // The rescheduled save runs...
        #expect(state.requestSave() == .run)
        // ...and with no further edits, finishing settles to idle (no loop).
        #expect(!state.finishSave())
        #expect(!state.isInFlight)
        #expect(!state.hasPendingRerun)
    }

    @Test func AtMostOneSaveIsEverInFlight() {
        var state = SerialAutosaveCoalescingState()
        var concurrentRuns = 0
        var maxConcurrent = 0

        // Simulate interleaved requests/finishes; a `.run` means a save started.
        func request() {
            if state.requestSave() == .run {
                concurrentRuns += 1
                maxConcurrent = max(maxConcurrent, concurrentRuns)
            }
        }
        func finish() {
            concurrentRuns -= 1
            if state.finishSave() { request() }
        }

        request(); request(); request() // 1 run + 2 coalesced
        finish()                        // reschedules -> 1 run
        request()                       // coalesced
        finish()                        // reschedules -> 1 run
        finish()                        // idle

        #expect(maxConcurrent == 1)
        #expect(!state.isInFlight)
    }

    @MainActor
    @Test func InstantAutosaveDebounceDefaultsToHalfASecond() {
        #expect(ContentViewModel(previewMode: true).subtitleAutosaveDebounceInterval == 0.5)
    }
}
