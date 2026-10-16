import CoreGraphics
import Foundation

/// Turns individual touch events into a `HelpPracticeSession`. UIKit-free so the
/// practice-pad tests can drive it with synthetic touches.
///
/// A session starts with the first finger down and ends when the last finger
/// lifts. Fingers are numbered in the order they landed.
nonisolated struct HelpPracticeSessionRecorder: Equatable, Sendable {
    private var activeIDs: [Int] = []
    private var activePoints: [Int: CGPoint] = [:]
    private(set) var session: HelpPracticeSession?

    init() {}

    var isActive: Bool { !activeIDs.isEmpty }

    private mutating func appendFrame(time: TimeInterval) {
        let points = activeIDs.compactMap { activePoints[$0] }
        guard !points.isEmpty else { return }
        session?.frames.append(HelpPracticeFrame(time: time, points: points))
    }

    mutating func touchBegan(id: Int, at point: CGPoint, time: TimeInterval) {
        if activeIDs.isEmpty {
            session = HelpPracticeSession(frames: [])
        }
        guard !activeIDs.contains(id) else { return }
        activeIDs.append(id)
        activePoints[id] = point
        appendFrame(time: time)
    }

    mutating func touchMoved(id: Int, to point: CGPoint, time: TimeInterval) {
        guard activeIDs.contains(id) else { return }
        activePoints[id] = point
        appendFrame(time: time)
    }

    /// Returns the finished session when the last finger lifts.
    @discardableResult
    mutating func touchEnded(id: Int, at point: CGPoint, time: TimeInterval) -> HelpPracticeSession? {
        guard activeIDs.contains(id) else { return nil }
        let isLast = activeIDs.count == 1
        // While other fingers are still down, a lift adds no frame: its position
        // equals its last move, and pairing it with the other fingers' older
        // positions would invent a pinch or a shift.
        if isLast {
            activePoints[id] = point
            appendFrame(time: time)
        }
        activeIDs.removeAll { $0 == id }
        activePoints[id] = nil
        guard activeIDs.isEmpty else { return nil }
        session?.endTime = time
        return session
    }

    /// The system took the touches away (for example an incoming call).
    mutating func cancel() {
        activeIDs = []
        activePoints = [:]
        session = nil
    }
}
