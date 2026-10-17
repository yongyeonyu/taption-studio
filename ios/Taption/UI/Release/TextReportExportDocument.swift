import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// One pending text-report delivery (transcript or QC report). The content is
/// formatted once when the user asks for it, so the exporter body never
/// re-formats a large project on unrelated publishes.
struct TextReportExportPayload: Equatable {
    enum Kind: String, CaseIterable, Sendable {
        case transcriptText
        case transcriptMarkdown
        case qcReportCSV
        case qcReportText

        var fileExtension: String {
            switch self {
            case .transcriptText, .qcReportText: "txt"
            case .transcriptMarkdown: "md"
            case .qcReportCSV: "csv"
            }
        }

        /// QC files get a suffix so they never collide with the transcript or
        /// the subtitle files saved next to the video.
        var filenameSuffix: String {
            switch self {
            case .qcReportCSV, .qcReportText: "_qc"
            case .transcriptText, .transcriptMarkdown: ""
            }
        }

        var contentType: UTType {
            switch self {
            case .transcriptText, .qcReportText:
                .plainText
            case .transcriptMarkdown:
                UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText
            case .qcReportCSV:
                .commaSeparatedText
            }
        }
    }

    let kind: Kind
    let content: String
    let filename: String

    static func filename(stem: String, kind: Kind) -> String {
        "\(stem)\(kind.filenameSuffix).\(kind.fileExtension)"
    }
}

struct TextReportExportDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        var result: [UTType] = [.plainText, .commaSeparatedText]
        if let markdown = UTType(filenameExtension: "md", conformingTo: .plainText) {
            result.append(markdown)
        }
        return result
    }

    let content: String
    let preferredFilename: String?

    init(content: String, preferredFilename: String? = nil) {
        self.content = content
        self.preferredFilename = preferredFilename
    }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        content = String(decoding: data, as: UTF8.self)
        preferredFilename = configuration.file.preferredFilename
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let wrapper = FileWrapper(regularFileWithContents: Data(content.utf8))
        if let preferredFilename, !preferredFilename.isEmpty {
            wrapper.preferredFilename = preferredFilename
        }
        return wrapper
    }
}
