import Foundation
import UniformTypeIdentifiers

/// Transcript (TXT / Markdown) and QC report (CSV / TXT) exports. Both are
/// read-only views of the current FPS-corrected subtitle snapshot and the
/// editor's existing lint findings; neither mutates the project, the undo
/// history or the SRT/WebVTT export state.
extension ContentViewModel {
    var textReportExportDocument: TextReportExportDocument {
        TextReportExportDocument(
            content: textReportExportPayload?.content ?? "",
            preferredFilename: textReportExportPayload?.filename
        )
    }

    var textReportExportContentType: UTType {
        textReportExportPayload?.kind.contentType ?? .plainText
    }

    var textReportExportFilename: String {
        textReportExportPayload?.filename ?? "edited_subtitles.txt"
    }

    /// Same stem rule as the SRT / WebVTT exports: the loaded video's name,
    /// else the opened subtitle file's name, else a fixed fallback.
    var textReportExportStem: String {
        exactLoadedMediaStem
            ?? activeSRTSaveURL?.deletingPathExtension().lastPathComponent
            ?? "edited_subtitles"
    }

    func requestTranscriptExport(style: TranscriptFormatter.Style) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        let kind: TextReportExportPayload.Kind = style == .markdown
            ? .transcriptMarkdown
            : .transcriptText
        let stem = textReportExportStem
        let snapshot = subtitlesApplyingPreparedBilingualTrack(correctedSubtitlesForCurrentFPS())
        let content = TranscriptFormatter.format(
            snapshot,
            style: style,
            options: style == .markdown ? .markdownDefault : .plainTextDefault,
            title: style == .markdown ? stem : nil
        )
        guard !content.isEmpty else {
            statusMessage = TextReportExportMessages.noTranscript
            logAutomation(
                "transcript_export_requested",
                fields: [
                    "kind": .string(kind.rawValue),
                    "status": .string("empty")
                ]
            )
            return
        }
        presentTextReportExport(
            TextReportExportPayload(
                kind: kind,
                content: content,
                filename: TextReportExportPayload.filename(stem: stem, kind: kind)
            ),
            event: "transcript_export_requested"
        )
    }

    func requestQCReportExport(format: QCReportFormatter.Format) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        let kind: TextReportExportPayload.Kind = format == .csv ? .qcReportCSV : .qcReportText
        let segments = correctedSubtitlesForCurrentFPS()
        guard segments.contains(where: SRTFormatter.shouldFormat) else {
            statusMessage = TextReportExportMessages.noQCReport
            logAutomation(
                "qc_report_export_requested",
                fields: [
                    "kind": .string(kind.rawValue),
                    "status": .string("empty")
                ]
            )
            return
        }
        let body = QCReportFormatter.content(
            for: format,
            segments: segments,
            findings: subtitleLintFindings,
            fps: quantizationCorrectionFPS
        )
        presentTextReportExport(
            TextReportExportPayload(
                kind: kind,
                content: format == .csv ? QCReportFormatter.utf8ByteOrderMark + body : body,
                filename: TextReportExportPayload.filename(stem: textReportExportStem, kind: kind)
            ),
            event: "qc_report_export_requested"
        )
    }

    func handleTextReportExportCompletion(_ result: Result<URL, Error>) {
        let kind = textReportExportPayload?.kind.rawValue ?? ""
        isTextReportExportPresented = false
        textReportExportPayload = nil
        EditorExportReceipt.resolve(self, "report", result)
        switch result {
        case .success(let url):
            logAutomation(
                "text_report_export_completed",
                fields: [
                    "kind": .string(kind),
                    "filename": .string(url.lastPathComponent),
                    "status": .string("ok")
                ]
            )
        case .failure(let error):
            logAutomation(
                "text_report_export_completed",
                fields: [
                    "kind": .string(kind),
                    "reason": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func presentTextReportExport(_ payload: TextReportExportPayload, event: String) {
        textReportExportPayload = payload
        EditorExportReceipt.bind(self, "report")
        isTextReportExportPresented = true
        logAutomation(
            event,
            fields: [
                "kind": .string(payload.kind.rawValue),
                "filename": .string(payload.filename),
                "byte_count": .int(payload.content.utf8.count),
                "status": .string("ready")
            ]
        )
    }
}

/// Status copy for the report exports. English sources; the catalog entries
/// live in `Language/screens/cmp_a.json`.
enum TextReportExportMessages {
    static let noTranscript = "There are no subtitles to export as a transcript."
    static let noQCReport = "There are no subtitles to build a QC report from."
}
