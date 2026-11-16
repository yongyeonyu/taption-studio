import Foundation
import os

/// Thread-safe mirror of whether the app scene is active, readable from
/// detached analysis work. The scene-phase handler in `ContentView` is the
/// only writer. `generation` advances on every transition so a worker can tell
/// that the app left the foreground while an attempt was running (REL1116ALL).
nonisolated final class AppForegroundState: @unchecked Sendable {
    static let shared = AppForegroundState()

    private struct State {
        var isActive = true
        var generation: UInt64 = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var isActive: Bool { state.withLock { $0.isActive } }
    var generation: UInt64 { state.withLock { $0.generation } }

    func update(isActive: Bool) {
        state.withLock { current in
            guard current.isActive != isActive else { return }
            current.isActive = isActive
            current.generation &+= 1
        }
    }

    /// Polls until the scene is active again. `shouldStop` is checked before
    /// every sleep so a cancelled run never waits for the foreground.
    func waitUntilActive(
        pollNanoseconds: UInt64 = 500_000_000,
        shouldStop: () throws -> Void
    ) async throws {
        while !isActive {
            try shouldStop()
            try await Task.sleep(nanoseconds: pollNanoseconds)
        }
        try shouldStop()
    }
}
