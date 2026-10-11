import Foundation

/// A read-only interchange snapshot. Opening an SRT never installs it into the
/// editor, changes project timing, or writes to the original file.
nonisolated struct SRTDocumentPreview: Sendable {
    struct Cue: Identifiable, Equatable, Sendable {
        let id: Int
        let number: Int
        let start: TimeInterval
        let end: TimeInterval
        let text: String
    }
    enum LoadError: Error, Equatable, Sendable {
        case unavailable, tooLarge, unsupportedEncoding, invalidSubtitles
    }
    static let maximumByteCount = 16 * 1024 * 1024
    let filename: String
    let cues: [Cue]

    static func supports(_ url: URL) -> Bool {
        url.isFileURL && url.pathExtension.caseInsensitiveCompare("srt") == .orderedSame
    }

    static func load(from url: URL) throws -> Self {
        guard supports(url) else { throw LoadError.unavailable }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var result: Result<SRTDocumentPreview, Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result {
                try Task.checkCancellation()
                let values = try coordinatedURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true else { throw LoadError.unavailable }
                guard let size = values.fileSize, size <= maximumByteCount else { throw LoadError.tooLarge }
                guard let stream = InputStream(url: coordinatedURL) else { throw LoadError.unavailable }
                stream.open()
                defer { stream.close() }
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 64 * 1024)
                while true {
                    try Task.checkCancellation()
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    guard count >= 0 else { throw stream.streamError ?? LoadError.unavailable }
                    if count == 0 { break }
                    guard data.count + count <= maximumByteCount else { throw LoadError.tooLarge }
                    data.append(contentsOf: buffer.prefix(count))
                }
                return try decode(data, filename: url.lastPathComponent)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw LoadError.unavailable }
        return try result.get()
    }

    static func decode(_ data: Data, filename: String) throws -> Self {
        guard data.count <= maximumByteCount else { throw LoadError.tooLarge }
        let text: String?
        if data.starts(with: [0xff, 0xfe]) {
            text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        } else if data.starts(with: [0xfe, 0xff]) {
            text = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        } else {
            text = String(data: data, encoding: .utf8)
        }
        guard let text else { throw LoadError.unsupportedEncoding }
        try Task.checkCancellation()
        let segments = SRTParser.parse(text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}")))
        let cues = segments.enumerated().compactMap { offset, segment -> Cue? in
            guard segment.start.isFinite, segment.end.isFinite, segment.start >= 0,
                  segment.end > segment.start, segment.end < Double(Int.max / 1_000) else { return nil }
            return Cue(id: offset, number: segment.index, start: segment.start,
                end: segment.end, text: segment.text)
        }
        guard !cues.isEmpty else { throw LoadError.invalidSubtitles }
        return Self(filename: filename, cues: cues)
    }
}
