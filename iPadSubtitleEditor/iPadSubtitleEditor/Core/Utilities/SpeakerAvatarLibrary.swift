import Foundation
import UIKit

enum SpeakerAvatarCropMode: String, CaseIterable, Codable, Sendable {
    case circle
    case original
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
    static let builtInTokens: [String] = [
        "👤", "🎙️", "🎧", "🧑", "👩", "👨", "🦊", "🦁", "🐼", "🐱", "🤖", "🌟",
        "person.fill", "person.circle.fill", "person.2.fill", "person.crop.square.fill",
        "mic.fill", "music.mic", "waveform", "star.fill", "sparkles", "megaphone.fill",
        "theatermasks.fill", "moon.stars.fill", "camera.macro"
    ]

    static let defaultFavoriteTokens: [String] = Array(builtInTokens.prefix(8))
    static let sharedStore = SpeakerAvatarLibraryStore()
    @MainActor private static let imageCache = NSCache<NSString, UIImage>()

    static func isBuiltInToken(_ token: String) -> Bool {
        builtInTokens.contains(token)
    }

    static func assetToken(for assetID: String) -> String {
        "asset:\(assetID)"
    }

    static func assetID(for token: String) -> String? {
        guard token.hasPrefix("asset:") else { return nil }
        let assetID = String(token.dropFirst("asset:".count))
        return assetID.isEmpty ? nil : assetID
    }

    @MainActor static func resolvedImportedImage(for token: String) -> UIImage? {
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
