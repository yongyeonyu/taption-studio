import Foundation
import OSLog
import os.signpost

/// Low-overhead, launch-gated diagnostics for the complete timeline pan path.
///
/// Production launches pay only the disabled guard. Interaction-performance
/// device runs emit signposts for every measured function and persist one JSONL
/// sample per 16 calls so diagnostics do not become the drag bottleneck.
nonisolated enum TimelineDragPerformanceTrace {
    nonisolated struct Token {
        let stage: String
        let startedUptime: TimeInterval
        let signpostID: OSSignpostID
        let persistsSample: Bool
    }

    private static let signpostLog = OSLog(
        subsystem: "com.taption.app",
        category: "TimelineDragPerformance"
    )
    private static let sampleStride = 16
    private static let counterLock = NSLock()
    nonisolated(unsafe) private static var nextSequence = 0

    static let isEnabled: Bool = {
        let environment = ProcessInfo.processInfo.environment
        if environment["TAPTION_TIMELINE_DRAG_TRACE"] == "1" {
            return true
        }
        return environment["TAPTION_BETA_DEVICE_TEST"] == "1"
            && environment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "interaction_performance"
    }()

    static func begin(_ stage: StaticString) -> Token? {
        guard isEnabled else { return nil }
        let stageName = String(describing: stage)
        let signpostID = OSSignpostID(log: signpostLog)
        let persistsSample: Bool
        counterLock.lock()
        let sequence = nextSequence
        nextSequence += 1
        persistsSample = sequence.isMultiple(of: sampleStride)
        counterLock.unlock()
        os_signpost(
            .begin,
            log: signpostLog,
            name: "TimelineDragStage",
            signpostID: signpostID,
            "%{public}@",
            stageName
        )
        return Token(
            stage: stageName,
            startedUptime: ProcessInfo.processInfo.systemUptime,
            signpostID: signpostID,
            persistsSample: persistsSample
        )
    }

    static func end(
        _ token: Token?,
        fields: [String: AutomationLogValue] = [:]
    ) {
        guard let token else { return }
        let elapsedMS = max(
            0,
            (ProcessInfo.processInfo.systemUptime - token.startedUptime) * 1_000
        )
        os_signpost(
            .end,
            log: signpostLog,
            name: "TimelineDragStage",
            signpostID: token.signpostID,
            "%{public}@ %.4fms",
            token.stage,
            elapsedMS
        )
        guard token.persistsSample else { return }
        var resolvedFields = fields
        resolvedFields["stage"] = .string(token.stage)
        resolvedFields["elapsed_ms"] = .double(elapsedMS)
        AutomationLogger.shared.log(
            "timeline_drag_function_sample",
            fields: resolvedFields
        )
    }
}
