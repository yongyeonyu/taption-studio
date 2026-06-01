import Foundation
import UIKit

enum SpeakerAvatarCropMode: String, CaseIterable, Codable, Sendable {
    case circle
    case original
}

enum SpeakerAvatarCategory: String, CaseIterable, Codable, Sendable {
    case male
    case female
    case character
    case animal
}

enum SpeakerAvatarRenderStyle: String, CaseIterable, Codable, Sendable {
    case flat
    case pixel
}

struct SpeakerBuiltInAvatar: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let category: SpeakerAvatarCategory
    let aspectRatio: CGFloat
    let renderStyle: SpeakerAvatarRenderStyle

    var token: String {
        SpeakerAvatarCatalog.builtInToken(for: id)
    }

    var resourceName: String {
        "speaker_avatar_\(id)"
    }
}

struct SpeakerAvatarAsset: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let filename: String
    let displayName: String
    let pixelWidth: Int
    let pixelHeight: Int
    let createdAt: Date

    var token: String {
        SpeakerAvatarCatalog.assetToken(for: id)
    }
}

struct SpeakerAvatarLibrarySnapshot: Codable, Equatable, Sendable {
    var importedAssets: [SpeakerAvatarAsset]
    var favoriteTokens: [String]

    init(
        importedAssets: [SpeakerAvatarAsset] = [],
        favoriteTokens: [String] = SpeakerAvatarCatalog.defaultFavoriteTokens
    ) {
        self.importedAssets = importedAssets
        self.favoriteTokens = favoriteTokens
    }

    var normalized: SpeakerAvatarLibrarySnapshot {
        let importedIDs = Set(importedAssets.map(\.id))
        let validImportedAssets = importedAssets
            .sorted { lhs, rhs in
                if lhs.createdAt == rhs.createdAt {
                    return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                }
                return lhs.createdAt < rhs.createdAt
            }
        let filteredFavorites = favoriteTokens.filter { token in
            if SpeakerAvatarCatalog.isBuiltInToken(token) {
                return true
            }
            guard let assetID = SpeakerAvatarCatalog.assetID(for: token) else {
                return false
            }
            return importedIDs.contains(assetID)
        }
        return SpeakerAvatarLibrarySnapshot(
            importedAssets: validImportedAssets,
            favoriteTokens: SpeakerAvatarLibrarySnapshot.uniqueStableTokens(filteredFavorites)
        )
    }

    func containsToken(_ token: String) -> Bool {
        if SpeakerAvatarCatalog.isBuiltInToken(token) {
            return true
        }
        guard let assetID = SpeakerAvatarCatalog.assetID(for: token) else {
            return false
        }
        return importedAssets.contains(where: { $0.id == assetID })
    }

    func favoriteTokensForPicker(including selectedToken: String?) -> [String] {
        var tokens = normalized.favoriteTokens
        if let selectedToken,
           !selectedToken.isEmpty,
           containsToken(selectedToken),
           !tokens.contains(selectedToken) {
            tokens.insert(selectedToken, at: 0)
        }
        return SpeakerAvatarLibrarySnapshot.uniqueStableTokens(tokens)
    }

    mutating func toggleFavorite(token: String) {
        guard containsToken(token) else { return }
        if let index = favoriteTokens.firstIndex(of: token) {
            favoriteTokens.remove(at: index)
        } else {
            favoriteTokens.insert(token, at: 0)
        }
        favoriteTokens = normalized.favoriteTokens
    }

    mutating func upsertImportedAsset(_ asset: SpeakerAvatarAsset) {
        importedAssets.removeAll { $0.id == asset.id }
        importedAssets.append(asset)
        self = normalized
    }

    private static func uniqueStableTokens(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            result.append(value)
        }
        return result
    }
}

