import Foundation
import OSLog
import TaptionFileSupportKit

nonisolated private let automationLoggerDiagnostics = Logger(
    subsystem: "com.taption.studio",
    category: "AutomationLogger"
)

nonisolated enum AutomationLogValue: Equatable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
}

extension AutomationLogValue: Encodable {
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            // JSON has no NaN or infinity representation. One unavailable
            // diagnostic value must not poison the writer's pending batch and
            // block every later record in the session, so keep the established
            // numeric schema and encode the shared unavailable sentinel.
            try container.encode(value.isFinite ? value : -1)
        case .bool(let value):
            try container.encode(value)
        }
    }
}

/// Pure size-capping policy for the JSONL diagnostics log. Returns the most
/// recent bytes trimmed to a line boundary, so the retained log is always a run
/// of whole JSONL records (never a partial leading line).
nonisolated enum AutomationLogTailPolicy {
    static func tailData(from data: Data, retainingAtMost maxBytes: Int) -> Data {
        guard maxBytes > 0 else { return Data() }
        guard data.count > maxBytes else { return data }
        let tailStart = data.count - maxBytes
        // Advance to just past the first newline in the retained window so the
        // result starts on a complete record (drop the partial leading line).
        let newline: UInt8 = 0x0A
        if let newlineIndex = data[tailStart...].firstIndex(of: newline) {
            let recordStart = data.index(after: newlineIndex)
            return data.subdata(in: recordStart..<data.endIndex)
        }
        // No newline in the window (one huge record) — keep the raw tail.
        return data.subdata(in: tailStart..<data.endIndex)
    }
}

nonisolated struct AutomationLogRecord: Encodable, Sendable {
    let event: String
    let timestamp: String
    let fields: [String: AutomationLogValue]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)
        try container.encode(event, forKey: DynamicCodingKey("event"))
        try container.encode(timestamp, forKey: DynamicCodingKey("timestamp"))
        for key in fields.keys.sorted() {
            try container.encode(fields[key], forKey: DynamicCodingKey(key))
        }
    }
}

