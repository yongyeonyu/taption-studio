import Testing
@testable import Taption

struct SerialAutosaveCoalescingStateTests {
    /// Owner 2026-07-25: mid-editing debounced durable saves collided with cut
    /// gestures on device (07-25 iPad log: `subtitle_autosave_*` interleaved with
    /// `clip_split`/`clip_adjust`, stutter → full stall). Automatic durable saves
    /// now happen when the app leaves the foreground, not while editing.
    @Test func midEditingDebounceIsOffByDefault() {
        #expect(!SubtitleAutosaveDebouncePolicy.defaultUsesMidEditingDebounce)
        #expect(!SubtitleAutosaveDebouncePolicy.usesMidEditingDebounce)
    }

    @Test func FirstRequestRunsImmediately() {
        var state = SerialAutosaveCoalescingState()
        let request = state.requestSave()
        #expect(request == .run)
        #expect(state.isInFlight)
        #expect(!state.hasPendingRerun)
    }

    @Test func RequestWhileInFlightCoalescesInsteadOfStartingASecondSave() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave() // .run — now in flight

        // No matter how many edits arrive during the save, none start a second
        // concurrent save; they collapse into one pending re-run.
        let firstCoalescedRequest = state.requestSave()
        let secondCoalescedRequest = state.requestSave()
        let thirdCoalescedRequest = state.requestSave()
        #expect(firstCoalescedRequest == .coalesceIntoPending)
        #expect(secondCoalescedRequest == .coalesceIntoPending)
        #expect(thirdCoalescedRequest == .coalesceIntoPending)
        #expect(state.isInFlight)
        #expect(state.hasPendingRerun)
    }

    @Test func FinishReschedulesExactlyOnceWhenEditsArrivedDuringTheSave() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()
        _ = state.requestSave() // coalesced
        _ = state.requestSave() // coalesced

        // One reschedule for the whole coalesced batch.
        let shouldReschedule = state.finishSave()
        #expect(shouldReschedule)
        #expect(!state.isInFlight)
        #expect(!state.hasPendingRerun)
    }

    @Test func FinishWithoutPendingEditsDoesNotReschedule() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()

        let shouldReschedule = state.finishSave()
        #expect(!shouldReschedule)
        #expect(!state.isInFlight)
    }

    @Test func RescheduledSaveRunsAgainThenSettlesWhenIdle() {
        var state = SerialAutosaveCoalescingState()
        _ = state.requestSave()   // run
        _ = state.requestSave()   // coalesced
        let shouldReschedule = state.finishSave()
        #expect(shouldReschedule)

        // The rescheduled save runs...
        let rescheduledRequest = state.requestSave()
        #expect(rescheduledRequest == .run)
        // ...and with no further edits, finishing settles to idle (no loop).
        let shouldLoopAgain = state.finishSave()
        #expect(!shouldLoopAgain)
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