struct SpeakerAvatarLibraryStore: Sendable {
    let baseDirectoryURL: URL
    let metadataURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.metadataURL = resolvedBaseDirectoryURL.appendingPathComponent("library.json")
    }

    func loadSnapshot() throws -> SpeakerAvatarLibrarySnapshot {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            return SpeakerAvatarLibrarySnapshot().normalized
        }
        let data = try Data(contentsOf: metadataURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(SpeakerAvatarLibrarySnapshot.self, from: data)
        return snapshot.normalized
    }

    func saveSnapshot(_ snapshot: SpeakerAvatarLibrarySnapshot) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot.normalized)
        try data.write(to: metadataURL, options: .atomic)
    }

    func importImage(from sourceURL: URL) throws -> SpeakerAvatarAsset {
        let didAccessSecurityScope = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let imageData = try Data(contentsOf: sourceURL)
        guard let image = UIImage(data: imageData) else {
            throw SpeakerAvatarLibraryStoreError.invalidImageData
        }
        guard let pngData = image.pngData() else {
            throw SpeakerAvatarLibraryStoreError.failedToEncodePNG
        }

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)

        let assetID = UUID().uuidString.lowercased()
        let filename = "avatar-\(assetID).png"
        let destinationURL = baseDirectoryURL.appendingPathComponent(filename)
        try pngData.write(to: destinationURL, options: .atomic)

        let pixelSize = image.size
        let displayName = sourceURL.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        return SpeakerAvatarAsset(
            id: assetID,
            filename: filename,
            displayName: displayName.isEmpty ? "Imported Avatar" : displayName,
            pixelWidth: max(1, Int(pixelSize.width.rounded())),
            pixelHeight: max(1, Int(pixelSize.height.rounded())),
            createdAt: Date()
        )
    }

    func fileURL(forAssetID assetID: String) -> URL {
        baseDirectoryURL.appendingPathComponent("avatar-\(assetID).png")
    }

    nonisolated static func defaultBaseDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let applicationSupportDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return applicationSupportDirectory
            .appendingPathComponent("Taption", isDirectory: true)
            .appendingPathComponent("Avatars", isDirectory: true)
    }
}

enum SpeakerAvatarLibraryStoreError: LocalizedError {
    case invalidImageData
    case failedToEncodePNG

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "The selected file is not a supported image."
        case .failedToEncodePNG:
            return "The selected image could not be prepared for avatar use."
        }
    }
}

enum SpeakerAvatarCatalog {
    private static let legacyBuiltInTokens: [String] = [
        "👤", "🎙️", "🎧", "🧑", "👩", "👨", "🦊", "🦁", "🐼", "🐱", "🤖", "🌟",
        "person.fill", "person.circle.fill", "person.2.fill", "person.crop.square.fill",
        "mic.fill", "music.mic", "waveform", "star.fill", "sparkles", "megaphone.fill",
        "theatermasks.fill", "moon.stars.fill", "camera.macro"
    ]

    static let builtInAvatars: [SpeakerBuiltInAvatar] = [
        SpeakerBuiltInAvatar(id: "male_01_square", displayName: "Male 01", category: .male, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_02_square", displayName: "Male 02", category: .male, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_03_square", displayName: "Male 03", category: .male, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_04_square", displayName: "Male 04", category: .male, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_05_square", displayName: "Male 05", category: .male, aspectRatio: 1.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "male_06_wide", displayName: "Male 06", category: .male, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_07_wide", displayName: "Male 07", category: .male, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_08_wide", displayName: "Male 08", category: .male, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_09_wide", displayName: "Male 09", category: .male, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "male_10_wide", displayName: "Male 10", category: .male, aspectRatio: 2.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "female_01_square", displayName: "Female 01", category: .female, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_02_square", displayName: "Female 02", category: .female, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_03_square", displayName: "Female 03", category: .female, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_04_square", displayName: "Female 04", category: .female, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_05_square", displayName: "Female 05", category: .female, aspectRatio: 1.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "female_06_wide", displayName: "Female 06", category: .female, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_07_wide", displayName: "Female 07", category: .female, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_08_wide", displayName: "Female 08", category: .female, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_09_wide", displayName: "Female 09", category: .female, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "female_10_wide", displayName: "Female 10", category: .female, aspectRatio: 2.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "character_01_square", displayName: "Character 01", category: .character, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_02_square", displayName: "Character 02", category: .character, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_03_square", displayName: "Character 03", category: .character, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_04_square", displayName: "Character 04", category: .character, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_05_square", displayName: "Character 05", category: .character, aspectRatio: 1.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "character_06_wide", displayName: "Character 06", category: .character, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_07_wide", displayName: "Character 07", category: .character, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_08_wide", displayName: "Character 08", category: .character, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_09_wide", displayName: "Character 09", category: .character, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "character_10_wide", displayName: "Character 10", category: .character, aspectRatio: 2.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "animal_01_square", displayName: "Animal 01", category: .animal, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_02_square", displayName: "Animal 02", category: .animal, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_03_square", displayName: "Animal 03", category: .animal, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_04_square", displayName: "Animal 04", category: .animal, aspectRatio: 1.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_05_square", displayName: "Animal 05", category: .animal, aspectRatio: 1.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "animal_06_wide", displayName: "Animal 06", category: .animal, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_07_wide", displayName: "Animal 07", category: .animal, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_08_wide", displayName: "Animal 08", category: .animal, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_09_wide", displayName: "Animal 09", category: .animal, aspectRatio: 2.0, renderStyle: .flat),
        SpeakerBuiltInAvatar(id: "animal_10_wide", displayName: "Animal 10", category: .animal, aspectRatio: 2.0, renderStyle: .pixel)
    ]

