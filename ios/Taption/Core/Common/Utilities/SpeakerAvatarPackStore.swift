import Foundation
import ImageIO
import TaptionAvatarPolicy
import UIKit
import UniformTypeIdentifiers

nonisolated struct SpeakerAvatarPackManifest: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1
    static let sheetPixelSize = SpeakerAvatarSheetPolicy.sheetPixelSize
    static let gridDimension = SpeakerAvatarSheetPolicy.gridDimension
    static let tilePixelSize = SpeakerAvatarSheetPolicy.tilePixelSize

    let schemaVersion: Int
    let character: SpeakerAvatarCharacterReference
    let displayName: String
    let category: SpeakerAvatarCategory
    let talkingFilename: String
    let expressionFilename: String
    let sourceIdentifier: String?
    let sourceFingerprint: String?
    let createdAt: Date
    let talkingTiles: [Int]
    let expressionTiles: [Int]

    var capabilities: SpeakerAvatarPackCapabilities {
        SpeakerAvatarPackCapabilities(
            talkingTiles: talkingTiles,
            expressionTiles: expressionTiles
        )
    }

    init(
        character: SpeakerAvatarCharacterReference,
        displayName: String,
        category: SpeakerAvatarCategory,
        talkingFilename: String = "talking.png",
        expressionFilename: String = "expression.png",
        sourceIdentifier: String? = nil,
        sourceFingerprint: String? = nil,
        talkingTiles: [Int] = Array(SpeakerAvatarTileSelection.validTileRange),
        expressionTiles: [Int] = Array(SpeakerAvatarTileSelection.validTileRange),
        createdAt: Date = Date()
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.character = character
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = name.isEmpty ? character.characterID : String(name.prefix(80))
        self.category = category
        self.talkingFilename = talkingFilename
        self.expressionFilename = expressionFilename
        self.sourceIdentifier = sourceIdentifier
        self.sourceFingerprint = sourceFingerprint
        let capabilities = SpeakerAvatarPackCapabilities(
            talkingTiles: talkingTiles,
            expressionTiles: expressionTiles
        )
        self.talkingTiles = capabilities.talkingTiles
        self.expressionTiles = capabilities.expressionTiles
        // JSONEncoder's ISO-8601 strategy persists whole seconds. Normalize at
        // creation so the in-memory manifest equals its project/disk round trip.
        self.createdAt = Date(
            timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded(.down)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case character
        case displayName
        case category
        case talkingFilename
        case expressionFilename
        case sourceIdentifier
        case sourceFingerprint
        case createdAt
        case talkingTiles
        case expressionTiles
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        self.character = try container.decode(
            SpeakerAvatarCharacterReference.self,
            forKey: .character
        )
        self.displayName = try container.decode(String.self, forKey: .displayName)
        self.category = try container.decode(SpeakerAvatarCategory.self, forKey: .category)
        self.talkingFilename = try container.decode(String.self, forKey: .talkingFilename)
        self.expressionFilename = try container.decode(String.self, forKey: .expressionFilename)
        self.sourceIdentifier = try container.decodeIfPresent(String.self, forKey: .sourceIdentifier)
        self.sourceFingerprint = try container.decodeIfPresent(String.self, forKey: .sourceFingerprint)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        let legacyFullTiles = Array(SpeakerAvatarTileSelection.validTileRange)
        let capabilities = SpeakerAvatarPackCapabilities(
            talkingTiles: try container.decodeIfPresent([Int].self, forKey: .talkingTiles)
                ?? legacyFullTiles,
            expressionTiles: try container.decodeIfPresent([Int].self, forKey: .expressionTiles)
                ?? legacyFullTiles
        )
        self.talkingTiles = capabilities.talkingTiles
        self.expressionTiles = capabilities.expressionTiles
    }
}

nonisolated final class SpeakerAvatarPackCapabilityRegistry: @unchecked Sendable {
    static let shared = SpeakerAvatarPackCapabilityRegistry()

    private let lock = NSLock()
    private var importedCapabilities: [SpeakerAvatarCharacterReference: SpeakerAvatarPackCapabilities] = [:]

    private init() {}

    func capabilities(
        for character: SpeakerAvatarCharacterReference
    ) -> SpeakerAvatarPackCapabilities {
        guard character.isImported else { return .complete }
        lock.lock()
        defer { lock.unlock() }
        return importedCapabilities[character] ?? .representativeOnly
    }

    func register(_ manifest: SpeakerAvatarPackManifest) {
        guard manifest.character.isImported else { return }
        lock.lock()
        importedCapabilities[manifest.character] = manifest.capabilities
        lock.unlock()
    }

    func unregister(_ character: SpeakerAvatarCharacterReference) {
        guard character.isImported else { return }
        lock.lock()
        importedCapabilities.removeValue(forKey: character)
        lock.unlock()
    }
}

