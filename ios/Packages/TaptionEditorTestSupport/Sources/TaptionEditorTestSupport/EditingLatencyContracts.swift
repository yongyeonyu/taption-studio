import Foundation

public enum EditingLatencyMatrixCatalog {
    public static let caseIDs = [
        "A1", "A2", "A3", "A4",
        "B1", "B2", "B3", "B4", "B5",
        "C1", "C2", "C3", "C4",
        "D1", "D2", "D3", "D4",
        "E1", "E2", "E3", "E4", "E5", "E6", "E7", "E8", "E9",
        "F1", "F2", "F3", "F4", "F5",
        "G1", "G2",
        "I1", "I2", "I3", "I4",
        "H1", "H2"
    ]
}

public struct EditingLatencyCounterSnapshot: Equatable, Sendable {
    public let bodyEvalCount: Int
    public let bodyEvalCountsBySurface: [String: Int]
    public let mainHopCount: Int
    public let allocatedMainHopCount: Int

    public init(
        bodyEvalCount: Int,
        bodyEvalCountsBySurface: [String: Int],
        mainHopCount: Int,
        allocatedMainHopCount: Int
    ) {
        self.bodyEvalCount = bodyEvalCount
        self.bodyEvalCountsBySurface = bodyEvalCountsBySurface
        self.mainHopCount = mainHopCount
        self.allocatedMainHopCount = allocatedMainHopCount
    }

    public static let empty = Self(
        bodyEvalCount: 0,
        bodyEvalCountsBySurface: [:],
        mainHopCount: 0,
        allocatedMainHopCount: 0
    )

    public var topBodyEvalSurface: String {
        bodyEvalCountsBySurface.max { lhs, rhs in
            if lhs.value == rhs.value { return lhs.key > rhs.key }
            return lhs.value < rhs.value
        }?.key ?? "none"
    }

    public var bodyEvalCountsSummary: String {
        let entries = bodyEvalCountsBySurface.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }
        guard !entries.isEmpty else { return "none" }
        return entries
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: ",")
    }

    public func delta(since baseline: Self) -> Self {
        let surfaces = Set(bodyEvalCountsBySurface.keys)
            .union(baseline.bodyEvalCountsBySurface.keys)
        let bodyEvalDelta = Dictionary(
            uniqueKeysWithValues: surfaces.compactMap { surface in
                let count = max(
                    0,
                    bodyEvalCountsBySurface[surface, default: 0]
                        - baseline.bodyEvalCountsBySurface[surface, default: 0]
                )
                return count > 0 ? (surface, count) : nil
            }
        )
        return Self(
            bodyEvalCount: bodyEvalDelta.values.reduce(0, +),
            bodyEvalCountsBySurface: bodyEvalDelta,
            mainHopCount: max(0, mainHopCount - baseline.mainHopCount),
            allocatedMainHopCount: max(
                0,
                allocatedMainHopCount - baseline.allocatedMainHopCount
            )
        )
    }
}

public struct EditingLatencyCounterAccumulator: Equatable, Sendable {
    public private(set) var bodyEvalCountsBySurface: [String: Int] = [:]
    public private(set) var mainHopCount = 0
    public private(set) var allocatedMainHopCount = 0

    public init() {}

    public mutating func recordReactiveBodyEval(surface: String) {
        bodyEvalCountsBySurface[surface, default: 0] += 1
    }

    public mutating func recordMainHop(allocated: Bool) {
        mainHopCount += 1
        if allocated { allocatedMainHopCount += 1 }
    }

    public var snapshot: EditingLatencyCounterSnapshot {
        EditingLatencyCounterSnapshot(
            bodyEvalCount: bodyEvalCountsBySurface.values.reduce(0, +),
            bodyEvalCountsBySurface: bodyEvalCountsBySurface,
            mainHopCount: mainHopCount,
            allocatedMainHopCount: allocatedMainHopCount
        )
    }
}

public struct EditingLatencyDistributionSummary: Equatable, Sendable {
    public let sampleCount: Int
    public let p50Milliseconds: Double
    public let p95Milliseconds: Double
    public let maximumMilliseconds: Double