nonisolated final class AutomationLogger: @unchecked Sendable {
    static let shared = AutomationLogger(outputURL: AutomationLogger.defaultOutputURL())
    private static let sessionID = UUID().uuidString
    private static let flushRecordThreshold = 16
    private static let flushInterval: TimeInterval = 0.25
    private static let timestampFormatterLock = NSLock()
    private static let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// Cap the append-only diagnostics log so it can't grow without bound across
    /// long-running sessions (owner storage bloat; DEX-092 observed ~19.6MB and
    /// climbing). When the file passes `maximumLogBytes` it is rewritten to its
    /// most recent `retainedTailBytes` at a line boundary, so recent events — the
    /// ones that matter for debugging — are preserved.
    private static let maximumLogBytes = 8_000_000
    private static let retainedTailBytes = 4_000_000
    /// Only stat/rotate every ~256 KB of appends to keep `log()` cheap.
    private static let rotationCheckByteInterval = 262_144

    private let outputURL: URL
    private let clock: () -> Date
    private let fieldMask: @Sendable (
        [String: AutomationLogValue]
    ) -> [String: AutomationLogValue]
    private let writeQueue = DispatchQueue(
        label: "com.taption.studio.automation-log-writer",
        qos: .utility
    )
    private let encoder: JSONEncoder
    private var fileHandle: FileHandle?
    private var directoryPrepared = false
    private var bytesWrittenSinceRotationCheck = 0
    private var pendingRecords: [AutomationLogRecord] = []
    private var isFlushScheduled = false

    init(
        outputURL: URL,
        clock: @escaping () -> Date = Date.init,
        fieldMask: @escaping @Sendable (
            [String: AutomationLogValue]
        ) -> [String: AutomationLogValue] = DiagnosticsUserContentMaskPolicy.applied(to:)
    ) {
        self.outputURL = outputURL
        self.clock = clock
        self.fieldMask = fieldMask
        self.encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        // Proof-session log reset (dark, default off): keeps latest.jsonl
        // session-scoped so the CoreDevice CPU/render proof copy doesn't time
        // out on an accumulated multi-session log.
        ProofSessionLogResetPolicy.truncateIfEnabled(outputURL)
    }

    deinit {
        try? flushPendingRecords()
        try? fileHandle?.close()
    }

    var logURL: URL {
        outputURL
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        // Timeline gestures may emit hundreds of diagnostics per second. Keep
        // their exact ordering and timestamps, but move JSON encoding and file
        // I/O off the main actor and batch adjacent records into one append.
        // This makes diagnostics observational instead of part of the 120 Hz
        // interaction budget.
        let timestamp = clock()
        writeQueue.async { [self] in
            // Mask user content (media/project names, free text, paths) before
            // anything reaches disk, so a shared log package can never carry it.
            // Runs on the writer queue, never in the input callback.
            var resolvedFields = fieldMask(fields)
            if resolvedFields["automation_session_id"] == nil {
                resolvedFields["automation_session_id"] = .string(Self.automationSessionID)
            }
            pendingRecords.append(
                AutomationLogRecord(
                    event: event,
                    timestamp: Self.timestampString(from: timestamp),
                    fields: resolvedFields
                )
            )
            if pendingRecords.count >= Self.flushRecordThreshold {
                do {
                    try flushPendingRecords()
                } catch {
                    reportWriteFailure(error)
                }
            }
            scheduleFlushIfNeeded()
        }
    }

    /// Drains all records queued before this call. Proof packaging and tests use
    /// this boundary before reading the log; normal interaction never waits.
    func flush() {
        writeQueue.sync {
            do {
                try flushPendingRecords()
                try fileHandle?.synchronize()
            } catch {
                reportWriteFailure(error)
            }
        }
    }

    func reset() throws {
        try writeQueue.sync {
            pendingRecords.removeAll(keepingCapacity: true)
            isFlushScheduled = false
            try closeFileHandleLocked()
            directoryPrepared = false
            try prepareDirectory()
            try Data().write(to: outputURL, options: .atomic)
        }
    }

    func resetSilently() {
        writeQueue.sync {
            pendingRecords.removeAll(keepingCapacity: true)
            isFlushScheduled = false
            try? closeFileHandleLocked()
            directoryPrepared = false
            try? FileManager.default.removeItem(at: outputURL)
        }
    }

    static func defaultOutputURL() -> URL {
        if let override = ProcessInfo.processInfo.environment["AISS_AUTOMATION_LOG_PATH"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: override)
        }

        return TaptionTemporaryWorkspace
            .automationLogDirectory()
            .appendingPathComponent("latest.jsonl", isDirectory: false)
    }

    static func pathTail(_ url: URL) -> String {
        url.lastPathComponent
    }

    static var automationSessionID: String {
        sessionID
    }

    private func scheduleFlushIfNeeded() {
        guard !pendingRecords.isEmpty, !isFlushScheduled else { return }
        isFlushScheduled = true
        writeQueue.asyncAfter(deadline: .now() + Self.flushInterval) { [self] in
            isFlushScheduled = false
            do {
                try flushPendingRecords()
            } catch {
                reportWriteFailure(error)
            }
        }
    }

    private func flushPendingRecords() throws {
        guard !pendingRecords.isEmpty else { return }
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

            let handle = try fileHandleForAppendingLocked()
            try handle.write(contentsOf: data)

            bytesWrittenSinceRotationCheck += data.count
            if bytesWrittenSinceRotationCheck >= Self.rotationCheckByteInterval {
                bytesWrittenSinceRotationCheck = 0
                try rotateIfOversizedLocked()
            }
        } catch {
            pendingRecords.insert(contentsOf: records, at: 0)
            throw error
        }
    }

    private func reportWriteFailure(_ error: Error) {
        #if DEBUG
        automationLoggerDiagnostics.error("AutomationLogger failed: \(error.localizedDescription, privacy: .public)")
        #endif
    }

    /// Rewrites the log to its most recent tail when it exceeds the size cap.
    /// Runs only on `writeQueue`, serialized with appends and resets.
    private func rotateIfOversizedLocked() throws {
        let attributes = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        guard size > Self.maximumLogBytes else { return }
        guard let existing = try? Data(contentsOf: outputURL) else { return }
        let tail = AutomationLogTailPolicy.tailData(
            from: existing,
            retainingAtMost: Self.retainedTailBytes
        )
        try closeFileHandleLocked()
        try tail.write(to: outputURL, options: .atomic)
    }

    private func prepareDirectory() throws {
        guard !directoryPrepared else { return }
        let directory = outputURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        directoryPrepared = true
    }

    private func fileHandleForAppendingLocked() throws -> FileHandle {
        if let fileHandle {
            if FileManager.default.fileExists(atPath: outputURL.path) {
                return fileHandle
            }
            // The log was unlinked underneath us (temporary-workspace clear from
            // another owner). Appending would write into the dead inode, so
            // drop the handle and recreate the file below.
            try? fileHandle.close()
            self.fileHandle = nil
            directoryPrepared = false
        }

        if !FileManager.default.fileExists(atPath: outputURL.path) {
            if !FileManager.default.createFile(atPath: outputURL.path, contents: nil) {
                directoryPrepared = false
                try prepareDirectory()
                if !FileManager.default.createFile(atPath: outputURL.path, contents: nil) {
                    throw CocoaError(.fileWriteUnknown)
                }
            }
        }

        let handle = try FileHandle(forWritingTo: outputURL)
        try handle.seekToEnd()
        fileHandle = handle
        return handle
    }

    private func closeFileHandleLocked() throws {
        if let fileHandle {
            try fileHandle.close()
            self.fileHandle = nil
        }
    }

    static func timestampString(from date: Date) -> String {
        timestampFormatterLock.lock()
        defer { timestampFormatterLock.unlock() }
        return timestampFormatter.string(from: date)
    }
}

