import Foundation
import OSLog

private let interactionDiagnosticsLogger = Logger(
    subsystem: "com.taption.studio",
    category: "InteractionDiagnostics"
)

final class InteractionDiagnosticsLogger: @unchecked Sendable {
    static let shared = InteractionDiagnosticsLogger(outputURL: InteractionDiagnosticsLogger.defaultOutputURL())

    private static let flushRecordThreshold = 8
    private static let flushInterval: TimeInterval = 1.0
    static let hotPathMinimumSampleInterval: TimeInterval = 0.1

    private let outputURL: URL
    private let clock: () -> Date
    private let lock = NSLock()
    private let writeQueue = DispatchQueue(label: "com.taption.studio.interaction-diagnostics-writer")
    private let encoder: JSONEncoder
    private var pendingRecords: [AutomationLogRecord] = []
    private var hotPathLastSampleUptimeByKey: [String: TimeInterval] = [:]
    private var lastFlushDate: Date
    private var nextSequence = 0
    // Size cap for the append-only interaction log, mirroring AutomationLogger so
    // input.jsonl can't grow unbounded across sessions. Only mutated on writeQueue.
    private static let maximumLogBytes = 8_000_000
    private static let retainedTailBytes = 4_000_000
    private static let rotationCheckByteInterval = 262_144
    private var bytesWrittenSinceRotationCheck = 0

    init(outputURL: URL, clock: @escaping () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        self.lastFlushDate = clock()
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]
        // Proof-session log reset (dark, default off): keeps input.jsonl
        // session-scoped so the CoreDevice CPU/render proof copy doesn't time
        // out on an accumulated multi-session log.
        ProofSessionLogResetPolicy.truncateIfEnabled(outputURL)
    }

    var logURL: URL {
        outputURL
    }

    /// Hot gesture callbacks can arrive at the display-input rate. The
    /// diagnostic stream samples them at 10 Hz while always admitting the
    /// final record, so measurement cannot become the 240 Hz workload it is
    /// supposed to observe.
    func shouldEmitHotPathSample(
        key: String,
        force: Bool,
        uptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if !force,
           let lastUptime = hotPathLastSampleUptimeByKey[key],
           uptime - lastUptime < Self.hotPathMinimumSampleInterval {
            return false
        }
        hotPathLastSampleUptimeByKey[key] = uptime
        return true
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:], flush: Bool = false) {
        let now = clock()
        lock.lock()
        var resolvedFields = fields
        if resolvedFields["automation_session_id"] == nil {
            resolvedFields["automation_session_id"] = .string(AutomationLogger.automationSessionID)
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
        let recordsToWrite = shouldFlush ? drainPendingRecordsLocked(now: now) : []
        lock.unlock()
        enqueueWrite(recordsToWrite)
    }

    func flush() {
        let recordsToWrite: [AutomationLogRecord]
        lock.lock()
        recordsToWrite = drainPendingRecordsLocked(now: clock())
        lock.unlock()
        writeQueue.sync {
            write(recordsToWrite)
        }
    }

    func discardBufferedRecords() {
        lock.lock()
        pendingRecords.removeAll(keepingCapacity: true)
        lastFlushDate = clock()
        lock.unlock()
        writeQueue.sync {}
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

    private func drainPendingRecordsLocked(now: Date) -> [AutomationLogRecord] {
        guard !pendingRecords.isEmpty else {
            lastFlushDate = now
            return []
        }

        let records = pendingRecords
        pendingRecords.removeAll(keepingCapacity: true)
        lastFlushDate = now
        return records
    }

    /// Rewrites input.jsonl to its recent tail when it passes the size cap. Runs
    /// on `writeQueue` (serialized with all writes), so no lock is needed.
    private func rotateIfOversized() {
        let attributes = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        guard size > Self.maximumLogBytes, let existing = try? Data(contentsOf: outputURL) else { return }
        let tail = AutomationLogTailPolicy.tailData(from: existing, retainingAtMost: Self.retainedTailBytes)
        try? tail.write(to: outputURL, options: .atomic)
    }

    private func enqueueWrite(_ records: [AutomationLogRecord]) {
        guard !records.isEmpty else { return }
        writeQueue.async {
            self.write(records)
        }
    }

    private func write(_ records: [AutomationLogRecord]) {
        guard !records.isEmpty else { return }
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
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: outputURL, options: .atomic)
            }

            bytesWrittenSinceRotationCheck += data.count
            if bytesWrittenSinceRotationCheck >= Self.rotationCheckByteInterval {
                bytesWrittenSinceRotationCheck = 0
                rotateIfOversized()
            }
        } catch {
            lock.lock()
            pendingRecords.insert(contentsOf: records, at: 0)
            lock.unlock()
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