    public init(
        sampleCount: Int,
        p50Milliseconds: Double,
        p95Milliseconds: Double,
        maximumMilliseconds: Double
    ) {
        self.sampleCount = sampleCount
        self.p50Milliseconds = p50Milliseconds
        self.p95Milliseconds = p95Milliseconds
        self.maximumMilliseconds = maximumMilliseconds
    }

    public static func make(samplesMS: [Double]) -> Self {
        let sorted = samplesMS.filter { $0.isFinite && $0 >= 0 }.sorted()
        return Self(
            sampleCount: sorted.count,
            p50Milliseconds: percentile(sorted, fraction: 0.50),
            p95Milliseconds: percentile(sorted, fraction: 0.95),
            maximumMilliseconds: rounded(sorted.last ?? 0)
        )
    }

    private static func percentile(_ sorted: [Double], fraction: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let rank = Int(ceil(Double(sorted.count) * min(1, max(0, fraction)))) - 1
        return rounded(sorted[min(sorted.count - 1, max(0, rank))])
    }

    private static func rounded(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

/// Resolves the presentation boundary without charging the next refresh.
public enum EditingLatencyDisplayCommitTimestampPolicy {
    public static func resolvedTimestamp(
        timestamp: TimeInterval,
        targetTimestamp: TimeInterval
    ) -> TimeInterval {
        if timestamp.isFinite, timestamp >= 0 {
            return timestamp
        }
        return targetTimestamp.isFinite && targetTimestamp >= 0
            ? targetTimestamp
            : 0
    }
}

public enum EditingLatencyTierBWarmupPolicy {
    public static func requiresManualBaselineSeed(warmupSampleCount: Int) -> Bool {
        warmupSampleCount <= 0
    }
}

public struct EditingLatencyPresentedGenerationObservation: Equatable, Sendable {
    public let source: String
    public let generation: UInt64
    public let inputPublicationGeneration: UInt64?
    public let presentedUptime: TimeInterval?

    public init(
        source: String,
        generation: UInt64,
        inputPublicationGeneration: UInt64? = nil,
        presentedUptime: TimeInterval? = nil
    ) {
        self.source = source
        self.generation = generation
        self.inputPublicationGeneration = inputPublicationGeneration
        self.presentedUptime = presentedUptime
    }
}

public enum EditingLatencyPresentedGenerationPolicy {
    public static func acknowledges(
        baseline: EditingLatencyPresentedGenerationObservation?,
        observed: EditingLatencyPresentedGenerationObservation?,
        inputStartedUptime: TimeInterval,
        lastAcknowledgedGeneration: UInt64?,
        expectedInputPublicationGeneration: UInt64?
    ) -> Bool {
        guard let baseline,
              let observed,
              let expectedInputPublicationGeneration,
              let baselineInputPublicationGeneration = baseline.inputPublicationGeneration,
              !baseline.source.isEmpty,
              observed.source == baseline.source,
              observed.generation > baseline.generation,
              expectedInputPublicationGeneration > baselineInputPublicationGeneration,
              observed.inputPublicationGeneration == expectedInputPublicationGeneration,
              lastAcknowledgedGeneration.map({ observed.generation > $0 }) ?? true else {
            return false
        }
        if let presentedUptime = observed.presentedUptime {
            return presentedUptime.isFinite && presentedUptime >= inputStartedUptime
        }
        return true
    }
}

public enum EditingLatencyPresentationAcceptancePolicy {
    public static func passes(
        p95Milliseconds: Double,
        maximumMilliseconds: Double,
        displayFrameBudgetMilliseconds: Double,
        stallBudgetMilliseconds: Double,
        timeoutCount: Int,
        overBudgetCount: Int = 0,
        generationMatched: Bool = true
    ) -> Bool {
        p95Milliseconds.isFinite
            && maximumMilliseconds.isFinite
            && p95Milliseconds <= displayFrameBudgetMilliseconds
            && maximumMilliseconds <= stallBudgetMilliseconds
            && timeoutCount == 0
            && overBudgetCount == 0
            && generationMatched
    }
}
