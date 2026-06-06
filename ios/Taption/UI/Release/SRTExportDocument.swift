import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct SRTExportDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        var result: [UTType] = [.plainText]
        if let srtType = UTType(filenameExtension: "srt") {
            result.append(srtType)
        }
        return result
    }

    let content: String

    init(content: String) {
        self.content = content
    }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        content = String(decoding: data, as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(content.utf8))
    }
}
