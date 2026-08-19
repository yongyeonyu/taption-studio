import Testing
@testable import Taption

@MainActor
struct SubtitleMoveModeCoordinatorTests {
    @Test func trackpadFinishCommitsWhileModeIsStillActiveAndConsumesOnlyOnce() {
        let coordinator = SubtitleMoveModeCoordinator()
        var activeDuringFinish = false
        var finishCount = 0
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { true },
            advance: { _ in },
            finish: {
                activeDuringFinish = coordinator.isActive
                finishCount += 1
            },
            cancel: {}
        ))
        let previous = SubtitleMoveModePressID()
        let next = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: previous)
        coordinator.pressBegan(.next, pressID: next)
        _ = coordinator.pressEnded(.previous, pressID: previous)
        _ = coordinator.pressEnded(.next, pressID: next)

        #expect(coordinator.finishIfActive())
        #expect(activeDuringFinish)
        #expect(finishCount == 1)
        #expect(!coordinator.isActive)
        #expect(!coordinator.finishIfActive())
        #expect(finishCount == 1)
    }

    @Test func repeatScheduleAcceleratesAfterOneSecond() {
        #expect(SubtitleMoveModeRepeatSchedule.firstDelayNanoseconds == 500_000_000)
        #expect(
            SubtitleMoveModeRepeatSchedule.interval(
                afterElapsedNanoseconds: 999_999_999
            ) == 500_000_000
        )
        #expect(
            SubtitleMoveModeRepeatSchedule.interval(
                afterElapsedNanoseconds: 1_000_000_000
            ) == 250_000_000
        )
    }

    @Test func secondPressEntersAndReverseOrderExitConsumesBoth() {
        var begins = 0
        var advances: [SubtitleTransportMoveDirection] = []
        var finishes = 0
        var cancels = 0
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { begins += 1; return true },
            advance: { advances.append($0) },
            finish: { finishes += 1 },
            cancel: { cancels += 1 }
        ))

        let entryNext = SubtitleMoveModePressID()
        let entryPrevious = SubtitleMoveModePressID()
        coordinator.pressBegan(.next, pressID: entryNext)
        #expect(!coordinator.isActive)
        coordinator.pressBegan(.previous, pressID: entryPrevious)
        #expect(coordinator.isActive)
        #expect(begins == 1)
        #expect(coordinator.pressEnded(.next, pressID: entryNext))
        #expect(coordinator.pressEnded(.previous, pressID: entryPrevious))

        let exitPrevious = SubtitleMoveModePressID()
        let exitNext = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: exitPrevious)
        coordinator.pressBegan(.next, pressID: exitNext)
        #expect(!coordinator.isActive)
        #expect(finishes == 1)
        #expect(advances.isEmpty)
        #expect(coordinator.pressEnded(.previous, pressID: exitPrevious))
        #expect(coordinator.pressEnded(.next, pressID: exitNext))
        #expect(cancels == 0)
    }

    @Test func activeQuickPressAdvancesOnceOnRelease() {
        var advances: [SubtitleTransportMoveDirection] = []
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { true },
            advance: { advances.append($0) },
            finish: {},
            cancel: {}
        ))

        let entryPrevious = SubtitleMoveModePressID()
        let entryNext = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: entryPrevious)
        coordinator.pressBegan(.next, pressID: entryNext)
        #expect(coordinator.pressEnded(.previous, pressID: entryPrevious))
        #expect(coordinator.pressEnded(.next, pressID: entryNext))
        let movePrevious = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: movePrevious)
        #expect(coordinator.pressEnded(.previous, pressID: movePrevious))
        #expect(advances == [.previous])
        coordinator.cancel()
    }

    @Test func oppositeEntryAndExitOrderIsAlsoConsumedWithoutAdvance() {
        var begins = 0
        var advances: [SubtitleTransportMoveDirection] = []
        var finishes = 0
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { begins += 1; return true },
            advance: { advances.append($0) },
            finish: { finishes += 1 },
            cancel: {}
        ))

        let entryPrevious = SubtitleMoveModePressID()
        let entryNext = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: entryPrevious)
        coordinator.pressBegan(.next, pressID: entryNext)
        #expect(coordinator.pressEnded(.next, pressID: entryNext))
        #expect(coordinator.pressEnded(.previous, pressID: entryPrevious))
        #expect(coordinator.isActive)

        let exitNext = SubtitleMoveModePressID()
        let exitPrevious = SubtitleMoveModePressID()
        coordinator.pressBegan(.next, pressID: exitNext)
        coordinator.pressBegan(.previous, pressID: exitPrevious)
        #expect(coordinator.pressEnded(.previous, pressID: exitPrevious))
        #expect(coordinator.pressEnded(.next, pressID: exitNext))
        #expect(!coordinator.isActive)
        #expect(begins == 1)
        #expect(finishes == 1)
        #expect(advances.isEmpty)
    }

    @Test func repeatedCancellationCancelsOneActiveSessionOnce() {
        var cancelCount = 0
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { true },
            advance: { _ in },
            finish: {},
            cancel: { cancelCount += 1 }
        ))

        let previous = SubtitleMoveModePressID()
        let next = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: previous)
        coordinator.pressBegan(.next, pressID: next)
        coordinator.cancel()
        coordinator.cancel()

        #expect(!coordinator.isActive)
        #expect(cancelCount == 1)
    }

    @Test func inactiveSinglePressIsNotConsumedAndCancelIsFailSafe() {
        var cancelCount = 0
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { false },
            advance: { _ in },
            finish: {},
            cancel: { cancelCount += 1 }
        ))

        let singlePrevious = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: singlePrevious)
        #expect(!coordinator.pressEnded(.previous, pressID: singlePrevious))
        let chordPrevious = SubtitleMoveModePressID()
        let chordNext = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: chordPrevious)
        coordinator.pressBegan(.next, pressID: chordNext)
        #expect(!coordinator.isActive)
        #expect(coordinator.pressEnded(.previous, pressID: chordPrevious))
        #expect(coordinator.pressEnded(.next, pressID: chordNext))
        coordinator.cancel()
        #expect(cancelCount == 0)
    }

    @Test func interruptionConsumesLateReleaseWithoutPoisoningFreshPress() {
        var cancelCount = 0
        let coordinator = SubtitleMoveModeCoordinator()
        coordinator.update(actions: SubtitleMoveModeActionSet(
            begin: { true },
            advance: { _ in },
            finish: {},
            cancel: { cancelCount += 1 }
        ))

        let entryPrevious = SubtitleMoveModePressID()
        let entryNext = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: entryPrevious)
        coordinator.pressBegan(.next, pressID: entryNext)
        #expect(coordinator.pressEnded(.previous, pressID: entryPrevious))
        #expect(coordinator.pressEnded(.next, pressID: entryNext))

        let interruptedPress = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: interruptedPress)
        coordinator.cancel()
        #expect(cancelCount == 1)
        #expect(coordinator.pressEnded(.previous, pressID: interruptedPress))

        let freshPress = SubtitleMoveModePressID()
        coordinator.pressBegan(.previous, pressID: freshPress)
        #expect(!coordinator.pressEnded(.previous, pressID: freshPress))
    }
}
