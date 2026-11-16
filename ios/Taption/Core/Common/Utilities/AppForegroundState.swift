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
        var isBackground = false
        var isAnalysisPausedUntilActive = false
        var generation: UInt64 = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var isActive: Bool { state.withLock { $0.isActive } }
    var generation: UInt64 { state.withLock { $0.generation } }
    /// True only for scene phase `.background`. `.inactive` (Control Center,
    /// notification shade, app switcher peek) is still foreground: GPU work is
    /// permitted there, so it must not switch analysis to the CPU path.
    var isBackground: Bool { state.withLock { $0.isBackground } }
    var isAnalysisPausedUntilActive: Bool {
        state.withLock { $0.isAnalysisPausedUntilActive }
    }

    func update(isActive: Bool, isBackground: Bool = false) {
        state.withLock { current in
            current.isBackground = isBackground && !isActive
            if isActive {
                current.isAnalysisPausedUntilActive = false
            }
            guard current.isActive != isActive else { return }
            current.isActive = isActive
            current.generation &+= 1
        }
    }

    /// Finite background time expired: hold analysis at its next checkpoint
    /// instead of cancelling it. Cleared when the scene becomes active again.
    /// Ignored while active so a stale request cannot pause foreground work.
    func pauseAnalysisUntilActive() {
        state.withLock { current in
            guard !current.isActive else { return }
            current.isAnalysisPausedUntilActive = true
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

    /// Returns immediately unless analysis was paused by an expired background
    /// assertion; then waits for the foreground. Progress already published is
    /// kept, and the caller resumes from where it stopped.
    func waitWhileAnalysisPaused(
        pollNanoseconds: UInt64 = 500_000_000,
        shouldStop: () throws -> Void
    ) async throws {
        while isAnalysisPausedUntilActive {
            try shouldStop()
            try await Task.sleep(nanoseconds: pollNanoseconds)
        }
        try shouldStop()
    }
}
