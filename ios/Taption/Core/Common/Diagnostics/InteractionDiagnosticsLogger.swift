import Foundation
import OSLog
import TaptionFileSupportKit

private let interactionDiagnosticsLogger = Logger(
    subsystem: "com.taption.studio",
    category: "InteractionDiagnostics"
)

final class InteractionDiagnosticsLogger: @unchecked Sendable {
    static let shared = InteractionDiagnosticsLogger(outputURL: InteractionDiagnosticsLogger.defaultOutputURL())

    private static let flushRecordThreshold = 8
    static let hotPathMinimumSampleInterval: TimeInterval = 0.1

    private let outputURL: URL
    private let flushInterval: TimeInterval
    private let clock: @Sendable () -> Date
    private let timestampString: @Sendable (Date) -> String
    private let fieldMask: @Sendable (
        [String: AutomationLogValue]
    ) -> [String: AutomationLogValue]
    private let lock = NSLock()
    private let writeQueue = DispatchQueue(label: "com.taption.studio.interaction-diagnostics-writer")
    private let encoder: JSONEncoder
    private struct PendingRecord: Sendable {
        let event: String
        let timestamp: Date
        let fields: [String: AutomationLogValue]
    }

    private var pendingRecords: [PendingRecord] = []
    private var hotPathLastSampleUptimeByKey: [String: TimeInterval] = [:]
    private var lastFlushDate: Date
    private var nextSequence = 0
    // Lock-owned: one deadline for the current pending batch. A generation
    // keeps an already-started cancelled deadline from draining a newer batch.
    private var scheduledFlush: DispatchWorkItem?
    private var flushGeneration: UInt64 = 0
    // Size cap for the append-only interaction log, mirroring AutomationLogger so
    // input.jsonl can't grow unbounded across sessions. Only mutated on writeQueue.
    private static let maximumLogBytes = 8_000_000
    private static let retainedTailBytes = 4_000_000
    private static let rotationCheckByteInterval = 262_144
    private var bytesWrittenSinceRotationCheck = 0
    /// Writer-owned retry prefix. A failed batch stays ahead of every later
    /// batch, preserving log_sequence order without putting file I/O back on
    /// the input callback.
    private var retryRecords: [PendingRecord] = []

    init(
        outputURL: URL,
        clock: @escaping @Sendable () -> Date = Date.init,
        flushInterval: TimeInterval = 1.0,
        timestampString: @escaping @Sendable (Date) -> String = {
            AutomationLogger.timestampString(from: $0)
        },
        fieldMask: @escaping @Sendable (
            [String: AutomationLogValue]
        ) -> [String: AutomationLogValue] = DiagnosticsUserContentMaskPolicy.applied(to:)
    ) {
        self.outputURL = outputURL
        precondition(flushInterval.isFinite && flushInterval > 0)
        self.flushInterval = flushInterval
        self.clock = clock
        self.timestampString = timestampString
        self.fieldMask = fieldMask
        self.lastFlushDate = clock()
        self.encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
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
        var resolvedFields = fields
        if resolvedFields["automation_session_id"] == nil {
            resolvedFields["automation_session_id"] = .string(AutomationLogger.automationSessionID)
        }
        resolvedFields["process_uptime_ms"] = .int(Int((ProcessInfo.processInfo.systemUptime * 1000).rounded()))

        // Build only the ordering envelope under the lock. ISO-8601 timestamp
        // formatting contends with the automation logger's formatter lock and
        // was observed inside a 99.10 ms first-pan blind window on build 23.
        // Formatting and JSON encoding now happen on `writeQueue`, never in the
        // 240 Hz input callback.
        lock.lock()
        resolvedFields["log_sequence"] = .int(nextSequence)
        nextSequence += 1
        let record = PendingRecord(
            event: event,
            timestamp: now,
            fields: resolvedFields
        )
        pendingRecords.append(record)
        let shouldFlush = flush
            || pendingRecords.count >= Self.flushRecordThreshold
            || now.timeIntervalSince(lastFlushDate) >= flushInterval
        let recordsToWrite = shouldFlush ? drainPendingRecordsLocked(now: now) : []
        // Enqueue before releasing the ordering lock. Otherwise a concurrent
        // caller could drain a later sequence and reach the serial writer
        // first even though this record owns the earlier log_sequence.
        enqueueWrite(recordsToWrite)
        if !shouldFlush { scheduleFlushLocked() }
        lock.unlock()
    }

    func flush() {
        let recordsToWrite: [PendingRecord]
        lock.lock()
        recordsToWrite = drainPendingRecordsLocked(now: clock())
        enqueueWrite(recordsToWrite)
        lock.unlock()
        writeQueue.sync {
            // Retry a preceding failed batch even when this flush had no new
            // records of its own. Earlier queued writes run before this block.
            write([])
        }
    }

    func discardBufferedRecords() {
        lock.lock()
        pendingRecords.removeAll(keepingCapacity: true)
        cancelScheduledFlushLocked()
        lastFlushDate = clock()
        lock.unlock()
        writeQueue.sync {
            retryRecords.removeAll(keepingCapacity: true)
        }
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

    private func drainPendingRecordsLocked(now: Date) -> [PendingRecord] {
        cancelScheduledFlushLocked()
        guard !pendingRecords.isEmpty else {
            lastFlushDate = now
            return []
        }

        let records = pendingRecords
        pendingRecords.removeAll(keepingCapacity: true)
        lastFlushDate = now
        return records
    }

    private func scheduleFlushLocked() {
        guard scheduledFlush == nil, !pendingRecords.isEmpty else { return }
        let generation = flushGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            guard self.flushGeneration == generation, self.scheduledFlush != nil else { return }
            let records = self.drainPendingRecordsLocked(now: self.clock())
            self.enqueueWrite(records)
        }
        scheduledFlush = work
        writeQueue.asyncAfter(deadline: .now() + flushInterval, execute: work)
    }

    private func cancelScheduledFlushLocked() {
        scheduledFlush?.cancel()
        scheduledFlush = nil
        flushGeneration &+= 1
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

    private func enqueueWrite(_ records: [PendingRecord]) {
        guard !records.isEmpty else { return }
        writeQueue.async {
            self.write(records)
        }
    }

    private func write(_ records: [PendingRecord]) {
        let recordsToWrite = retryRecords + records
        guard !recordsToWrite.isEmpty else { return }
        retryRecords.removeAll(keepingCapacity: true)
        do {
            try prepareDirectory()
            var data = Data()
            for pendingRecord in recordsToWrite {
                // Same user-content mask as AutomationLogger, applied on the
                // writer queue so the 240 Hz input path is untouched.
                let record = AutomationLogRecord(
                    event: pendingRecord.event,
                    timestamp: timestampString(pendingRecord.timestamp),
                    fields: fieldMask(pendingRecord.fields)
                )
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
            retryRecords = recordsToWrite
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
