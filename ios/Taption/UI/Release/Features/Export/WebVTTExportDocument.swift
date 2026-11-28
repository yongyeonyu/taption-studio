import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct WebVTTExportDocument: FileDocument {
    static let contentType = UTType(importedAs: "org.w3c.webvtt", conformingTo: .plainText)

    static var readableContentTypes: [UTType] { [contentType, .plainText] }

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