/// Downloadable drawing/AI reference only. These guides are never composited
/// into imported packs, preview frames, or exported video.
nonisolated enum SpeakerAvatarReferenceTemplate {
    static let pixelSize = SpeakerAvatarPackManifest.sheetPixelSize
    static let tilePixelSize = SpeakerAvatarPackManifest.tilePixelSize
    static let gridDimension = SpeakerAvatarPackManifest.gridDimension
    static let guideGray = 0.5
    static let guideAlpha = 0.5
    static let guideLineWidth = 1.0

    static func pngData() -> Data? {
        let bytesPerRow = pixelSize * 4
        guard let context = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }

        context.clear(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        context.setStrokeColor(
            CGColor(
                gray: guideGray,
                alpha: guideAlpha
            )
        )
        context.setLineWidth(guideLineWidth)
        context.setLineCap(.butt)
        context.setLineJoin(.miter)

        // Half-pixel placement makes every 1px grid line crisp at scale 1.
        context.setShouldAntialias(false)
        context.beginPath()
        for boundary in 0...gridDimension {
            let rawCoordinate = CGFloat(boundary * tilePixelSize) + 0.5
            let coordinate = min(CGFloat(pixelSize) - 0.5, rawCoordinate)
            context.move(to: CGPoint(x: coordinate, y: 0))
            context.addLine(to: CGPoint(x: coordinate, y: CGFloat(pixelSize)))
            context.move(to: CGPoint(x: 0, y: coordinate))
            context.addLine(to: CGPoint(x: CGFloat(pixelSize), y: coordinate))
        }
        context.strokePath()

        // Each circle occupies the complete 360×360 cell, including its 1px
        // stroke. It is a visual clipping/safe-area reference, not output art.
        context.setShouldAntialias(true)
        for row in 0..<gridDimension {
            for column in 0..<gridDimension {
                context.strokeEllipse(
                    in: CGRect(
                        x: CGFloat(column * tilePixelSize) + 0.5,
                        y: CGFloat(row * tilePixelSize) + 0.5,
                        width: CGFloat(tilePixelSize) - 1,
                        height: CGFloat(tilePixelSize) - 1
                    )
                )
            }
        }

        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

nonisolated struct SpeakerAvatarPackDescriptor: Identifiable, Equatable, Sendable {
    let character: SpeakerAvatarCharacterReference
    let displayName: String
    let category: SpeakerAvatarCategory
    let talkingResourceName: String
    let expressionResourceName: String

    var id: String { character.storageToken }
}

nonisolated enum SpeakerAvatarBuiltInPacks {
    static let tapti = SpeakerAvatarPackDescriptor(
        character: SpeakerAvatarCharacterReference(
            characterID: "tapti",
            versionID: "1"
        ),
        displayName: "Tapty",
        category: .character,
        talkingResourceName: "taption_avatar_tapti_v1_talking",
        expressionResourceName: "taption_avatar_tapti_v1_expression"
    )

    static let ownerCat = SpeakerAvatarPackDescriptor(
        character: SpeakerAvatarCharacterReference(
            characterID: "owner-cat",
            versionID: "1"
        ),
        displayName: "Hwa-rang",
        category: .animal,
        talkingResourceName: "taption_avatar_owner_cat_v1_talking",
        expressionResourceName: "taption_avatar_owner_cat_v1_expression"
    )

    static let ownerCatOrange = SpeakerAvatarPackDescriptor(
        character: SpeakerAvatarCharacterReference(
            characterID: "owner-cat-orange",
            versionID: "1"
        ),
        displayName: "Chun-Hyang",
        category: .animal,
        talkingResourceName: "taption_avatar_owner_cat_orange_v1_talking",
        expressionResourceName: "taption_avatar_owner_cat_orange_v1_expression"
    )

    static let ownerCatBrown = SpeakerAvatarPackDescriptor(
        character: SpeakerAvatarCharacterReference(
            characterID: "owner-cat-brown",
            versionID: "1"
        ),
        displayName: "Yun-Bok",
        category: .animal,
        talkingResourceName: "taption_avatar_owner_cat_brown_v1_talking",
        expressionResourceName: "taption_avatar_owner_cat_brown_v1_expression"
    )

    /// The first vertical slice ships Tapty plus the owner's three explicitly
    /// requested face-only hand-drawn cats. Broader catalog expansion still
    /// waits for the save/reopen/undo/preview/export device gate.
    static let all: [SpeakerAvatarPackDescriptor] = [
        tapti,
        ownerCat,
        ownerCatOrange,
        ownerCatBrown
    ]
    static let defaultCharacter = tapti.character

    static func descriptor(
        for character: SpeakerAvatarCharacterReference
    ) -> SpeakerAvatarPackDescriptor? {
        guard !character.isImported else { return nil }
        return all.first { $0.character == character }
    }
}

nonisolated enum SpeakerAvatarPackValidationError: Error, Equatable, Sendable {
    case unreadableSheet(SpeakerAvatarPackKind)
    case invalidDimensions(SpeakerAvatarPackKind, width: Int, height: Int)
    case missingTransparency(SpeakerAvatarPackKind)
    case missingRequiredTile(SpeakerAvatarPackKind, tile: Int)
    case artworkOutsideSafeArea(SpeakerAvatarPackKind, tile: Int)
    case failedToWritePack
}

nonisolated struct SpeakerAvatarValidatedSheet: Sendable {
    let kind: SpeakerAvatarPackKind
    let pngData: Data
    let pixelWidth: Int
    let pixelHeight: Int
    let occupiedTiles: [Int]
}

nonisolated enum SpeakerAvatarAtomicDirectoryInstall {
    static func install(
        temporary: URL,
        destination: URL,
        fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(
                destination,
                withItemAt: temporary,
                backupItemName: nil,
                options: [.usingNewMetadataOnly]
            )
        } else {
            try fileManager.moveItem(at: temporary, to: destination)
        }
    }
}

nonisolated enum SpeakerAvatarPackValidator {
    /// A valid 1,800 x 1,800 RGBA PNG is far smaller than this even when the
    /// pixels are difficult to compress. Reject unexpectedly large payloads
    /// before ImageIO allocates decode buffers for untrusted imports.
    private static let maximumEncodedByteCount = 64 * 1_024 * 1_024

    static func validate(
        data: Data,
        kind: SpeakerAvatarPackKind
    ) throws -> SpeakerAvatarValidatedSheet {
        guard data.count <= maximumEncodedByteCount,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1 else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
            as? [CFString: Any]
        let declaredWidth = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
        let declaredHeight = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        guard let declaredWidth, let declaredHeight else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
        }
        guard declaredWidth == SpeakerAvatarPackManifest.sheetPixelSize,
              declaredHeight == SpeakerAvatarPackManifest.sheetPixelSize else {
            throw SpeakerAvatarPackValidationError.invalidDimensions(
                kind,
                width: declaredWidth,
                height: declaredHeight
            )
        }
        guard
              let image = CGImageSourceCreateImageAtIndex(
                  source,
                  0,
                  [kCGImageSourceShouldCache: false] as CFDictionary
              ) else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
        }
        guard image.width == SpeakerAvatarPackManifest.sheetPixelSize,
              image.height == SpeakerAvatarPackManifest.sheetPixelSize else {
            throw SpeakerAvatarPackValidationError.invalidDimensions(
                kind,
                width: image.width,
                height: image.height
            )
        }
        guard image.alphaInfo != .none,
              image.alphaInfo != .noneSkipFirst,
              image.alphaInfo != .noneSkipLast else {
            throw SpeakerAvatarPackValidationError.missingTransparency(kind)
        }

        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                          | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
        }

        var alphaBytes = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            let sourceRow = y * bytesPerRow
            let destinationRow = y * width
            for x in 0..<width {
                alphaBytes[destinationRow + x] = pixels[sourceRow + (x * 4) + 3]
            }
        }
        let occupiedTiles: [Int]
        do {
            occupiedTiles = try SpeakerAvatarSheetPolicy.occupiedTiles(
                alphaBytes: alphaBytes,
                pixelWidth: width,
                pixelHeight: height,
                bytesPerRow: width,
                kind: kind.packageValue
            )
        } catch let error as SpeakerAvatarSheetInspectionError {
            switch error {
            case let .invalidDimensions(width, height):
                throw SpeakerAvatarPackValidationError.invalidDimensions(
                    kind,
                    width: width,
                    height: height
                )
            case .invalidAlphaBuffer:
                throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
            case let .missingRequiredTile(packKind, tile):
                throw SpeakerAvatarPackValidationError.missingRequiredTile(
                    SpeakerAvatarPackKind(packKind),
                    tile: tile
                )
            case let .artworkOutsideSafeArea(packKind, tile):
                throw SpeakerAvatarPackValidationError.artworkOutsideSafeArea(
                    SpeakerAvatarPackKind(packKind),
                    tile: tile
                )
            }
        }
        guard let normalizedPNG = UIImage(cgImage: image).pngData() else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(kind)
        }
        return SpeakerAvatarValidatedSheet(
            kind: kind,
            pngData: normalizedPNG,
            pixelWidth: width,
            pixelHeight: height,
            occupiedTiles: occupiedTiles
        )
    }

    static func transparentExpressionSheet() throws -> SpeakerAvatarValidatedSheet {
        let side = SpeakerAvatarPackManifest.sheetPixelSize
        guard let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(.expression)
        }
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        guard let image = context.makeImage(),
              let data = UIImage(cgImage: image).pngData() else {
            throw SpeakerAvatarPackValidationError.unreadableSheet(.expression)
        }
        return try validate(data: data, kind: .expression)
    }
}

