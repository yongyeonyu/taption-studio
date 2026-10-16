import Foundation
import ImageIO
import TaptionFileSupportKit
import UIKit

nonisolated enum SpeakerAvatarImagePolicy {
    /// Speaker artwork is presented as a small badge, including in UHD export.
    /// Keeping one 1024px edge retains ample output detail while bounding both
    /// decode memory and the alpha scan used to center visible artwork.
    static let maximumPixelDimension = 1_024

    static func scanBufferByteCount(width: Int, height: Int) -> Int? {
        guard width > 0,
              height > 0,
              width <= maximumPixelDimension,
              height <= maximumPixelDimension else {
            return nil
        }
        let (bytesPerRow, rowOverflow) = width.multipliedReportingOverflow(by: 4)
        guard !rowOverflow else { return nil }
        let (byteCount, countOverflow) = bytesPerRow.multipliedReportingOverflow(by: height)
        return countOverflow ? nil : byteCount
    }
}

private nonisolated enum SpeakerAvatarImageDecoder {
    static func boundedImage(at url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(
            url as CFURL,
            [kCGImageSourceShouldCache: false] as CFDictionary
        ) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: SpeakerAvatarImagePolicy.maximumPixelDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) else {
            return nil
        }
        return UIImage(cgImage: thumbnail, scale: 1, orientation: .up)
    }
}

enum SpeakerAvatarCropMode: String, CaseIterable, Codable, Sendable {
    case none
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
    /// Detailed pixel avatars share bounded 4x4 sprite sheets. Existing assets
    /// keep one PNG per token, so no migrated project token changes.
    let spriteSheetIndex: Int?
    let spriteSheetName: String?

    init(
        id: String,
        displayName: String,
        category: SpeakerAvatarCategory,
        aspectRatio: CGFloat,
        renderStyle: SpeakerAvatarRenderStyle,
        spriteSheetIndex: Int? = nil,
        spriteSheetName: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.aspectRatio = aspectRatio
        self.renderStyle = renderStyle
        self.spriteSheetIndex = spriteSheetIndex
        self.spriteSheetName = spriteSheetName
    }

    nonisolated var token: String {
        SpeakerAvatarCatalog.builtInToken(for: id)
    }

