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

    nonisolated var token: String {
        SpeakerAvatarCatalog.builtInToken(for: id)
    }

    nonisolated var resourceName: String {
        "speaker_avatar_\(id)"
    }
}

/// An emoji speaker badge. Unlike `SpeakerBuiltInAvatar` there is no PNG behind
/// it — the token *is* the emoji, and `SpeakerAvatarBadgeView` already renders it
/// through its accent-tinted circle + `Text` path. Crop mode does not apply.
struct SpeakerEmojiAvatar: Identifiable, Equatable, Sendable {
    /// Also the storage token, so an emoji round-trips through
    /// `SubtitleStyleSettings.speakerImage` with no encoding step.
    let id: String
    let displayName: String

    nonisolated var token: String { id }
}

struct SpeakerAvatarAsset: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let filename: String
    let displayName: String
    let pixelWidth: Int
    let pixelHeight: Int
    let createdAt: Date

    nonisolated var token: String {
        SpeakerAvatarCatalog.assetToken(for: id)
    }
}

struct SpeakerAvatarLibrarySnapshot: Codable, Equatable, Sendable {
    nonisolated static let maximumFavoriteCount = 5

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
        let normalizedFavorites = SpeakerAvatarLibrarySnapshot.uniqueStableTokens(filteredFavorites)
        return SpeakerAvatarLibrarySnapshot(
            importedAssets: validImportedAssets,
            favoriteTokens: Array(normalizedFavorites.prefix(Self.maximumFavoriteCount))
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
        return Array(SpeakerAvatarLibrarySnapshot.uniqueStableTokens(tokens).prefix(Self.maximumFavoriteCount))
    }

