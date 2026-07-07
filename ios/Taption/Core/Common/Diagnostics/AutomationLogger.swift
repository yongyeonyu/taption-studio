import Foundation
import OSLog

private let automationLoggerDiagnostics = Logger(
    subsystem: "com.taption.app",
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
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        }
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

final class AutomationLogger: @unchecked Sendable {
    static let shared = AutomationLogger(outputURL: AutomationLogger.defaultOutputURL())
    private static let sessionID = UUID().uuidString
    private static let timestampFormatterLock = NSLock()
    private static let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private let outputURL: URL
    private let clock: () -> Date
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private var fileHandle: FileHandle?
    private var directoryPrepared = false

    init(outputURL: URL, clock: @escaping () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]
        // Proof-session log reset (dark, default off): keeps latest.jsonl
        // session-scoped so the CoreDevice CPU/render proof copy doesn't time
        // out on an accumulated multi-session log.
        ProofSessionLogResetPolicy.truncateIfEnabled(outputURL)
    }

    deinit {
        try? fileHandle?.close()
    }

    var logURL: URL {
        outputURL
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        var resolvedFields = fields
        if resolvedFields["automation_session_id"] == nil {
            resolvedFields["automation_session_id"] = .string(Self.automationSessionID)
        }
        let record = AutomationLogRecord(
            event: event,
            timestamp: Self.timestampString(from: clock()),
            fields: resolvedFields
        )
        append(record)
    }

    func reset() throws {
        lock.lock()
        defer { lock.unlock() }
        try closeFileHandleLocked()
        directoryPrepared = false
        try prepareDirectory()
        try Data().write(to: outputURL, options: .atomic)
    }

    func resetSilently() {
        lock.lock()
        defer { lock.unlock() }
        try? closeFileHandleLocked()
        directoryPrepared = false
        try? FileManager.default.removeItem(at: outputURL)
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

    private func append(_ record: AutomationLogRecord) {
        lock.lock()
        defer { lock.unlock() }

        do {
            try prepareDirectory()
            var data = try encoder.encode(record)
            data.append(0x0A)

            let handle = try fileHandleForAppendingLocked()
            try handle.write(contentsOf: data)
        } catch {
            #if DEBUG
            automationLoggerDiagnostics.error("AutomationLogger failed: \(error.localizedDescription, privacy: .public)")
            #endif
        }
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
            return fileHandle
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