struct SpeakerAvatarPackStore: Sendable {
    static let shared = SpeakerAvatarPackStore()

    let baseDirectoryURL: URL

    init(baseDirectoryURL: URL? = nil) {
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
    }

    func importPack(
        talkingURL: URL,
        expressionURL: URL? = nil,
        displayName: String,
        category: SpeakerAvatarCategory
    ) throws -> SpeakerAvatarPackManifest {
        let talkingAccess = talkingURL.startAccessingSecurityScopedResource()
        let expressionAccess = expressionURL?.startAccessingSecurityScopedResource() ?? false
        defer {
            if talkingAccess { talkingURL.stopAccessingSecurityScopedResource() }
            if expressionAccess { expressionURL?.stopAccessingSecurityScopedResource() }
        }

        let talking = try SpeakerAvatarPackValidator.validate(
            data: Data(contentsOf: talkingURL),
            kind: .talking
        )
        let expression = try expressionURL.map {
            try SpeakerAvatarPackValidator.validate(
                data: Data(contentsOf: $0),
                kind: .expression
            )
        } ?? SpeakerAvatarPackValidator.transparentExpressionSheet()
        let character = SpeakerAvatarCharacterReference(
            characterID: UUID().uuidString,
            versionID: "1",
            isImported: true
        )
        let manifest = SpeakerAvatarPackManifest(
            character: character,
            displayName: displayName,
            category: category,
            talkingTiles: talking.occupiedTiles,
            expressionTiles: expression.occupiedTiles
        )
        try writePack(
            manifest: manifest,
            talkingData: talking.pngData,
            expressionData: expression.pngData,
            replacingExisting: false
        )
        return manifest
    }

