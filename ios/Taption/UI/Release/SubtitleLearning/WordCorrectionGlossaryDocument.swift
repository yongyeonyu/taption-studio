import SwiftUI
import UniformTypeIdentifiers

/// CSV document handed to `fileExporter` for the glossary export (`CMP-008`).
/// Import reads the picked URL directly in `WordCorrectionNoteEditorViewModel`.
struct WordCorrectionGlossaryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }
    static var writableContentTypes: [UTType] { [.commaSeparatedText] }

    let data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