    mutating func toggleFavorite(token: String) {
        guard containsToken(token) else { return }
        var normalizedFavorites = normalized.favoriteTokens
        if let index = normalizedFavorites.firstIndex(of: token) {
            normalizedFavorites.remove(at: index)
            favoriteTokens = normalizedFavorites
        } else if normalizedFavorites.count < Self.maximumFavoriteCount {
            normalizedFavorites.insert(token, at: 0)
            favoriteTokens = normalizedFavorites
        } else {
            favoriteTokens = normalizedFavorites
        }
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

    nonisolated func fileURL(forAssetID assetID: String) -> URL {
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
    /// Owner instruction 6 (화자 이모지): these were already accepted by
    /// `isBuiltInToken` and already rendered by `SpeakerAvatarBadgeView`, but no
    /// picker ever listed them, so there was no way to choose one. They are now a
    /// first-class library category. Keep this list and `legacyBuiltInTokens` in
    /// lockstep — the picker offers what validation accepts because validation is
    /// built from this list, not a parallel copy.
    nonisolated static let emojiAvatars: [SpeakerEmojiAvatar] = [
        SpeakerEmojiAvatar(id: "👤", displayName: "Person"),
        SpeakerEmojiAvatar(id: "🎙️", displayName: "Studio Mic"),
        SpeakerEmojiAvatar(id: "🎧", displayName: "Headphones"),
        SpeakerEmojiAvatar(id: "🧑", displayName: "Adult"),
        SpeakerEmojiAvatar(id: "👩", displayName: "Woman"),
        SpeakerEmojiAvatar(id: "👨", displayName: "Man"),
        SpeakerEmojiAvatar(id: "🦊", displayName: "Fox"),
        SpeakerEmojiAvatar(id: "🦁", displayName: "Lion"),
        SpeakerEmojiAvatar(id: "🐼", displayName: "Panda"),
        SpeakerEmojiAvatar(id: "🐱", displayName: "Cat"),
        SpeakerEmojiAvatar(id: "🤖", displayName: "Robot"),
        SpeakerEmojiAvatar(id: "🌟", displayName: "Star")
    ]

    nonisolated static let emojiTokens: [String] = emojiAvatars.map(\.token)

    nonisolated private static let legacySymbolTokens: [String] = [
        "person.fill", "person.circle.fill", "person.2.fill", "person.crop.square.fill",
        "mic.fill", "music.mic", "waveform", "star.fill", "sparkles", "megaphone.fill",
        "theatermasks.fill", "moon.stars.fill", "camera.macro"
    ]

    nonisolated private static let legacyBuiltInTokens: [String] =
        emojiTokens + legacySymbolTokens

    nonisolated static let builtInAvatars: [SpeakerBuiltInAvatar] = [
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

    nonisolated static let defaultFavoriteTokens: [String] = [
        builtInToken(for: "male_01_square"),
        builtInToken(for: "female_01_square"),
        builtInToken(for: "character_01_square"),
        builtInToken(for: "animal_01_square"),
        builtInToken(for: "male_06_wide")
    ]

    nonisolated static let sharedStore = SpeakerAvatarLibraryStore()
    @MainActor private static let imageCache = NSCache<NSString, UIImage>()

    nonisolated static func builtInToken(for id: String) -> String {
        "builtin:\(id)"
    }

    nonisolated static func assetToken(for assetID: String) -> String {
        "asset:\(assetID)"
    }

    nonisolated static func isBuiltInToken(_ token: String) -> Bool {
        builtInAvatar(for: token) != nil || legacyBuiltInTokens.contains(token)
    }

    nonisolated static func assetID(for token: String) -> String? {
        guard token.hasPrefix("asset:") else { return nil }
        let assetID = String(token.dropFirst("asset:".count))
        return assetID.isEmpty ? nil : assetID
    }

    nonisolated static func builtInAvatar(for token: String) -> SpeakerBuiltInAvatar? {
        builtInAvatars.first(where: { $0.token == token })
    }

    nonisolated static func emojiAvatar(for token: String) -> SpeakerEmojiAvatar? {
        emojiAvatars.first(where: { $0.token == token })
    }

    nonisolated static func isEmojiToken(_ token: String) -> Bool {
        emojiAvatar(for: token) != nil
    }

    nonisolated static func builtInAvatars(in category: SpeakerAvatarCategory) -> [SpeakerBuiltInAvatar] {
        builtInAvatars.filter { $0.category == category }
    }

    nonisolated static func renderStyle(for token: String) -> SpeakerAvatarRenderStyle? {
        builtInAvatar(for: token)?.renderStyle
    }

    nonisolated static func displayName(for token: String) -> String? {
        builtInAvatar(for: token)?.displayName ?? emojiAvatar(for: token)?.displayName
    }

    nonisolated static func imageURL(for token: String) -> URL? {
        if let builtInAvatar = builtInAvatar(for: token) {
            if let rootPath = Bundle.main.path(forResource: builtInAvatar.resourceName, ofType: "png") {
                return URL(fileURLWithPath: rootPath)
            }
            if let nestedPath = Bundle.main.path(
                forResource: builtInAvatar.resourceName,
                ofType: "png",
                inDirectory: "Resources/BuiltInAvatars/png"
            ) {
                return URL(fileURLWithPath: nestedPath)
            }
            return nil
        }
        guard let assetID = assetID(for: token) else {
            return nil
        }
        return sharedStore.fileURL(forAssetID: assetID)
    }

    @MainActor private static var hasRegisteredImageCacheShedding = false

    /// One-time hookup of the avatar image cache to the adaptive resource
    /// governor: bounded when memory is free, halved under warning pressure,
    /// emptied under critical pressure / backgrounding.
    @MainActor private static func ensureImageCacheSheddingRegistration() {
        guard !hasRegisteredImageCacheShedding else { return }
        hasRegisteredImageCacheShedding = true
        imageCache.countLimit = 256
        AdaptiveResourceGovernor.shared.register(cacheTrimLabel: "speaker_avatar_images") { level in
            Task { @MainActor in
                switch level {
                case .none:
                    imageCache.countLimit = 256
                case .trimHalf:
                    imageCache.countLimit = 64
                case .purgeAll:
                    imageCache.removeAllObjects()
                }
            }
        }
    }

    @MainActor static func resolvedImage(for token: String) -> UIImage? {
        ensureImageCacheSheddingRegistration()
        if builtInAvatar(for: token) != nil {
            let cacheKey = NSString(string: token)
            if let cachedImage = imageCache.object(forKey: cacheKey) {
                return cachedImage
            }
            guard let imageURL = imageURL(for: token),
                  let image = UIImage(contentsOfFile: imageURL.path) else {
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
