import Foundation
import OSLog

private let interactionDiagnosticsLogger = Logger(
    subsystem: "com.taption.app",
    category: "InteractionDiagnostics"
)

final class InteractionDiagnosticsLogger: @unchecked Sendable {
    static let shared = InteractionDiagnosticsLogger(outputURL: InteractionDiagnosticsLogger.defaultOutputURL())

    private static let flushRecordThreshold = 8
    private static let flushInterval: TimeInterval = 1.0

    private let outputURL: URL
    private let clock: () -> Date
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private var pendingRecords: [AutomationLogRecord] = []
    private var lastFlushDate: Date
    private var nextSequence = 0

    init(outputURL: URL, clock: @escaping () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        self.lastFlushDate = clock()
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]
    }

    var logURL: URL {
        outputURL
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:], flush: Bool = false) {
        let now = clock()
        lock.lock()
        var resolvedFields = fields
        if resolvedFields["automation_session_id"] == nil {
            resolvedFields["automation_session_id"] = .string(AutomationLogSession.launchSessionID)
        }
        resolvedFields["log_sequence"] = .int(nextSequence)
        resolvedFields["process_uptime_ms"] = .int(Int((ProcessInfo.processInfo.systemUptime * 1000).rounded()))
        nextSequence += 1
        let record = AutomationLogRecord(
            event: event,
            timestamp: AutomationLogger.timestampString(from: now),
            fields: resolvedFields
        )
        pendingRecords.append(record)
        let shouldFlush = flush
            || pendingRecords.count >= Self.flushRecordThreshold
            || now.timeIntervalSince(lastFlushDate) >= Self.flushInterval
        if shouldFlush {
            flushLocked(now: now)
        }
        lock.unlock()
    }

    func flush() {
        lock.lock()
        flushLocked(now: clock())
        lock.unlock()
    }

    func discardBufferedRecords() {
        lock.lock()
        pendingRecords.removeAll(keepingCapacity: true)
        lastFlushDate = clock()
        lock.unlock()
    }

    func resetSilently() {
        lock.lock()
        pendingRecords.removeAll(keepingCapacity: true)
        nextSequence = 0
        lastFlushDate = clock()
        try? FileManager.default.removeItem(at: outputURL)
        lock.unlock()
    }

    static func defaultOutputURL() -> URL {
        if let override = ProcessInfo.processInfo.environment["AISS_INTERACTION_LOG_PATH"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: override)
        }

        return TaptionTemporaryWorkspace
            .automationLogDirectory()
            .appendingPathComponent("input.jsonl", isDirectory: false)
    }

    private func flushLocked(now: Date) {
        guard !pendingRecords.isEmpty else {
            lastFlushDate = now
            return
        }

        let records = pendingRecords
        pendingRecords.removeAll(keepingCapacity: true)

        do {
            try prepareDirectory()
            var data = Data()
            for record in records {
                var line = try encoder.encode(record)
                line.append(0x0A)
                data.append(line)
            }

            if FileManager.default.fileExists(atPath: outputURL.path) {
                let handle = try FileHandle(forWritingTo: outputURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: outputURL, options: .atomic)
            }
            lastFlushDate = now
        } catch {
            pendingRecords.insert(contentsOf: records, at: 0)
            #if DEBUG
            interactionDiagnosticsLogger.error("InteractionDiagnosticsLogger failed: \(error.localizedDescription, privacy: .public)")
            #endif
        }
    }

    private func prepareDirectory() throws {
        let directory = outputURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }
}
