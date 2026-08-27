import CryptoKit
import Foundation

nonisolated enum SubtitleTranslationTrackStore {
    static let schema = "taption.subtitle_translation_tracks.v1"
    static let filename = "subtitle-translation-tracks.json"
    static let maximumPayloadByteCount = 64 * 1_024 * 1_024

    struct Envelope: Codable, Equatable, Sendable {
        let schema: String
        let payloadSHA256: String
        let state: SubtitleTranslationProjectState

        enum CodingKeys: String, CodingKey {
            case schema
            case payloadSHA256 = "payload_sha256"
            case state
        }
    }

    static func fileURL(for projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent(filename, isDirectory: false)
    }

    @discardableResult
    static func save(
        _ state: SubtitleTranslationProjectState,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let destination = fileURL(for: projectURL)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let payload = try encoder.encode(state)
            guard payload.count <= maximumPayloadByteCount else { return false }
            let envelope = Envelope(
                schema: schema,
                payloadSHA256: sha256(payload),
                state: state
            )
            let encoded = try encoder.encode(envelope)
            guard encoded.count <= maximumPayloadByteCount else { return false }
            try fileManager.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoded.write(to: destination, options: [.atomic])
            return restore(projectURL: projectURL, fileManager: fileManager) == state
        } catch {
            return false
        }
    }

    static func restore(
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> SubtitleTranslationProjectState? {
        let url = fileURL(for: projectURL)
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(
                  contentsOf: url,
                  options: [.mappedIfSafe]
              ),
              data.count <= maximumPayloadByteCount,
              let envelope = try? JSONDecoder().decode(
                  Envelope.self,
                  from: data
              ),
              envelope.schema == schema else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let payload = try? encoder.encode(envelope.state),
              sha256(payload) == envelope.payloadSHA256 else { return nil }
        return envelope.state
    }

    static func remove(
        projectURL: URL,
        fileManager: FileManager = .default
    ) {
        try? fileManager.removeItem(at: fileURL(for: projectURL))
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