extension AutomationLogger {
    static func idList(_ ids: [UUID]) -> String {
        ids.map(\.uuidString).joined(separator: ",")
    }

    /// Stable, bounded UUID diagnostics for gesture packets. Sorting keeps
    /// adjacent records diffable while the limit prevents a malformed packet
    /// from flooding the main interaction log.
    static func sortedIDList<S: Sequence>(
        _ ids: S,
        limit: Int = 32
    ) -> String where S.Element == UUID {
        ids.map(\.uuidString)
            .sorted()
            .prefix(max(0, limit))
            .joined(separator: ",")
    }

    /// Stable `id:start-end` map used to correlate the gesture resolver with
    /// the synchronous retained-surface packet on a physical device.
    static func sortedFrameRangeMap(
        _ ranges: [UUID: SubtitleBoundaryFrameRange],
        limit: Int = 32
    ) -> String {
        ranges.map { id, range in
            (id.uuidString, "\(id.uuidString):\(range.startFrame)-\(range.endFrame)")
        }
        .sorted { $0.0 < $1.0 }
        .prefix(max(0, limit))
        .map(\.1)
        .joined(separator: ",")
    }

    static func rangeFields(
        prefix: String,
        range: SubtitleBoundaryFrameRange?
    ) -> [String: AutomationLogValue] {
        guard let range else {
            return ["\(prefix)_present": .bool(false)]
        }
        return [
            "\(prefix)_present": .bool(true),
            "\(prefix)_start_frame": .int(range.startFrame),
            "\(prefix)_end_frame": .int(range.endFrame),
            "\(prefix)_duration_frames": .int(max(0, range.endFrame - range.startFrame))
        ]
    }

