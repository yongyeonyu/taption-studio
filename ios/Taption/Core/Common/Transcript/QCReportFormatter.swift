import Foundation

/// Read-only QC report built from the editor's existing per-cue lint findings.
/// Cue numbers, timecodes and frames use the SRT export's own numbering,
/// end-time normalisation and timestamp codec, so a report row can be located
/// in an exported SRT without translation. The project is never changed.
nonisolated enum QCReportFormatter {
    enum Format: Equatable, Sendable {
        case csv
        case plainText
    }

    struct Row: Equatable, Sendable {
        let cue: Int
        let startFrame: Int?
        let endFrame: Int?
        let startTimecode: String
        let endTimecode: String
        let kind: String
        let observed: String
        let limit: String
        let speaker: String
        let text: String
        let detail: String
    }

    static let csvColumns = [
        "cue", "start_frame", "end_frame", "start_timecode", "end_timecode",
        "kind", "observed", "limit", "speaker", "text", "detail"
    ]
    /// Spreadsheet apps read BOM-less UTF-8 as legacy encoding and garble Hangul.
    static let utf8ByteOrderMark = "\u{FEFF}"
    static let maximumSnippetLength = 80

    static func content(
        for format: Format,
        segments: [SubtitleSegment],
        findings: [UUID: [SubtitleLintFinding]],
        fps: Double?
    ) -> String {
        let rows = rows(segments: segments, findings: findings, fps: fps)
        switch format {
        case .csv:
            return csv(rows)
        case .plainText:
            return plainText(rows)
        }
    }

    static func rows(
        segments: [SubtitleSegment],
        findings: [UUID: [SubtitleLintFinding]],
        fps: Double?
    ) -> [Row] {
        let cueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(
            for: segments,
            shouldInclude: SRTFormatter.shouldFormat
        )
        let validFPS = fps.flatMap { $0.isFinite && $0 > 0 ? FrameClockSync.normalizeFPS($0) : nil }
        var rows: [Row] = []
        for segment in segments {
            guard let cue = cueIndexByID[segment.id],
                  let segmentFindings = findings[segment.id], !segmentFindings.isEmpty else { continue }
            let end = SRTFormatter.normalizedEndTime(segment.end, start: segment.start)
            let start = max(0, segment.start.isFinite ? segment.start : 0)
            let speaker = SpeakerPresentation.slotIfKnown(for: segment.speaker)?.name ?? ""
            let snippet = snippet(for: segment.text)
            let ordered = segmentFindings.sorted {
                ($0.kind.rawValue, $0.detail ?? "") < ($1.kind.rawValue, $1.detail ?? "")
            }
            for finding in ordered {
                rows.append(
                    Row(
                        cue: cue,
                        startFrame: validFPS.map { FrameClockSync.frame(for: start, fps: $0) },
                        endFrame: validFPS.map { FrameClockSync.frame(for: end, fps: $0) },
                        startTimecode: SRTFormatter.timestampString(for: start),
                        endTimecode: SRTFormatter.timestampString(for: end),
                        kind: finding.kind.rawValue,
                        observed: number(finding.observed),
                        limit: number(finding.limit),
                        speaker: speaker,
                        text: snippet,
                        detail: singleLine(finding.detail ?? "")
                    )
                )
            }
        }
        return rows
    }

    // MARK: - CSV

    static func csv(_ rows: [Row]) -> String {
        var lines = [csvColumns.joined(separator: ",")]
        lines.reserveCapacity(rows.count + 1)
        for row in rows {
            let fields: [String] = [
                String(row.cue),
                row.startFrame.map { String($0) } ?? "",
                row.endFrame.map { String($0) } ?? "",
                row.startTimecode,
                row.endTimecode,
                row.kind,
                row.observed,
                row.limit,
                neutralizingFormula(row.speaker),
                neutralizingFormula(row.text),
                neutralizingFormula(row.detail)
            ]
            lines.append(fields.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// A subtitle imported from elsewhere may begin with a spreadsheet formula
    /// marker; a leading apostrophe keeps Excel/Numbers from evaluating it.
    private static func neutralizingFormula(_ value: String) -> String {
        guard let first = value.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }

    // MARK: - Text

    static func plainText(_ rows: [Row]) -> String {
        let cueCount = Set(rows.map(\.cue)).count
        var blocks = ["findings: \(rows.count)\ncues_with_findings: \(cueCount)"]
        for row in rows {
            var lines = [
                "cue: \(row.cue)",
                "start: \(row.startTimecode)" + (row.startFrame.map { " (frame \($0))" } ?? ""),
                "end: \(row.endTimecode)" + (row.endFrame.map { " (frame \($0))" } ?? ""),
                "kind: \(row.kind)",
                "observed: \(row.observed)",
                "limit: \(row.limit)"
            ]
            if !row.speaker.isEmpty { lines.append("speaker: \(row.speaker)") }
            lines.append("text: \(row.text)")
            if !row.detail.isEmpty { lines.append("detail: \(row.detail)") }
            blocks.append(lines.joined(separator: "\n"))
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }

    // MARK: - Helpers

    private static func snippet(for text: String) -> String {
        let line = singleLine(text)
        guard line.count > maximumSnippetLength else { return line }
        return String(line.prefix(maximumSnippetLength - 1)) + "\u{2026}"
    }

    private static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\u{2028}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Locale-independent: integral values print without a fraction.
    static func number(_ value: Double) -> String {
        guard value.isFinite, abs(value) < 1e12 else { return "" }
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.2f", rounded)
    }
}