    func installPackFromProject(_ directoryURL: URL) throws -> SpeakerAvatarPackManifest {
        let manifestURL = directoryURL.appendingPathComponent("manifest.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(
            SpeakerAvatarPackManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        let normalizedCharacter = SpeakerAvatarCharacterReference(
            characterID: manifest.character.characterID,
            versionID: manifest.character.versionID,
            isImported: true
        )
        guard manifest.schemaVersion == SpeakerAvatarPackManifest.currentSchemaVersion,
              manifest.character.isImported,
              manifest.character == normalizedCharacter,
              manifest.talkingFilename == "talking.png",
              manifest.expressionFilename == "expression.png" else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        let talking = try SpeakerAvatarPackValidator.validate(
            data: Data(contentsOf: directoryURL.appendingPathComponent(manifest.talkingFilename)),
            kind: .talking
        )
        let expression = try SpeakerAvatarPackValidator.validate(
            data: Data(contentsOf: directoryURL.appendingPathComponent(manifest.expressionFilename)),
            kind: .expression
        )
        guard manifest.talkingTiles == talking.occupiedTiles,
              manifest.expressionTiles == expression.occupiedTiles else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        try writePack(
            manifest: manifest,
            talkingData: talking.pngData,
            expressionData: expression.pngData,
            replacingExisting: true
        )
        return manifest
    }

    func manifest(for character: SpeakerAvatarCharacterReference) -> SpeakerAvatarPackManifest? {
        guard character.isImported else { return nil }
        let url = packDirectoryURL(for: character).appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifest = try? decoder.decode(SpeakerAvatarPackManifest.self, from: data) else {
            return nil
        }
        SpeakerAvatarPackCapabilityRegistry.shared.register(manifest)
        return manifest
    }

    func importedManifests() -> [SpeakerAvatarPackManifest] {
        let fileManager = FileManager.default
        guard let characterDirectories = try? fileManager.contentsOfDirectory(
            at: baseDirectoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var manifests: [SpeakerAvatarPackManifest] = []
        for characterDirectory in characterDirectories {
            guard let versionDirectories = try? fileManager.contentsOfDirectory(
                at: characterDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for versionDirectory in versionDirectories {
                let url = versionDirectory.appendingPathComponent("manifest.json")
                guard let data = try? Data(contentsOf: url) else { continue }
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                if let manifest = try? decoder.decode(SpeakerAvatarPackManifest.self, from: data),
                   manifest.character.isImported {
                    SpeakerAvatarPackCapabilityRegistry.shared.register(manifest)
                    manifests.append(manifest)
                }
            }
        }
        return manifests.sorted { lhs, rhs in
            if lhs.createdAt == rhs.createdAt {
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    func hasPack(for character: SpeakerAvatarCharacterReference) -> Bool {
        if !character.isImported {
            return SpeakerAvatarBuiltInPacks.descriptor(for: character) != nil
                && sheetURL(for: character, kind: .talking) != nil
                && sheetURL(for: character, kind: .expression) != nil
        }
        guard let manifest = manifest(for: character) else { return false }
        let directory = packDirectoryURL(for: character)
        return FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(manifest.talkingFilename).path
        ) && FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(manifest.expressionFilename).path
        )
    }

    func sheetURL(
        for character: SpeakerAvatarCharacterReference,
        kind: SpeakerAvatarPackKind
    ) -> URL? {
        if let descriptor = SpeakerAvatarBuiltInPacks.descriptor(for: character) {
            let resource = kind == .talking
                ? descriptor.talkingResourceName
                : descriptor.expressionResourceName
            return Bundle.main.url(forResource: resource, withExtension: "png")
                ?? Bundle.main.url(
                    forResource: resource,
                    withExtension: "png",
                    subdirectory: "BuiltInAvatars/png"
                )
        }
        guard let manifest = manifest(for: character) else { return nil }
        let filename = kind == .talking
            ? manifest.talkingFilename
            : manifest.expressionFilename
        return packDirectoryURL(for: character).appendingPathComponent(filename)
    }

    func copyPack(
        for character: SpeakerAvatarCharacterReference,
        to projectAvatarDirectoryURL: URL
    ) throws {
        guard character.isImported else { return }
        guard manifest(for: character) != nil else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        let fileManager = FileManager.default
        let source = packDirectoryURL(for: character)
        let destination = projectAvatarDirectoryURL
            .appendingPathComponent(character.characterID, isDirectory: true)
            .appendingPathComponent(character.versionID, isDirectory: true)
        let temporary = projectAvatarDirectoryURL.appendingPathComponent(
            ".avatar-pack-\(UUID().uuidString)",
            isDirectory: true
        )
        try fileManager.createDirectory(at: projectAvatarDirectoryURL, withIntermediateDirectories: true)
        do {
            try fileManager.copyItem(at: source, to: temporary)
            try SpeakerAvatarAtomicDirectoryInstall.install(
                temporary: temporary,
                destination: destination,
                fileManager: fileManager
            )
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    func packDirectoryURL(for character: SpeakerAvatarCharacterReference) -> URL {
        baseDirectoryURL
            .appendingPathComponent(character.characterID, isDirectory: true)
            .appendingPathComponent(character.versionID, isDirectory: true)
    }

    func upsertImageSheetPack(
        character: SpeakerAvatarCharacterReference,
        displayName: String,
        sourceIdentifier: String,
        sourceFingerprint: String,
        talking: SpeakerAvatarValidatedSheet,
        expression: SpeakerAvatarValidatedSheet
    ) throws -> SpeakerAvatarPackManifest {
        guard character.isImported,
              talking.kind == .talking,
              expression.kind == .expression else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        let manifest = SpeakerAvatarPackManifest(
            character: character,
            displayName: displayName,
            category: .character,
            sourceIdentifier: sourceIdentifier,
            sourceFingerprint: sourceFingerprint,
            talkingTiles: talking.occupiedTiles,
            expressionTiles: expression.occupiedTiles,
            createdAt: manifest(for: character)?.createdAt ?? Date()
        )
        try writePack(
            manifest: manifest,
            talkingData: talking.pngData,
            expressionData: expression.pngData,
            replacingExisting: true
        )
        return manifest
    }

    /// Library contract (`AVTPCK1104`): installs an already validated pack under
    /// the manifest's own character and version. The tile lists must match the
    /// validated sheets; an identical existing pack is left as it is.
    func installValidatedPack(
        manifest: SpeakerAvatarPackManifest,
        talking: SpeakerAvatarValidatedSheet,
        expression: SpeakerAvatarValidatedSheet,
        talkingPNG: Data? = nil,
        expressionPNG: Data? = nil
    ) throws -> SpeakerAvatarPackManifest {
        guard manifest.character.isImported,
              talking.kind == .talking,
              expression.kind == .expression,
              manifest.talkingTiles == talking.occupiedTiles,
              manifest.expressionTiles == expression.occupiedTiles,
              manifest.talkingFilename == "talking.png",
              manifest.expressionFilename == "expression.png" else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        if let existing = self.manifest(for: manifest.character), hasPack(for: manifest.character) {
            return existing
        }
        try writePack(
            manifest: manifest,
            talkingData: talkingPNG ?? talking.pngData,
            expressionData: expressionPNG ?? expression.pngData,
            replacingExisting: true
        )
        return manifest
    }

    /// Rename (`AVTPCK1104`): only the visible name changes. The character,
    /// version and sheets are immutable, so every project reference stays valid.
    func updateDisplayName(
        for character: SpeakerAvatarCharacterReference,
        to displayName: String
    ) throws -> SpeakerAvatarPackManifest {
        guard character.isImported, let existing = manifest(for: character) else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        let renamed = SpeakerAvatarPackManifest(
            character: existing.character,
            displayName: displayName,
            category: existing.category,
            talkingFilename: existing.talkingFilename,
            expressionFilename: existing.expressionFilename,
            sourceIdentifier: existing.sourceIdentifier,
            sourceFingerprint: existing.sourceFingerprint,
            talkingTiles: existing.talkingTiles,
            expressionTiles: existing.expressionTiles,
            createdAt: existing.createdAt
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(renamed).write(
            to: packDirectoryURL(for: character).appendingPathComponent("manifest.json"),
            options: .atomic
        )
        return renamed
    }

    func removePack(for character: SpeakerAvatarCharacterReference) throws {
        guard character.isImported else { return }
        let fileManager = FileManager.default
        let destination = packDirectoryURL(for: character)
        guard fileManager.fileExists(atPath: destination.path) else {
            SpeakerAvatarPackCapabilityRegistry.shared.unregister(character)
            return
        }
        try fileManager.removeItem(at: destination)
        SpeakerAvatarPackRasterizer.invalidateDecodedSheetCache()
        SpeakerAvatarPackCapabilityRegistry.shared.unregister(character)
        let characterDirectory = destination.deletingLastPathComponent()
        if (try? fileManager.contentsOfDirectory(atPath: characterDirectory.path).isEmpty) == true {
            try? fileManager.removeItem(at: characterDirectory)
        }
    }

    private func writePack(
        manifest: SpeakerAvatarPackManifest,
        talkingData: Data,
        expressionData: Data,
        replacingExisting: Bool
    ) throws {
        let fileManager = FileManager.default
        let destination = packDirectoryURL(for: manifest.character)
        if !replacingExisting, fileManager.fileExists(atPath: destination.path) {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        let temporary = baseDirectoryURL.appendingPathComponent(
            ".avatar-pack-\(UUID().uuidString)",
            isDirectory: true
        )
        do {
            try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
            try talkingData.write(
                to: temporary.appendingPathComponent(manifest.talkingFilename),
                options: .atomic
            )
            try expressionData.write(
                to: temporary.appendingPathComponent(manifest.expressionFilename),
                options: .atomic
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(manifest).write(
                to: temporary.appendingPathComponent("manifest.json"),
                options: .atomic
            )
            try SpeakerAvatarAtomicDirectoryInstall.install(
                temporary: temporary,
                destination: destination,
                fileManager: fileManager
            )
            SpeakerAvatarPackRasterizer.invalidateDecodedSheetCache()
            SpeakerAvatarPackCapabilityRegistry.shared.register(manifest)
        } catch {
            try? fileManager.removeItem(at: temporary)
            AutomationLogger.shared.log(
                "speaker_avatar_pack_write_failed",
                fields: ["reason": .string(String(describing: error))]
            )
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
    }

    static func defaultBaseDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let applicationSupportDirectory = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? fileManager.temporaryDirectory
        // Installed builds keep their packs under the `FINALiER` spelling, so the
        // name stays. `resolvedURL` only reuses `Finalier` where a case-insensitive
        // simulator volume cannot hold the second spelling (`AVTPCK1104`).
        return SubtitleStylePresetStore.resolvedURL(
            applicationSupportDirectory
                .appendingPathComponent("FINALiER", isDirectory: true)
                .appendingPathComponent("AvatarPacks", isDirectory: true)
        )
    }
}

nonisolated struct SpeakerAvatarImageSheetSyncResult: Equatable, Sendable {
    let manifests: [SpeakerAvatarPackManifest]
    let removedCharacters: [SpeakerAvatarCharacterReference]
    let rejectedNames: [String]
    let rejectedIssues: [SpeakerAvatarImageSheetSyncIssue]
}

nonisolated struct SpeakerAvatarImageSheetSyncIssue: Equatable, Sendable {
    let filename: String
    let problem: SpeakerAvatarImageSheetSyncProblem
}

nonisolated enum SpeakerAvatarImageSheetSyncProblem: Equatable, Sendable {
    case missingTalkingSheet
    case validation(SpeakerAvatarPackValidationError)
}

nonisolated enum SpeakerAvatarImageSheetStoreError: Error, Equatable, Sendable {
    case missingBundledSheet(String, SpeakerAvatarPackKind)
    case failedToCreateGuide
}

/// Source of truth for user-authored avatar packs, kept in private Application
/// Support (not visible in Files). `Talking` owns registration; a same-named
/// `Expression` PNG is optional. Built-in references and migration state are
/// private, and every provided PNG uses the same validation pipeline as the
/// in-app importer.
nonisolated final class SpeakerAvatarImageSheetStore: @unchecked Sendable {
    static let shared = SpeakerAvatarImageSheetStore()

    static let directoryName = "Avatars"
    static let talkingDirectoryName = "Talking"
    static let expressionDirectoryName = "Expression"
    static let guideDirectoryName = "Templates"
    static let basicDirectoryName = "BuiltIn"
    static let guideFilename = "Taption-Avatar-Guide.png"
    static let talkingTemplateFilename = "Talking-Template.png"
    static let expressionTemplateFilename = "Expression-Template.png"
    private static let legacyMigrationMarkerFilename =
        ".image-sheet-migration-v1-complete"

    let rootDirectoryURL: URL
    let privateRootDirectoryURL: URL
    let packStore: SpeakerAvatarPackStore

    private let fileManager: FileManager
    private let legacyRootDirectoryURL: URL?
    private let bundledSheetURL: @Sendable (
        SpeakerAvatarPackDescriptor,
        SpeakerAvatarPackKind
    ) -> URL?
    private let lock = NSLock()

    init(
        rootDirectoryURL: URL? = nil,
        privateRootDirectoryURL: URL? = nil,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default,
        legacyRootDirectoryURL: URL? = nil,
        bundledSheetURL: @escaping @Sendable (
            SpeakerAvatarPackDescriptor,
            SpeakerAvatarPackKind
        ) -> URL? = SpeakerAvatarImageSheetStore.defaultBundledSheetURL
    ) {
        self.rootDirectoryURL = rootDirectoryURL ?? Self.defaultRootDirectoryURL()
        self.privateRootDirectoryURL = privateRootDirectoryURL
            ?? (rootDirectoryURL.map {
                $0.deletingLastPathComponent().appendingPathComponent("PrivateAvatarReferences")
            } ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .resolvingSymlinksInPath().appendingPathComponent("TaptionAvatarReferences"))
        self.legacyRootDirectoryURL = legacyRootDirectoryURL
            ?? (rootDirectoryURL == nil ? Self.defaultLegacyRootDirectoryURL() : nil)
        self.packStore = packStore
        self.fileManager = fileManager
        self.bundledSheetURL = bundledSheetURL
    }

    var talkingDirectoryURL: URL {
        rootDirectoryURL.appendingPathComponent(
            Self.talkingDirectoryName,
            isDirectory: true
        )
    }

    var expressionDirectoryURL: URL {
        rootDirectoryURL.appendingPathComponent(
            Self.expressionDirectoryName,
            isDirectory: true
        )
    }

    var guideDirectoryURL: URL {
        rootDirectoryURL.appendingPathComponent(
            Self.guideDirectoryName,
            isDirectory: true
        )
    }

    var basicDirectoryURL: URL {
        privateRootDirectoryURL.appendingPathComponent(
            Self.basicDirectoryName,
            isDirectory: true
        )
    }

    func prepareWorkspace() throws {
        lock.lock()
        defer { lock.unlock() }
        try prepareWorkspaceLocked()
    }

    func synchronizeUserPacks(
        preserving preservedCharacters: Set<SpeakerAvatarCharacterReference> = []
    ) throws -> SpeakerAvatarImageSheetSyncResult {
        lock.lock()
        defer { lock.unlock() }
        try prepareWorkspaceLocked()

        let talkingFiles = try pngFiles(in: talkingDirectoryURL)
        let expressionFiles = try pngFiles(in: expressionDirectoryURL)
        let talkingKeys = Set(talkingFiles.keys)
        let expressionOnlyKeys = Set(expressionFiles.keys).subtracting(talkingKeys)
        var desiredCharacters = Set<SpeakerAvatarCharacterReference>()
        var rejectedIssues = expressionOnlyKeys.compactMap { key in
            expressionFiles[key].map { file in
                SpeakerAvatarImageSheetSyncIssue(
                    filename: file.url.lastPathComponent,
                    problem: .missingTalkingSheet
                )
            }
        }

        for key in talkingKeys.sorted() {
            guard let talkingFile = talkingFiles[key] else { continue }
            let expressionFile = expressionFiles[key]
            let displayName = talkingFile.displayName
            let sourceIdentifier = Self.sourceIdentifier(for: key)

            do {
                let talkingData = try Data(contentsOf: talkingFile.url)
                let expression = try expressionFile.map {
                    try SpeakerAvatarPackValidator.validate(
                        data: Data(contentsOf: $0.url),
                        kind: .expression
                    )
                } ?? SpeakerAvatarPackValidator.transparentExpressionSheet()
                let fingerprint = Self.fingerprint(
                    talkingData: talkingData,
                    expressionData: expression.pngData
                )
                let character = Self.characterReference(
                    for: sourceIdentifier,
                    sourceFingerprint: fingerprint
                )
                desiredCharacters.insert(character)
                if let existing = packStore.manifest(for: character),
                   existing.sourceIdentifier == sourceIdentifier,
                   existing.sourceFingerprint == fingerprint,
                   packStore.hasPack(for: character) {
                    continue
                }
                let talking = try SpeakerAvatarPackValidator.validate(
                    data: talkingData,
                    kind: .talking
                )
                _ = try packStore.upsertImageSheetPack(
                    character: character,
                    displayName: displayName,
                    sourceIdentifier: sourceIdentifier,
                    sourceFingerprint: fingerprint,
                    talking: talking,
                    expression: expression
                )
            } catch {
                rejectedIssues.append(
                    SpeakerAvatarImageSheetSyncIssue(
                        filename: talkingFile.url.lastPathComponent,
                        problem: .validation(
                            error as? SpeakerAvatarPackValidationError
                                ?? .failedToWritePack
                        )
                    )
                )
            }
        }

        var removedCharacters: [SpeakerAvatarCharacterReference] = []
        for manifest in packStore.importedManifests() {
            guard let sourceIdentifier = manifest.sourceIdentifier,
                  sourceIdentifier.hasPrefix(Self.sourceIdentifierPrefix),
                  !desiredCharacters.contains(manifest.character),
                  !preservedCharacters.contains(manifest.character) else {
                continue
            }
            try packStore.removePack(for: manifest.character)
            removedCharacters.append(manifest.character)
        }

        let visibleManifests = packStore.importedManifests().filter { manifest in
            guard let sourceIdentifier = manifest.sourceIdentifier,
                  sourceIdentifier.hasPrefix(Self.sourceIdentifierPrefix) else {
                return true
            }
            return desiredCharacters.contains(manifest.character)
                || preservedCharacters.contains(manifest.character)
        }
        return SpeakerAvatarImageSheetSyncResult(
            manifests: visibleManifests,
            removedCharacters: removedCharacters,
            rejectedNames: Array(Set(rejectedIssues.map(\.filename))).sorted(),
            rejectedIssues: rejectedIssues.sorted {
                $0.filename.localizedCaseInsensitiveCompare($1.filename) == .orderedAscending
            }
        )
    }

    func importPack(
        talkingURL: URL,
        expressionURL: URL? = nil,
        displayName: String
    ) throws -> SpeakerAvatarPackManifest {
        let talkingAccess = talkingURL.startAccessingSecurityScopedResource()
        let expressionAccess = expressionURL?.startAccessingSecurityScopedResource() ?? false
        defer {
            if talkingAccess { talkingURL.stopAccessingSecurityScopedResource() }
            if expressionAccess { expressionURL?.stopAccessingSecurityScopedResource() }
        }

        let talking = try SpeakerAvatarPackValidator.validate(
            data: Data(contentsOf: talkingURL),
            kind: .talking
        )
        let expression = try expressionURL.map {
            try SpeakerAvatarPackValidator.validate(
                data: Data(contentsOf: $0),
                kind: .expression
            )
        } ?? SpeakerAvatarPackValidator.transparentExpressionSheet()
        let safeDisplayName = Self.fileSafeDisplayName(displayName)
        let filename = safeDisplayName + ".png"

        lock.lock()
        defer { lock.unlock() }
        try prepareWorkspaceLocked()
        let publicTalkingURL = talkingDirectoryURL.appendingPathComponent(filename)
        let publicExpressionURL = expressionDirectoryURL.appendingPathComponent(filename)
        try writeIfChanged(talking.pngData, to: publicTalkingURL)
        if expressionURL == nil {
            if fileManager.fileExists(atPath: publicExpressionURL.path) {
                try fileManager.removeItem(at: publicExpressionURL)
            }
        } else {
            try writeIfChanged(expression.pngData, to: publicExpressionURL)
        }

        let normalizedKey = Self.normalizedFilenameKey(safeDisplayName)
        let sourceIdentifier = Self.sourceIdentifier(for: normalizedKey)
        let fingerprint = Self.fingerprint(
            talkingData: talking.pngData,
            expressionData: expression.pngData
        )
        let character = Self.characterReference(
            for: sourceIdentifier,
            sourceFingerprint: fingerprint
        )
        return try packStore.upsertImageSheetPack(
            character: character,
            displayName: safeDisplayName,
            sourceIdentifier: sourceIdentifier,
            sourceFingerprint: fingerprint,
            talking: talking,
            expression: expression
        )
    }

    private func prepareWorkspaceLocked() throws {
        let legacyPrivateRoot = privateRootDirectoryURL.appendingPathComponent("Legacy", isDirectory: true)
        try TaptionFileStorageLayout.movePreservingExistingItem(
            from: rootDirectoryURL.appendingPathComponent(Self.basicDirectoryName),
            to: legacyPrivateRoot.appendingPathComponent(Self.basicDirectoryName),
            archiveRoot: legacyPrivateRoot.appendingPathComponent("Conflicts"), fileManager: fileManager)
        try TaptionFileStorageLayout.movePreservingExistingItem(
            from: rootDirectoryURL.appendingPathComponent(Self.legacyMigrationMarkerFilename),
            to: privateRootDirectoryURL.appendingPathComponent(Self.legacyMigrationMarkerFilename),
            archiveRoot: legacyPrivateRoot.appendingPathComponent("Conflicts"), fileManager: fileManager)
        let basicTalkingDirectory = basicDirectoryURL.appendingPathComponent(
            Self.talkingDirectoryName,
            isDirectory: true
        )
        let basicExpressionDirectory = basicDirectoryURL.appendingPathComponent(
            Self.expressionDirectoryName,
            isDirectory: true
        )
        for directory in [
            rootDirectoryURL,
            talkingDirectoryURL,
            expressionDirectoryURL,
            guideDirectoryURL,
            basicDirectoryURL,
            basicTalkingDirectory,
            basicExpressionDirectory
        ] {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
        }

        try migrateLegacyUserSheetsIfNeeded()

        guard let guideData = SpeakerAvatarReferenceTemplate.pngData() else {
            throw SpeakerAvatarImageSheetStoreError.failedToCreateGuide
        }
        try writeIfChanged(
            guideData,
            to: guideDirectoryURL.appendingPathComponent(Self.guideFilename)
        )
        try writeIfChanged(
            guideData,
            to: guideDirectoryURL.appendingPathComponent(Self.talkingTemplateFilename)
        )
        try writeIfChanged(
            guideData,
            to: guideDirectoryURL.appendingPathComponent(Self.expressionTemplateFilename)
        )

        for descriptor in SpeakerAvatarBuiltInPacks.all {
            for kind in SpeakerAvatarPackKind.allCases {
                guard let sourceURL = bundledSheetURL(descriptor, kind) else {
                    throw SpeakerAvatarImageSheetStoreError.missingBundledSheet(
                        descriptor.displayName,
                        kind
                    )
                }
                let destinationDirectory = kind == .talking
                    ? basicTalkingDirectory
                    : basicExpressionDirectory
                try writeIfChanged(
                    Data(contentsOf: sourceURL),
                    to: destinationDirectory.appendingPathComponent(
                        descriptor.displayName + ".png"
                    )
                )
            }
        }
    }

    private func migrateLegacyUserSheetsIfNeeded() throws {
        let markerURL = privateRootDirectoryURL.appendingPathComponent(
            Self.legacyMigrationMarkerFilename
        )
        guard !fileManager.fileExists(atPath: markerURL.path),
              let legacyRootDirectoryURL,
              legacyRootDirectoryURL.standardizedFileURL != rootDirectoryURL.standardizedFileURL,
              fileManager.fileExists(atPath: legacyRootDirectoryURL.path) else {
            return
        }
        for (name, destination) in [
            (Self.talkingDirectoryName, talkingDirectoryURL),
            (Self.expressionDirectoryName, expressionDirectoryURL)
        ] {
            let source = legacyRootDirectoryURL.appendingPathComponent(name, isDirectory: true)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            for url in try fileManager.contentsOfDirectory(
                at: source,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                guard url.pathExtension.caseInsensitiveCompare("png") == .orderedSame,
                      (try? url.resourceValues(
                        forKeys: [.isRegularFileKey]
                      ).isRegularFile) == true else {
                    continue
                }
                let destinationURL = destination.appendingPathComponent(url.lastPathComponent)
                guard !fileManager.fileExists(atPath: destinationURL.path) else { continue }
                try fileManager.copyItem(at: url, to: destinationURL)
            }
        }
        try Data("legacy image sheet migration v1\n".utf8).write(
            to: markerURL,
            options: .atomic
        )
    }

    private func pngFiles(in directory: URL) throws -> [String: (displayName: String, url: URL)] {
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var files: [String: (displayName: String, url: URL)] = [:]
        for url in urls where url.pathExtension.caseInsensitiveCompare("png") == .orderedSame {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                continue
            }
            let displayName = url.deletingPathExtension().lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !displayName.isEmpty else { continue }
            files[Self.normalizedFilenameKey(displayName)] = (displayName, url)
        }
        return files
    }

    private func writeIfChanged(_ data: Data, to destination: URL) throws {
        if let existing = try? Data(contentsOf: destination, options: [.mappedIfSafe]),
           existing == data {
            return
        }
        try data.write(to: destination, options: .atomic)
    }

    static let sourceIdentifierPrefix = "image-sheet:"

    /// Whether the sync owns this pack: it mirrors a user Talking PNG and is
    /// removed when that file disappears (unless preserved).
    static func isImageSheetSource(_ sourceIdentifier: String?) -> Bool {
        sourceIdentifier?.hasPrefix(sourceIdentifierPrefix) == true
    }

    /// Library delete (`AVTPCK1104`): removes the user Talking/Expression PNGs
    /// that produced a synced pack, so the next sync cannot create it again.
    /// Packs the sync does not own have no public files and nothing is touched.
    func removeUserSheets(for manifest: SpeakerAvatarPackManifest) throws {
        guard let sourceIdentifier = manifest.sourceIdentifier,
              Self.isImageSheetSource(sourceIdentifier) else { return }
        lock.lock()
        defer { lock.unlock() }
        for directory in [talkingDirectoryURL, expressionDirectoryURL] {
            guard fileManager.fileExists(atPath: directory.path) else { continue }
            for (key, file) in try pngFiles(in: directory)
                where Self.sourceIdentifier(for: key) == sourceIdentifier {
                try fileManager.removeItem(at: file.url)
            }
        }
    }

    private static func sourceIdentifier(for normalizedFilename: String) -> String {
        sourceIdentifierPrefix + normalizedFilename
    }

    private static func characterReference(
        for sourceIdentifier: String,
        sourceFingerprint: String
    ) -> SpeakerAvatarCharacterReference {
        SpeakerAvatarCharacterReference(
            characterID: "image-sheet-" + stableHash([Data(sourceIdentifier.utf8)]),
            // Avatar filenames identify a character family. The content
            // fingerprint identifies an immutable version so reopening an old
            // project can never resolve to a newer same-named drawing.
            versionID: sourceFingerprint,
            isImported: true
        )
    }

    static func fingerprint(
        talkingData: Data,
        expressionData: Data
    ) -> String {
        stableHash([talkingData, expressionData])
    }

    private static func stableHash(_ components: [Data]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for component in components {
            for byte in component {
                hash ^= UInt64(byte)
                hash &*= 1_099_511_628_211
            }
            hash ^= 0xff
            hash &*= 1_099_511_628_211
        }
        return String(format: "%016llx", hash)
    }

    private static func normalizedFilenameKey(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.lowercased()
    }

    static func fileSafeDisplayName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let replaced = trimmed.unicodeScalars.map { scalar -> Character in
            if scalar == "/" || scalar == ":" || CharacterSet.controlCharacters.contains(scalar) {
                return "-"
            }
            return Character(String(scalar))
        }
        let safe = String(replaced).trimmingCharacters(in: CharacterSet(charactersIn: ".- "))
        return safe.isEmpty ? "Imported Avatar" : String(safe.prefix(80))
    }

    /// Owner request 2026-10-19: the sheet root is app-internal data outside
    /// Files. `TaptionFileStorageLayout` owns the location and moves an existing
    /// Documents root here at launch; this store never reads the old Documents root.
    static func defaultRootDirectoryURL() -> URL {
        TaptionFileStorageLayout.avatarsRootURL()
    }

    private static func defaultLegacyRootDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let documents = fileManager.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first ?? fileManager.temporaryDirectory
        return documents.resolvingSymlinksInPath().appendingPathComponent("Image Sheet", isDirectory: true)
    }

    private static func defaultBundledSheetURL(
        descriptor: SpeakerAvatarPackDescriptor,
        kind: SpeakerAvatarPackKind
    ) -> URL? {
        let resourceName = kind == .talking
            ? descriptor.talkingResourceName
            : descriptor.expressionResourceName
        return Bundle.main.url(forResource: resourceName, withExtension: "png")
            ?? Bundle.main.url(
                forResource: resourceName,
                withExtension: "png",
                subdirectory: "BuiltInAvatars/png"
            )
    }
}

private nonisolated final class SpeakerAvatarDecodedSheet: NSObject, @unchecked Sendable {
    let image: CGImage

    init(_ image: CGImage) {
        self.image = image
    }
}

/// Cost-bounded, thread-safe cache for immutable decoded 5x5 sheets. Without
/// this layer every tile token decoded the same 1,800px PNG again, which made a
/// 25-cell picker and automatic talking animation perform redundant disk I/O
/// and ImageIO work on the caller's actor.
private nonisolated final class SpeakerAvatarDecodedSheetCache: @unchecked Sendable {
    static let shared = SpeakerAvatarDecodedSheetCache()

    private let cache = NSCache<NSString, SpeakerAvatarDecodedSheet>()
    private let lock = NSLock()
    private var decodeCount = 0

    private init() {
        cache.countLimit = 16
        cache.totalCostLimit = 96 * 1_024 * 1_024
    }

    func image(
        key: String,
        decode: () -> CGImage?
    ) -> CGImage? {
        let cacheKey = key as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached.image
        }

        // ImageIO sources are immutable for a character version. Serialize
        // cold misses so concurrent preview/export requests do not decode the
        // same sheet more than once before it enters NSCache.
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache.object(forKey: cacheKey) {
            return cached.image
        }
        guard let decoded = decode() else { return nil }
        decodeCount += 1
        let (pixelCount, pixelOverflow) = decoded.width.multipliedReportingOverflow(
            by: decoded.height
        )
        let (byteCount, byteOverflow) = pixelCount.multipliedReportingOverflow(by: 4)
        let cost = pixelOverflow || byteOverflow ? 0 : byteCount
        cache.setObject(SpeakerAvatarDecodedSheet(decoded), forKey: cacheKey, cost: cost)
        return decoded
    }

    func removeAll() {
        lock.lock()
        cache.removeAllObjects()
        lock.unlock()
    }

    func resetForTests() {
        lock.lock()
        cache.removeAllObjects()
        decodeCount = 0
        lock.unlock()
    }

    var decodeCountForTests: Int {
        lock.lock()
        defer { lock.unlock() }
        return decodeCount
    }
}

nonisolated enum SpeakerAvatarPackRasterizer {
    static func invalidateDecodedSheetCache() {
        SpeakerAvatarDecodedSheetCache.shared.removeAll()
    }

    static func resetDecodedSheetCacheForTests() {
        SpeakerAvatarDecodedSheetCache.shared.resetForTests()
    }

    static var decodedSheetCountForTests: Int {
        SpeakerAvatarDecodedSheetCache.shared.decodeCountForTests
    }

    static func image(
        for token: String,
        store: SpeakerAvatarPackStore = .shared,
        targetPixelSize: Int = SpeakerAvatarPackImageQualityController.shared.targetPixelSize
    ) -> CGImage? {
        if let frame = SpeakerAvatarFrameToken.parse(token) {
            return image(
                character: frame.character,
                selection: frame.selection,
                store: store,
                targetPixelSize: targetPixelSize
            )
        }
        guard let transition = SpeakerAvatarTransitionToken.parse(token),
              let outgoing = image(
                  character: transition.character,
                  selection: transition.outgoing,
                  store: store,
                  targetPixelSize: targetPixelSize
              ),
              let incoming = image(
                  character: transition.character,
                  selection: transition.incoming,
                  store: store,
                  targetPixelSize: targetPixelSize
              ) else { return nil }
        return blend(
            outgoing: outgoing,
            incoming: incoming,
            progress: Double(transition.progressStep) / 2.0
        )
    }

    static func image(
        character: SpeakerAvatarCharacterReference,
        selection: SpeakerAvatarTileSelection,
        store: SpeakerAvatarPackStore = .shared,
        targetPixelSize: Int = SpeakerAvatarPackImageQualityController.shared.targetPixelSize
    ) -> CGImage? {
        let capabilities = character.isImported
            ? (store.manifest(for: character)?.capabilities ?? .representativeOnly)
            : .complete
        let resolvedSelection = capabilities.contains(selection)
            ? selection
            : SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        guard let sheetURL = store.sheetURL(for: character, kind: resolvedSelection.pack),
              let source = CGImageSourceCreateWithURL(
                  sheetURL as CFURL,
                  [kCGImageSourceShouldCache: false] as CFDictionary
              ) else {
            return nil
        }
        let tileSide = min(
            SpeakerAvatarPackManifest.tilePixelSize,
            max(64, targetPixelSize)
        )
        let sheetSide = tileSide * SpeakerAvatarPackManifest.gridDimension
        let sheet = SpeakerAvatarDecodedSheetCache.shared.image(
            key: sheetURL.standardizedFileURL.path + "#" + String(sheetSide)
        ) {
            if tileSide == SpeakerAvatarPackManifest.tilePixelSize {
                return CGImageSourceCreateImageAtIndex(source, 0, nil)
            }
            return CGImageSourceCreateThumbnailAtIndex(
                source,
                0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: false,
                    kCGImageSourceThumbnailMaxPixelSize: sheetSide,
                    kCGImageSourceShouldCacheImmediately: true
                ] as CFDictionary
            )
        }
        guard let sheet,
              sheet.width == sheetSide,
              sheet.height == sheetSide else { return nil }
        let zeroBased = resolvedSelection.tile - 1
        let column = zeroBased % SpeakerAvatarPackManifest.gridDimension
        let row = zeroBased / SpeakerAvatarPackManifest.gridDimension
        return sheet.cropping(to: CGRect(
            x: column * tileSide,
            y: row * tileSide,
            width: tileSide,
            height: tileSide
        ))
    }

    static func blend(
        outgoing: CGImage,
        incoming: CGImage,
        progress: Double
    ) -> CGImage? {
        let side = min(
            min(outgoing.width, outgoing.height),
            min(incoming.width, incoming.height)
        )
        guard side > 0 else { return nil }
        guard let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        let clamped = min(1, max(0, progress))
        context.setBlendMode(.copy)
        context.setAlpha(1 - clamped)
        context.draw(outgoing, in: rect)
        context.setBlendMode(.plusLighter)
        context.setAlpha(clamped)
        context.draw(incoming, in: rect)
        return context.makeImage()
    }
}

nonisolated final class SpeakerAvatarPackImageQualityController: @unchecked Sendable {
    static let shared = SpeakerAvatarPackImageQualityController()

    private let lock = NSLock()
    private var storedTargetPixelSize = SpeakerAvatarPackManifest.tilePixelSize

    private init() {}

    var targetPixelSize: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedTargetPixelSize
    }

    @discardableResult
    func update(for level: AdaptiveCacheSheddingLevel) -> Bool {
        let target: Int
        switch level {
        case .none:
            target = ProcessInfo.processInfo.isLowPowerModeEnabled ? 240 : 360
        case .trimHalf:
            target = 240
        case .purgeAll:
            target = 144
        }
        lock.lock()
        defer { lock.unlock() }
        guard storedTargetPixelSize != target else { return false }
        storedTargetPixelSize = target
        return true
    }
}

nonisolated struct SpeakerAvatarPackAvailabilityResult: Equatable, Sendable {
    let configuration: SpeakerAvatarProjectConfiguration
    let missingCharacters: [SpeakerAvatarCharacterReference]
}

nonisolated enum SpeakerAvatarPackAvailability {
    static func repairingMissingPacks(
        in configuration: SpeakerAvatarProjectConfiguration,
        store: SpeakerAvatarPackStore = .shared
    ) -> SpeakerAvatarPackAvailabilityResult {
        var repaired = configuration.normalized
        var missing: [SpeakerAvatarCharacterReference] = []
        for index in repaired.speakerBehaviors.indices {
            guard let character = repaired.speakerBehaviors[index].character else { continue }
            if store.hasPack(for: character) {
                let capabilities = character.isImported
                    ? (store.manifest(for: character)?.capabilities ?? .representativeOnly)
                    : .complete
                repaired.updateBehavior(for: index) { behavior in
                    if behavior.mode == .automatic,
                       !capabilities.supportsAutomaticTalking {
                        behavior.mode = .representative
                    }
                    if let selection = behavior.defaultSelection,
                       !capabilities.contains(selection) {
                        behavior.defaultSelection = nil
                        if behavior.mode == .manual {
                            behavior.mode = .representative
                        }
                    }
                }
                continue
            }
            if !missing.contains(character) {
                missing.append(character)
            }
            repaired.updateBehavior(for: index) { behavior in
                behavior.character = SpeakerAvatarBuiltInPacks.defaultCharacter
                behavior.mode = .representative
                behavior.defaultSelection = nil
            }
        }
        return SpeakerAvatarPackAvailabilityResult(
            configuration: repaired,
            missingCharacters: missing
        )
    }
}
