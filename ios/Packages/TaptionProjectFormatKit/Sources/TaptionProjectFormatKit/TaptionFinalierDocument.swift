import Foundation

/// The five canonical files of one generation.
public enum TaptionFinalierCanonicalFile: String, CaseIterable, Sendable, Hashable {
    case timeline
    case subtitles
    case settings
    case translations
    case media

    public var fileName: String { "\(rawValue).json" }
    public var role: String { rawValue }

    public init?(fileName: String) {
        guard let match = Self.allCases.first(where: { $0.fileName == fileName }) else {
            return nil
        }
        self = match
    }
}

/// Canonical document of one generation. The four payload slots are opaque JSON
/// until the app bridge binds real DTOs; `media` is typed.
public struct TaptionFinalierDocument: Equatable, Sendable {
    public var timeline: TaptionFinalierJSONValue
    public var subtitles: TaptionFinalierJSONValue
    public var settings: TaptionFinalierJSONValue
    public var translations: TaptionFinalierJSONValue
    public var media: TaptionFinalierMediaCatalog

    public init(
        timeline: TaptionFinalierJSONValue,
        subtitles: TaptionFinalierJSONValue,
        settings: TaptionFinalierJSONValue,
        translations: TaptionFinalierJSONValue,
        media: TaptionFinalierMediaCatalog = .init()
    ) {
        self.timeline = timeline
        self.subtitles = subtitles
        self.settings = settings
        self.translations = translations
        self.media = media
    }

    /// Deterministic bytes per canonical file.
    public func encodedFiles() throws -> [TaptionFinalierCanonicalFile: Data] {
        try media.validate()
        return [
            .timeline: try TaptionFinalierCodec.encode(timeline),
            .subtitles: try TaptionFinalierCodec.encode(subtitles),
            .settings: try TaptionFinalierCodec.encode(settings),
            .translations: try TaptionFinalierCodec.encode(translations),
            .media: try TaptionFinalierCodec.encode(media),
        ]
    }

    public static func decode(files: [TaptionFinalierCanonicalFile: Data]) throws -> Self {
        func data(_ file: TaptionFinalierCanonicalFile) throws -> Data {
            guard let value = files[file] else {
                throw TaptionFinalierFormatError.invalid("missing \(file.fileName)")
            }
            return value
        }
        let catalog = try TaptionFinalierCodec.decode(
            TaptionFinalierMediaCatalog.self, from: try data(.media)
        )
        try catalog.validate()
        return Self(
            timeline: try TaptionFinalierCodec.decode(TaptionFinalierJSONValue.self, from: try data(.timeline)),
            subtitles: try TaptionFinalierCodec.decode(TaptionFinalierJSONValue.self, from: try data(.subtitles)),
            settings: try TaptionFinalierCodec.decode(TaptionFinalierJSONValue.self, from: try data(.settings)),
            translations: try TaptionFinalierCodec.decode(TaptionFinalierJSONValue.self, from: try data(.translations)),
            media: catalog
        )
    }
}
