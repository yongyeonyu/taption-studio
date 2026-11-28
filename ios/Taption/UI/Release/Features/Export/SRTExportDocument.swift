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