    nonisolated var resourceName: String {
        spriteSheetIndex == nil
            ? "speaker_avatar_\(id)"
            : (spriteSheetName ?? "speaker_avatar_pixel_detail_sheet")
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
            if SpeakerAvatarCatalog.isPickerSelectableBuiltInToken(token) {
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
           containsPickerSelectableToken(selectedToken),
           !tokens.contains(selectedToken) {
            tokens.insert(selectedToken, at: 0)
        }
        return Array(SpeakerAvatarLibrarySnapshot.uniqueStableTokens(tokens).prefix(Self.maximumFavoriteCount))
    }

    mutating func toggleFavorite(token: String) {
        guard containsPickerSelectableToken(token) else { return }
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

    private func containsPickerSelectableToken(_ token: String) -> Bool {
        if SpeakerAvatarCatalog.isPickerSelectableBuiltInToken(token) {
            return true
        }
        guard let assetID = SpeakerAvatarCatalog.assetID(for: token) else {
            return false
        }
        return importedAssets.contains(where: { $0.id == assetID })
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
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        encoder.dateEncodingStrategy = .iso8601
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

        guard let image = SpeakerAvatarImageDecoder.boundedImage(at: sourceURL) else {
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

        let pixelWidth = image.cgImage?.width ?? max(1, Int(image.size.width.rounded()))
        let pixelHeight = image.cgImage?.height ?? max(1, Int(image.size.height.rounded()))
        let displayName = sourceURL.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        return SpeakerAvatarAsset(
            id: assetID,
            filename: filename,
            displayName: displayName.isEmpty ? "Imported Avatar" : displayName,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            createdAt: Date()
        )
    }

    /// Existing libraries may contain photos imported before avatar dimensions
    /// were bounded. Decode those through the same thumbnail path as new files
    /// so merely opening the subtitle-style panel cannot materialize the full
    /// camera image and feed it to the alpha-centering scan.
    func loadImage(forAssetID assetID: String) -> UIImage? {
        SpeakerAvatarImageDecoder.boundedImage(at: fileURL(forAssetID: assetID))
    }

    /// Pack schema v1 supersedes the former one-file avatar library. Removing
    /// this directory deletes both its metadata and every imported single
    /// image without touching the separate `AvatarPacks` store.
    func removeDeprecatedSingleImageResources(
        fileManager: FileManager = .default
    ) throws {
        guard fileManager.fileExists(atPath: baseDirectoryURL.path) else { return }
        try fileManager.removeItem(at: baseDirectoryURL)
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
            .appendingPathComponent("FINALiER", isDirectory: true)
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

    nonisolated private static let legacyBuiltInAvatars: [SpeakerBuiltInAvatar] = [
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
        SpeakerBuiltInAvatar(id: "animal_10_wide", displayName: "Animal 10", category: .animal, aspectRatio: 2.0, renderStyle: .pixel),
        SpeakerBuiltInAvatar(id: "pixel_detail_01", displayName: "Pixel Speaker 01", category: .female, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 0),
        SpeakerBuiltInAvatar(id: "pixel_detail_02", displayName: "Pixel Speaker 02", category: .male, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 1),
        SpeakerBuiltInAvatar(id: "pixel_detail_03", displayName: "Pixel Speaker 03", category: .male, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 2),
        SpeakerBuiltInAvatar(id: "pixel_detail_04", displayName: "Pixel Speaker 04", category: .female, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 3),
        SpeakerBuiltInAvatar(id: "pixel_detail_05", displayName: "Pixel Speaker 05", category: .female, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 4),
        SpeakerBuiltInAvatar(id: "pixel_detail_06", displayName: "Pixel Speaker 06", category: .male, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 5),
        SpeakerBuiltInAvatar(id: "pixel_detail_07", displayName: "Pixel Speaker 07", category: .female, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 6),
        SpeakerBuiltInAvatar(id: "pixel_detail_08", displayName: "Pixel Speaker 08", category: .male, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 7),
        SpeakerBuiltInAvatar(id: "pixel_detail_09", displayName: "Pixel Robot", category: .character, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 8),
        SpeakerBuiltInAvatar(id: "pixel_detail_10", displayName: "Pixel Astronaut", category: .character, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 9),
        SpeakerBuiltInAvatar(id: "pixel_detail_11", displayName: "Pixel Radio Host", category: .character, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 10),
        SpeakerBuiltInAvatar(id: "pixel_detail_12", displayName: "Pixel Mage", category: .character, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 11),
        SpeakerBuiltInAvatar(id: "pixel_detail_13", displayName: "Pixel Fox", category: .animal, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 12),
        SpeakerBuiltInAvatar(id: "pixel_detail_14", displayName: "Pixel Cat", category: .animal, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 13),
        SpeakerBuiltInAvatar(id: "pixel_detail_15", displayName: "Pixel Panda", category: .animal, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 14),
        SpeakerBuiltInAvatar(id: "pixel_detail_16", displayName: "Pixel Owl", category: .animal, aspectRatio: 1.0, renderStyle: .pixel, spriteSheetIndex: 15)
    ]

    /// The supplied reference sheets are represented by two additional
    /// people sheets, followed by a matching women sheet and an animal sheet.
    /// Keeping each 4x4 sheet under its own resource name prevents a selected
    /// tile from ever resolving to the whole atlas in the video preview.
    nonisolated private static func spriteSheetAvatars(
        idPrefix: String,
        displayPrefix: String,
        category: SpeakerAvatarCategory,
        resourceName: String
    ) -> [SpeakerBuiltInAvatar] {
        (0..<16).map { index in
            let number = String(format: "%02d", index + 1)
            return SpeakerBuiltInAvatar(
                id: "\(idPrefix)_\(number)",
                displayName: "\(displayPrefix) \(number)",
                category: category,
                aspectRatio: 1.0,
                renderStyle: .pixel,
                spriteSheetIndex: index,
                spriteSheetName: resourceName
            )
        }
    }

    nonisolated private static let suppliedPeopleAvatars =
        spriteSheetAvatars(
            idPrefix: "pixel_line_people_01",
            displayPrefix: "Reference Face",
            category: .male,
            resourceName: "speaker_avatar_pixel_line_people_01_sheet"
        ) + spriteSheetAvatars(
            idPrefix: "pixel_line_people_02",
            displayPrefix: "Reference Face",
            category: .male,
            resourceName: "speaker_avatar_pixel_line_people_02_sheet"
        )

    nonisolated private static let generatedWomenAvatars =
        spriteSheetAvatars(
            idPrefix: "pixel_line_woman",
            displayPrefix: "Pixel Woman",
            category: .female,
            resourceName: "speaker_avatar_pixel_line_women_sheet"
        )

    nonisolated private static let generatedAnimalAvatars =
        spriteSheetAvatars(
            idPrefix: "pixel_line_animal",
            displayPrefix: "Pixel Animal",
            category: .animal,
            resourceName: "speaker_avatar_pixel_line_animals_sheet"
        )

    nonisolated static let builtInAvatars: [SpeakerBuiltInAvatar] =
        legacyBuiltInAvatars
        + suppliedPeopleAvatars
        + generatedWomenAvatars
        + generatedAnimalAvatars

    /// The picker exposes all detailed pixel sets. The complete catalog also
    /// retains the legacy flat assets for decoding existing project tokens.
    nonisolated static let pickerBuiltInAvatars: [SpeakerBuiltInAvatar] =
        builtInAvatars.filter { $0.spriteSheetIndex != nil }

    nonisolated static let defaultFavoriteTokens: [String] =
        Array(pickerBuiltInAvatars.prefix(
            SpeakerAvatarLibrarySnapshot.maximumFavoriteCount
        ).map(\.token))

    nonisolated static let sharedStore = SpeakerAvatarLibraryStore()
    @MainActor private static let imageCache = NSCache<NSString, UIImage>()

    nonisolated static func builtInToken(for id: String) -> String {
        "builtin:\(id)"
    }

    nonisolated static func assetToken(for assetID: String) -> String {
        "asset:\(assetID)"
    }

    nonisolated static func isBuiltInToken(_ token: String) -> Bool {
        if let transition = SpeakerAvatarTransitionToken.parse(token) {
            return !transition.character.isImported
                && SpeakerAvatarBuiltInPacks.descriptor(for: transition.character) != nil
        }
        if let frame = SpeakerAvatarFrameToken.parse(token) {
            return !frame.character.isImported
                && SpeakerAvatarBuiltInPacks.descriptor(for: frame.character) != nil
        }
        return builtInAvatar(for: token) != nil || legacyBuiltInTokens.contains(token)
    }

    nonisolated static func isPickerSelectableBuiltInToken(
        _ token: String
    ) -> Bool {
        pickerBuiltInAvatars.contains(where: { $0.token == token })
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

    nonisolated static func pickerBuiltInAvatars(
        in category: SpeakerAvatarCategory
    ) -> [SpeakerBuiltInAvatar] {
        pickerBuiltInAvatars.filter { $0.category == category }
    }

    nonisolated static func renderStyle(for token: String) -> SpeakerAvatarRenderStyle? {
        if SpeakerAvatarFrameToken.parse(token) != nil
            || SpeakerAvatarTransitionToken.parse(token) != nil {
            return .flat
        }
        return builtInAvatar(for: token)?.renderStyle
    }

    nonisolated static func displayName(for token: String) -> String? {
        if let transition = SpeakerAvatarTransitionToken.parse(token) {
            if let builtIn = SpeakerAvatarBuiltInPacks.descriptor(for: transition.character) {
                return builtIn.displayName
            }
            return SpeakerAvatarPackStore.shared.manifest(for: transition.character)?.displayName
        }
        if let frame = SpeakerAvatarFrameToken.parse(token) {
            if let builtIn = SpeakerAvatarBuiltInPacks.descriptor(for: frame.character) {
                return builtIn.displayName
            }
            return SpeakerAvatarPackStore.shared.manifest(for: frame.character)?.displayName
        }
        return builtInAvatar(for: token)?.displayName ?? emojiAvatar(for: token)?.displayName
    }

    nonisolated static func imageURL(for token: String) -> URL? {
        imageURL(for: token, libraryStore: sharedStore)
    }

    nonisolated static func imageURL(
        for token: String,
        libraryStore: SpeakerAvatarLibraryStore
    ) -> URL? {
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
        return libraryStore.fileURL(forAssetID: assetID)
    }

    /// Raster path shared by video preview and burned export. Detailed pixel
    /// avatars live in one 4x4 sheet, so returning the decoded resource itself
    /// would put the whole tile atlas on screen instead of the selected avatar.
    nonisolated static func resolvedRasterCGImage(for token: String) -> CGImage? {
        resolvedRasterCGImage(
            for: token,
            libraryStore: sharedStore,
            packStore: .shared
        )
    }

    nonisolated static func resolvedRasterCGImage(
        for token: String,
        libraryStore: SpeakerAvatarLibraryStore,
        packStore: SpeakerAvatarPackStore
    ) -> CGImage? {
        if SpeakerAvatarFrameToken.parse(token) != nil
            || SpeakerAvatarTransitionToken.parse(token) != nil {
            return SpeakerAvatarPackRasterizer.image(for: token, store: packStore)
        }
        guard let imageURL = imageURL(for: token, libraryStore: libraryStore),
              let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        guard let spriteSheetIndex = builtInAvatar(for: token)?.spriteSheetIndex else {
            return decoded
        }
        return spriteCGImage(decoded, index: spriteSheetIndex)
    }

    @MainActor private static var hasRegisteredImageCacheShedding = false

    /// One-time hookup of the avatar image cache to the adaptive resource
    /// governor: bounded when memory is free, halved under warning pressure,
    /// emptied under critical pressure / backgrounding.
    @MainActor private static func ensureImageCacheSheddingRegistration() {
        guard !hasRegisteredImageCacheShedding else { return }
        hasRegisteredImageCacheShedding = true
        imageCache.countLimit = 256
        imageCache.totalCostLimit = 96 * 1_024 * 1_024
        AdaptiveResourceGovernor.shared.register(cacheTrimLabel: "speaker_avatar_images") { level in
            Task { @MainActor in
                let didChangePackResolution = SpeakerAvatarPackImageQualityController.shared.update(
                    for: level
                )
                switch level {
                case .none:
                    imageCache.countLimit = 256
                    imageCache.totalCostLimit = 96 * 1_024 * 1_024
                case .trimHalf:
                    imageCache.countLimit = 64
                    imageCache.totalCostLimit = 48 * 1_024 * 1_024
                case .purgeAll:
                    imageCache.removeAllObjects()
                }
                if didChangePackResolution {
                    // Existing views retain their immutable image until their
                    // next synchronous resolve, which then installs the lower-
                    // resolution tile in one value replacement. Selection IDs,
                    // timing and deterministic seeds never enter this cache.
                    imageCache.removeAllObjects()
                }
            }
        }
    }

    @MainActor private static func cacheImage(_ image: UIImage, forKey key: NSString) {
        let pixelCost: Int
        if let cgImage = image.cgImage {
            let (pixelCount, pixelOverflow) = cgImage.width.multipliedReportingOverflow(
                by: cgImage.height
            )
            let (byteCount, byteOverflow) = pixelCount.multipliedReportingOverflow(by: 4)
            pixelCost = pixelOverflow || byteOverflow ? 0 : byteCount
        } else {
            pixelCost = 0
        }
        imageCache.setObject(image, forKey: key, cost: pixelCost)
    }

    @MainActor static func resolvedImage(for token: String) -> UIImage? {
        ensureImageCacheSheddingRegistration()
        if SpeakerAvatarFrameToken.parse(token) != nil
            || SpeakerAvatarTransitionToken.parse(token) != nil {
            let cacheKey = NSString(string: token)
            if let cachedImage = imageCache.object(forKey: cacheKey) {
                return cachedImage
            }
            guard let raster = SpeakerAvatarPackRasterizer.image(for: token) else { return nil }
            let image = UIImage(cgImage: raster, scale: 1, orientation: .up)
            cacheImage(image, forKey: cacheKey)
            return image
        }
        if builtInAvatar(for: token) != nil {
            let cacheKey = NSString(string: token)
            if let cachedImage = imageCache.object(forKey: cacheKey) {
                return cachedImage
            }
            guard let avatar = builtInAvatar(for: token),
                  let imageURL = imageURL(for: token) else {
                return nil
            }
            let sourceImage: UIImage
            if avatar.spriteSheetIndex != nil {
                let sheetCacheKey = NSString(
                    string: "sprite-sheet:\(avatar.resourceName)"
                )
                if let cachedSheet = imageCache.object(forKey: sheetCacheKey) {
                    sourceImage = cachedSheet
                } else if let loadedSheet = UIImage(contentsOfFile: imageURL.path) {
                    cacheImage(loadedSheet, forKey: sheetCacheKey)
                    sourceImage = loadedSheet
                } else {
                    return nil
                }
            } else if let loadedImage = UIImage(contentsOfFile: imageURL.path) {
                sourceImage = loadedImage
            } else {
                return nil
            }
            let image = avatar.spriteSheetIndex.flatMap {
                spriteImage(sourceImage, index: $0)
            } ?? sourceImage
            cacheImage(image, forKey: cacheKey)
            return image
        }
        guard let assetID = assetID(for: token) else {
            return nil
        }
        let cacheKey = NSString(string: token)
        if let cachedImage = imageCache.object(forKey: cacheKey) {
            return cachedImage
        }
        guard let image = sharedStore.loadImage(forAssetID: assetID) else {
            return nil
        }
        cacheImage(image, forKey: cacheKey)
        return image
    }

    /// Circle badges center the artwork's visible pixels, not the PNG canvas.
    /// Several legacy assets have asymmetric transparent padding, which made a
    /// correctly centered SwiftUI image still look pinned to the upper-left.
    @MainActor static func resolvedCircleImage(for token: String) -> UIImage? {
        ensureImageCacheSheddingRegistration()
        if SpeakerAvatarFrameToken.parse(token) != nil
            || SpeakerAvatarTransitionToken.parse(token) != nil {
            // Pack import validation already constrains every tile to the same
            // circular safe area; recentering would break preview/export parity.
            return resolvedImage(for: token)
        }
        let cacheKey = NSString(string: "circle-centered:\(token)")
        if let cachedImage = imageCache.object(forKey: cacheKey) {
            return cachedImage
        }
        guard let image = resolvedImage(for: token) else { return nil }
        let centered = centeredVisibleContentImage(
            image,
            interpolationQuality: renderStyle(for: token) == .pixel
                ? .none
                : .high
        ) ?? image
        cacheImage(centered, forKey: cacheKey)
        return centered
    }

    private static func spriteImage(_ image: UIImage, index: Int) -> UIImage? {
        guard let source = image.cgImage,
              let cropped = spriteCGImage(source, index: index) else {
            return nil
        }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: .up)
    }

    private nonisolated static func spriteCGImage(_ source: CGImage, index: Int) -> CGImage? {
        guard (0..<16).contains(index) else { return nil }
        let column = index % 4
        let row = index / 4
        let x0 = Int((Double(column) * Double(source.width) / 4).rounded())
        let x1 = Int((Double(column + 1) * Double(source.width) / 4).rounded())
        let y0 = Int((Double(row) * Double(source.height) / 4).rounded())
        let y1 = Int((Double(row + 1) * Double(source.height) / 4).rounded())
        return source.cropping(to: CGRect(
            x: x0,
            y: y0,
            width: max(1, x1 - x0),
            height: max(1, y1 - y0)
        ))
    }

    private static func centeredVisibleContentImage(
        _ image: UIImage,
        interpolationQuality: CGInterpolationQuality
    ) -> UIImage? {
        guard let source = image.cgImage else { return nil }
        let width = source.width
        let height = source.height
        guard let byteCount = SpeakerAvatarImagePolicy.scanBufferByteCount(
            width: width,
            height: height
        ) else {
            return image
        }
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: byteCount)
        let scanned = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let baseAddress = buffer.baseAddress,
                  let scanContext = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                          | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else { return false }
            scanContext.draw(
                source,
                in: CGRect(x: 0, y: 0, width: width, height: height)
            )
            return true
        }
        guard scanned else { return nil }

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * bytesPerRow) + (x * 4) + 3] > 8 {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return image }
        let visibleRect = CGRect(
            x: minX,
            y: minY,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )
        // Opaque square sprite cells already have a full-canvas background.
        // Returning the source avoids a pointless redraw and keeps its exact
        // hard pixel grid.
        if visibleRect.width >= CGFloat(width) - 1,
           visibleRect.height >= CGFloat(height) - 1 {
            return image
        }
        guard let visible = source.cropping(to: visibleRect) else { return image }
        let desiredSide = max(1, Int(ceil(max(visibleRect.width, visibleRect.height) * 1.08)))
        let side = min(SpeakerAvatarImagePolicy.maximumPixelDimension, desiredSide)
        let visibleScale = min(
            1,
            CGFloat(side) / max(1, max(visibleRect.width, visibleRect.height) * 1.08)
        )
        let targetSize = CGSize(
            width: visibleRect.width * visibleScale,
            height: visibleRect.height * visibleScale
        )
        let targetRect = CGRect(
            x: (CGFloat(side) - targetSize.width) / 2,
            y: (CGFloat(side) - targetSize.height) / 2,
            width: targetSize.width,
            height: targetSize.height
        )
        guard let drawContext = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return image }
        drawContext.interpolationQuality = interpolationQuality
        drawContext.draw(visible, in: targetRect)
        guard let centered = drawContext.makeImage() else { return image }
        return UIImage(cgImage: centered, scale: image.scale, orientation: .up)
    }
}