    static let defaultFavoriteTokens: [String] = [
        builtInToken(for: "male_01_square"),
        builtInToken(for: "male_06_wide"),
        builtInToken(for: "female_01_square"),
        builtInToken(for: "female_06_wide"),
        builtInToken(for: "character_01_square"),
        builtInToken(for: "character_06_wide"),
        builtInToken(for: "animal_01_square"),
        builtInToken(for: "animal_06_wide")
    ]

    static let sharedStore = SpeakerAvatarLibraryStore()
    @MainActor private static let imageCache = NSCache<NSString, UIImage>()

    static func builtInToken(for id: String) -> String {
        "builtin:\(id)"
    }

    static func assetToken(for assetID: String) -> String {
        "asset:\(assetID)"
    }

    static func isBuiltInToken(_ token: String) -> Bool {
        builtInAvatar(for: token) != nil || legacyBuiltInTokens.contains(token)
    }

    static func assetID(for token: String) -> String? {
        guard token.hasPrefix("asset:") else { return nil }
        let assetID = String(token.dropFirst("asset:".count))
        return assetID.isEmpty ? nil : assetID
    }

    static func builtInAvatar(for token: String) -> SpeakerBuiltInAvatar? {
        builtInAvatars.first(where: { $0.token == token })
    }

    static func builtInAvatars(in category: SpeakerAvatarCategory) -> [SpeakerBuiltInAvatar] {
        builtInAvatars.filter { $0.category == category }
    }

    static func renderStyle(for token: String) -> SpeakerAvatarRenderStyle? {
        builtInAvatar(for: token)?.renderStyle
    }

    static func displayName(for token: String) -> String? {
        builtInAvatar(for: token)?.displayName
    }

    @MainActor static func resolvedImage(for token: String) -> UIImage? {
        if let builtInAvatar = builtInAvatar(for: token) {
            let cacheKey = NSString(string: token)
            if let cachedImage = imageCache.object(forKey: cacheKey) {
                return cachedImage
            }
            let imagePath = Bundle.main.path(forResource: builtInAvatar.resourceName, ofType: "png")
                ?? Bundle.main.path(
                    forResource: builtInAvatar.resourceName,
                    ofType: "png",
                    inDirectory: "Resources/BuiltInAvatars/png"
                )
            guard let imagePath,
                  let image = UIImage(contentsOfFile: imagePath) else {
                return nil
            }
            imageCache.setObject(image, forKey: cacheKey)
            return image
        }
        guard let assetID = assetID(for: token) else {
            return nil
        }
        let cacheKey = NSString(string: token)
        if let cachedImage = imageCache.object(forKey: cacheKey) {
            return cachedImage
        }
        let fileURL = sharedStore.fileURL(forAssetID: assetID)
        guard let image = UIImage(contentsOfFile: fileURL.path) else {
            return nil
        }
        imageCache.setObject(image, forKey: cacheKey)
        return image
    }
}
