import CoreGraphics
import Foundation

/// Shared temporal state for the playhead-handle and two-finger slice paths.
///
/// There are two deliberate catches:
/// - the target band's 50% point, where a 0.5-second dwell promotes to the
///   destructive edge;
/// - the common playhead center while reversing direction, where a 0.5-second
///   dwell is required before the opposite edit can begin. Releasing at the
///   center always resolves to a no-op.
nonisolated struct PlayheadSliceTemporalDetentState: Equatable, Sendable {
    static let dwellDuration: TimeInterval = 0.5

    private(set) var direction = 0
    private(set) var caughtAt: TimeInterval?
    private(set) var centerCaughtAt: TimeInterval?
    private(set) var pendingDirection = 0

    var isSplitDwellActive: Bool {
        caughtAt != nil
    }

    var isCenterDwellActive: Bool {
        centerCaughtAt != nil
    }

    mutating func resolve(
        rawOffsetY: CGFloat,
        splitOffsetY: CGFloat,
        deleteOffsetY: CGFloat,
        now: TimeInterval
    ) -> CGFloat {
        guard rawOffsetY.isFinite,
              splitOffsetY.isFinite,
              deleteOffsetY.isFinite else {
            reset()
            return 0
        }

        let sign = Self.sign(of: rawOffsetY)
        let splitTravel = abs(splitOffsetY)
        guard splitTravel > 0 else {
            reset()
            return rawOffsetY
        }

        if centerCaughtAt != nil {
            return resolveCenterDwell(
                rawOffsetY: rawOffsetY,
                sign: sign,
                splitOffsetY: splitOffsetY,
                deleteOffsetY: deleteOffsetY,
                now: now
            )
        }

        if direction == 0 {
            guard sign != 0 else { return 0 }
            direction = sign
        } else if sign == 0 || sign != direction {
            beginCenterDwell(pendingDirection: sign, now: now)
            return 0
        }

        return resolveDirectionalDwell(
            rawOffsetY: rawOffsetY,
            splitOffsetY: splitOffsetY,
            deleteOffsetY: deleteOffsetY,
            now: now
        )
    }

    func splitDwellRemaining(at now: TimeInterval) -> TimeInterval? {
        guard let caughtAt else { return nil }
        return max(0, Self.dwellDuration - max(0, now - caughtAt))
    }

    func centerDwellRemaining(at now: TimeInterval) -> TimeInterval? {
        guard let centerCaughtAt else { return nil }
        return max(0, Self.dwellDuration - max(0, now - centerCaughtAt))
    }

    /// Exactly one catch can be active. Exposing the active deadline lets both
    /// UIKit and SwiftUI promote a stationary finger without waiting for a new
    /// move callback.
    func activeDwellRemaining(at now: TimeInterval) -> TimeInterval? {
        splitDwellRemaining(at: now) ?? centerDwellRemaining(at: now)
    }

    mutating func reset() {
        direction = 0
        caughtAt = nil
        centerCaughtAt = nil
        pendingDirection = 0
    }

    private mutating func resolveCenterDwell(
        rawOffsetY: CGFloat,
        sign: Int,
        splitOffsetY: CGFloat,
        deleteOffsetY: CGFloat,
        now: TimeInterval
    ) -> CGFloat {
        guard let centerCaughtAt else { return 0 }
        if sign != 0 {
            pendingDirection = sign
        }
        guard sign != 0,
              now - centerCaughtAt >= Self.dwellDuration else {
            return 0
        }

        direction = sign
        self.centerCaughtAt = nil
        pendingDirection = 0
        caughtAt = nil
        return resolveDirectionalDwell(
            rawOffsetY: rawOffsetY,
            splitOffsetY: splitOffsetY,
            deleteOffsetY: deleteOffsetY,
            now: now
        )
    }

    private mutating func resolveDirectionalDwell(
        rawOffsetY: CGFloat,
        splitOffsetY: CGFloat,
        deleteOffsetY: CGFloat,
        now: TimeInterval
    ) -> CGFloat {
        let rawTravel = abs(rawOffsetY)
        let splitTravel = abs(splitOffsetY)
        guard rawTravel >= splitTravel else {
            caughtAt = nil
            return rawOffsetY
        }
        guard let caughtAt else {
            self.caughtAt = now
            return splitOffsetY
        }
        guard now - caughtAt >= Self.dwellDuration else {
            return splitOffsetY
        }
        return direction > 0
            ? max(rawOffsetY, deleteOffsetY)
            : min(rawOffsetY, deleteOffsetY)
    }

    private mutating func beginCenterDwell(pendingDirection: Int, now: TimeInterval) {
        caughtAt = nil
        centerCaughtAt = now
        self.pendingDirection = pendingDirection
    }

    private static func sign(of value: CGFloat) -> Int {
        value == 0 ? 0 : (value > 0 ? 1 : -1)
    }
}
