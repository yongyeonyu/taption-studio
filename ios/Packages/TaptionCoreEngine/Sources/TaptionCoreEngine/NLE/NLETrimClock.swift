import Foundation

/// Visual space includes retained trims. Media time, frame numbers, playback
/// and export only count kept frames. Ordinary gaps still advance both clocks.
public struct NLETrimClock: Equatable, Sendable {
    public struct Span: Equatable, Sendable {
        public let id: String
        public let frame: Int
        public let visual: Range<Int>
    }

    public static let identity = Self(ordered: [])
    public let spans: [Span]
    public var isIdentity: Bool { spans.isEmpty }
    public var omittedCount: Int { spans.last.map { $0.visual.upperBound - $0.frame } ?? 0 }

    /// IDs are project-stable across save, load, undo and clip movement. Only a
    /// *deleted* clip minted by this edit is a trim. Regular hides stay folded.
    public static func isTrimID(_ id: String) -> Bool {
        id.hasPrefix("trimmed-") && UUID(uuidString: String(id.dropFirst(8))) != nil
    }

    public init(ordered: [(id: String, frame: Int, count: Int)]) {
        var result: [Span] = []
        var offset = 0
        for item in ordered where item.frame >= 0 && item.count > 0 {
            let (start, overflow) = item.frame.addingReportingOverflow(offset)
            guard !overflow, start <= Int.max - item.count,
                  start >= (result.last?.visual.upperBound ?? 0) else { continue }
            result.append(Span(id: item.id, frame: item.frame, visual: start..<(start + item.count)))
            offset += item.count
        }
        spans = result
    }

    /// A join has two screen edges. A start/tick belongs to the following
    /// clip. A half-open end belongs to the preceding clip.
    public func visual(_ frame: Int, end: Bool = false) -> Int {
        var lo = 0, hi = spans.count
        while lo < hi {
            let m = (lo + hi) / 2
            if spans[m].frame < frame || (!end && spans[m].frame == frame) {
                lo = m + 1
            } else { hi = m }
        }
        guard lo > 0 else { return frame }
        let prev = spans[lo - 1]
        let (result, overflow) = frame.addingReportingOverflow(prev.visual.upperBound - prev.frame)
        return overflow ? Int.max : result
    }

    /// Fractional playback still advances smoothly within a kept run.
    public func visualPosition(_ value: Double) -> Double {
        guard !isIdentity, value.isFinite, value >= 0, value < Double(Int.max) else { return value }
        let frame = Int(value)
        return value + Double(visual(frame) - frame)
    }

    public func media(_ visualFrame: Int) -> Int {
        var lo = 0, hi = spans.count
        while lo < hi {
            let m = (lo + hi) / 2
            if spans[m].visual.lowerBound <= visualFrame { lo = m + 1 } else { hi = m }
        }
        guard lo > 0 else { return visualFrame }
        let prev = spans[lo - 1]
        return prev.frame + max(0, visualFrame - prev.visual.upperBound)
    }

    /// The last edge of trailing trim belongs to no following clip.
    public func tick(_ frame: Int, total: Int) -> Int? {
        guard frame >= 0, frame <= total else { return nil }
        if frame == total, spans.last?.frame == total { return nil }
        return visual(frame)
    }
}