    static func segmentFields(
        prefix: String,
        segment: SubtitleSegment?,
        fps: Double
    ) -> [String: AutomationLogValue] {
        guard let segment else {
            return ["\(prefix)_present": .bool(false)]
        }
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        return [
            "\(prefix)_present": .bool(true),
            "\(prefix)_id": .string(segment.id.uuidString),
            "\(prefix)_index": .int(segment.index),
            "\(prefix)_is_gap": .bool(segment.isGap),
            "\(prefix)_source": .string(segment.source ?? ""),
            "\(prefix)_text_length": .int(segment.text.count),
            "\(prefix)_line_count": .int(segment.text.split(whereSeparator: \.isNewline).count),
            "\(prefix)_start_sec": .double(segment.start),
            "\(prefix)_end_sec": .double(segment.end),
            "\(prefix)_start_frame": .int(range.lowerBound),
            "\(prefix)_end_frame": .int(range.upperBound),
            "\(prefix)_duration_frames": .int(max(0, range.upperBound - range.lowerBound))
        ]
    }

    static func snapFields(
        prefix: String,
        feedback: SubtitleBoundarySnapFeedback?
    ) -> [String: AutomationLogValue] {
        guard let feedback else {
            return ["\(prefix)_present": .bool(false)]
        }
        return [
            "\(prefix)_present": .bool(true),
            "\(prefix)_segment_id": .string(feedback.segmentID.uuidString),
            "\(prefix)_edge": .string(feedback.edge.rawValue),
            "\(prefix)_behavior": .string(feedback.behavior.rawValue),
            "\(prefix)_frame": .int(feedback.snapFrame),
            "\(prefix)_candidate_kind": .string(feedback.candidateKind)
        ]
    }

    static func proposalFields(
        prefix: String,
        proposal: SubtitleSegmentMergeProposal?
    ) -> [String: AutomationLogValue] {
        guard let proposal else {
            return ["\(prefix)_present": .bool(false)]
        }
        return [
            "\(prefix)_present": .bool(true),
            "\(prefix)_id": .string(proposal.id.uuidString),
            "\(prefix)_left_segment_id": .string(proposal.leftSegmentID.uuidString),
            "\(prefix)_right_segment_id": .string(proposal.rightSegmentID.uuidString),
            "\(prefix)_keep_segment_id": .string(proposal.keepSegmentID.uuidString),
            "\(prefix)_dragged_segment_id": .string(proposal.draggedSegmentID.uuidString),
            "\(prefix)_covered_segment_ids": .string(idList(proposal.coveredSegmentIDs)),
            "\(prefix)_covered_segment_count": .int(proposal.coveredSegmentIDs.count),
            "\(prefix)_selected_segment_ids": .string(idList(proposal.selectedSegmentIDs)),
            "\(prefix)_selection_count": .int(proposal.selectionCount),
            "\(prefix)_delete_segment_id": .string(proposal.deleteSegmentID.uuidString),
            "\(prefix)_target": .string(proposal.target.rawValue),
            "\(prefix)_presentation": .string(proposal.presentation.rawValue),
            "\(prefix)_is_merge_only": .bool(proposal.isMergeOnly),
            "\(prefix)_allows_overwrite": .bool(proposal.allowsOverwrite),
            "\(prefix)_allows_delete": .bool(proposal.allowsDelete),
            "\(prefix)_start_frame": .int(proposal.proposedStartFrame),
            "\(prefix)_end_frame": .int(proposal.proposedEndFrame),
            "\(prefix)_source_revision": .string(
                proposal.sourceRevision.map(String.init) ?? ""
            ),
            "\(prefix)_preview_subtitle_count": .int(proposal.previewSubtitles.count)
        ]
    }

    static func selectionFields(
        prefix: String,
        selection: SubtitleSegmentSelectionActionState
    ) -> [String: AutomationLogValue] {
        [
            "\(prefix)_id": .string(selection.id.uuidString),
            "\(prefix)_anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
            "\(prefix)_selected_segment_ids": .string(idList(selection.selectedSegmentIDs)),
            "\(prefix)_selection_count": .int(selection.selectionCount),
            "\(prefix)_target_segment_id": .string(selection.targetSegmentID?.uuidString ?? ""),
            "\(prefix)_direction": .string(selection.direction?.rawValue ?? ""),
            "\(prefix)_start_frame": .int(selection.startFrame),
            "\(prefix)_end_frame": .int(selection.endFrame)
        ]
    }
}

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(_ stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        self.stringValue = "\(intValue)"
        self.intValue = intValue
    }
}
