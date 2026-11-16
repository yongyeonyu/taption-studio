import Combine
import Foundation

struct SubtitleMoveModeActionSet {
    let begin: () -> Bool
    let advance: (SubtitleTransportMoveDirection) -> Void
    let finish: () -> Void
    let cancel: () -> Void
}

struct SubtitleMoveModePressID: Hashable, Sendable {
    private let rawValue: UUID

    init() {
        rawValue = UUID()
    }
}

nonisolated enum SubtitleMoveModeRepeatSchedule {
    static let firstDelayNanoseconds: UInt64 = 500_000_000
    static let accelerationThresholdNanoseconds: UInt64 = 1_000_000_000
    static let normalIntervalNanoseconds: UInt64 = 500_000_000
    static let acceleratedIntervalNanoseconds: UInt64 = 250_000_000

    static func interval(afterElapsedNanoseconds elapsedNanoseconds: UInt64) -> UInt64 {
        elapsedNanoseconds >= accelerationThresholdNanoseconds
            ? acceleratedIntervalNanoseconds
            : normalIntervalNanoseconds
    }
}

/// Owns the transient shared chord state for the special-area subtitle move
/// mode. It deliberately has no document or subtitle state; the existing
/// gesture manager remains the only frame/document owner.
@MainActor
final class SubtitleMoveModeCoordinator: ObservableObject {
    @Published private(set) var isActive = false {
        didSet {
            // Observation only: the hands-on tutorial counts entries into move mode.
            guard isActive != oldValue else { return }
            HelpPracticeSignalLedger.shared.recordSubtitleMoveMode(isActive: isActive)
        }
    }

    private var actions: SubtitleMoveModeActionSet?
    private var heldPresses: [SubtitleMoveModePressID: SubtitleTransportMoveDirection] = [:]
    private var consumedPressIDs: Set<SubtitleMoveModePressID> = []
    private var didAdvancePressIDs: Set<SubtitleMoveModePressID> = []
    private var repeatTasks: [SubtitleMoveModePressID: Task<Void, Never>] = [:]

    func update(actions: SubtitleMoveModeActionSet?) {
        if actions == nil, isActive || !heldPresses.isEmpty {
            cancel()
        }
        self.actions = actions
    }

    func pressBegan(
        _ direction: SubtitleTransportMoveDirection,
        pressID: SubtitleMoveModePressID
    ) {
        guard let actions else { return }
        heldPresses[pressID] = direction
        let heldDirections = Set(heldPresses.values)

        if isActive {
            if heldDirections.count > 1 {
                consumedPressIDs.formUnion(heldPresses.keys)
                _ = finishIfActive()
                return
            }
            consumedPressIDs.insert(pressID)
            startRepeat(for: direction, pressID: pressID)
            return
        }

        guard heldDirections.count > 1 else { return }
        guard actions.begin() else {
            // Fail closed: the recognized two-button chord is consumed even
            // when no playhead subtitle exists, so neither release leaks into
            // normal previous/next navigation.
            consumedPressIDs.formUnion(heldPresses.keys)
            return
        }
        consumedPressIDs.formUnion(heldPresses.keys)
        // The entry chord itself is consumed and never acts directionally.
        didAdvancePressIDs.formUnion(heldPresses.keys)
        isActive = true
    }

    /// Commits the current preview before releasing input/UI ownership. The
    /// return value lets the trackpad consume a single tap without seeking.
    @discardableResult
    func finishIfActive() -> Bool {
        guard isActive, let actions else { return false }
        consumedPressIDs.formUnion(heldPresses.keys)
        cancelRepeats()
        actions.finish()
        isActive = false
        return true
    }

    func pressEnded(
        _ direction: SubtitleTransportMoveDirection,
        pressID: SubtitleMoveModePressID
    ) -> Bool {
        let resolvedDirection = heldPresses.removeValue(forKey: pressID) ?? direction
        cancelRepeat(for: pressID)
        let wasConsumed = consumedPressIDs.remove(pressID) != nil
        if wasConsumed, isActive, !didAdvancePressIDs.contains(pressID) {
            actions?.advance(resolvedDirection)
        }
        didAdvancePressIDs.remove(pressID)
        return wasConsumed
    }

    func cancel() {
        cancelRepeats()
        if isActive {
            actions?.cancel()
        }
        isActive = false
        // Preserve only the identities of in-flight consumed presses. A late
        // release after app interruption must not leak into normal navigation,
        // while a new physical press receives a fresh identity and stays valid.
        consumedPressIDs.formUnion(heldPresses.keys)
        heldPresses.removeAll()
        didAdvancePressIDs.removeAll()
    }

    private func startRepeat(
        for direction: SubtitleTransportMoveDirection,
        pressID: SubtitleMoveModePressID
    ) {
        repeatTasks[pressID]?.cancel()
        repeatTasks[pressID] = Task { @MainActor [weak self] in
            let startedUptime = ProcessInfo.processInfo.systemUptime
            try? await Task.sleep(
                nanoseconds: SubtitleMoveModeRepeatSchedule.firstDelayNanoseconds
            )
            guard let self, !Task.isCancelled else { return }
            while !Task.isCancelled {
                guard self.isActive, self.heldPresses[pressID] == direction else {
                    return
                }
                self.actions?.advance(direction)
                self.didAdvancePressIDs.insert(pressID)
                let elapsedNanoseconds = UInt64(
                    max(
                        0,
                        (ProcessInfo.processInfo.systemUptime - startedUptime)
                            * 1_000_000_000
                    )
                )
                let interval = SubtitleMoveModeRepeatSchedule.interval(
                    afterElapsedNanoseconds: elapsedNanoseconds
                )
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    private func cancelRepeat(for pressID: SubtitleMoveModePressID) {
        repeatTasks.removeValue(forKey: pressID)?.cancel()
    }

    private func cancelRepeats() {
        repeatTasks.values.forEach { $0.cancel() }
        repeatTasks.removeAll()
    }
}

extension SubtitleMoveModeCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleMoveModeCoordinator.isActive,
            \SubtitleMoveModeCoordinator._isActive
        ]
    }
}
