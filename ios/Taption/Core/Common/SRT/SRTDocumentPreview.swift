import Foundation
import CoreFoundation

nonisolated enum SRTTextDecoder {
    static func decode(_ data: Data) -> String? {
        if data.starts(with: [0xef, 0xbb, 0xbf]) {
            return String(data: data.dropFirst(3), encoding: .utf8)
        }
        if data.starts(with: [0xff, 0xfe]) {
            return String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        }
        if data.starts(with: [0xfe, 0xff]) {
            return String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        }

        let koreanEncodings = [
            String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(0x0422))), // Windows-949
            String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(0x0940)))  // EUC-KR
        ]
        if let text = String(data: data, encoding: .utf8), text.data(using: .utf8) == data {
            return text
        }
        for encoding in koreanEncodings {
            guard let text = String(data: data, encoding: encoding),
                  text.data(using: encoding) == data,
                  text.unicodeScalars.contains(where: isHangul) else { continue }
            return text
        }
        let undefinedWindows1252Bytes: Set<UInt8> = [0x81, 0x8d, 0x8f, 0x90, 0x9d]
        if !data.contains(where: undefinedWindows1252Bytes.contains),
           let text = String(data: data, encoding: .windowsCP1252),
           text.data(using: .windowsCP1252) == data {
            return hasTruncatedKoreanLeadByte(data) ? nil : text
        }
        return nil
    }

    private static func isHangul(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x11ff, 0x3130...0x318f, 0xa960...0xa97f,
             0xac00...0xd7af, 0xd7b0...0xd7ff:
            return true
        default:
            return false
        }
    }

    private static func hasTruncatedKoreanLeadByte(_ data: Data) -> Bool {
        let cp949 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(0x0422)))
        for line in data.split(whereSeparator: { $0 == 0x0a || $0 == 0x0d }) {
            guard let lastByte = line.last,
                  (0x81...0xfe).contains(lastByte),
                  line.count > 1 else { continue }
            let prefix = Data(line.dropLast())
            guard let decodedPrefix = String(data: prefix, encoding: cp949),
                  decodedPrefix.data(using: cp949) == prefix,
                  decodedPrefix.unicodeScalars.contains(where: isHangul) else { continue }
            return true
        }
        return false
    }
}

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

    /// `.vtt` files share this bounded, coordinated reader (same byte limit and
    /// decoder) but never the SRT preview route.
    static func isWebVTT(_ url: URL) -> Bool {
        url.isFileURL && url.pathExtension.caseInsensitiveCompare("vtt") == .orderedSame
    }

    static func load(from url: URL) throws -> Self {
        guard supports(url) else { throw LoadError.unavailable }
        return try decode(readData(from: url), filename: url.lastPathComponent)
    }

    static func readData(from url: URL) throws -> Data {
        guard supports(url) || isWebVTT(url) else { throw LoadError.unavailable }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, Error>?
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
                return data
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw LoadError.unavailable }
        return try result.get()
    }

    static func decode(_ data: Data, filename: String) throws -> Self {
        guard data.count <= maximumByteCount else { throw LoadError.tooLarge }
        guard let text = SRTTextDecoder.decode(data) else { throw LoadError.unsupportedEncoding }
        try Task.checkCancellation()
        let segments = SRTParser.parse(text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}")))
        let cues = segments.enumerated().compactMap { offset, segment -> Cue? in
            guard isValidCue(start: segment.start, end: segment.end) else { return nil }
            return Cue(id: offset, number: segment.index, start: segment.start,
                end: segment.end, text: segment.text)
        }
        guard !cues.isEmpty else { throw LoadError.invalidSubtitles }
        return Self(filename: filename, cues: cues)
    }

    static func isValidCue(start: TimeInterval, end: TimeInterval) -> Bool {
        start.isFinite && end.isFinite && start >= 0 && end > start && end < Double(Int.max / 1_000)
    }
}
