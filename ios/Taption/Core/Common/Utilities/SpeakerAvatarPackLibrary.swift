import CryptoKit
import Foundation
import TaptionAvatarPolicy

// MARK: - .taptionavatar file

nonisolated enum SpeakerAvatarPackFileError: Error, Equatable, Sendable {
    case notAnAvatarPackFile
    case unsupportedFormatVersion(Int)
    case truncated
    case fileTooLarge(byteCount: Int)
    case corruptHeader
    case sheetHashMismatch(SpeakerAvatarPackKind)
    case invalidManifest
    case validation(SpeakerAvatarPackValidationError)
}

/// The one portable file of an avatar pack (`AVTPCK1104`). Fixed-role binary
/// container, no entry names: magic, little-endian format version, header JSON
/// (pack manifest plus the byte count and SHA-256 of each sheet), the Talking
/// PNG, then the Expression PNG. Every length is bounded before it is read, the
/// hashes must match, the manifest must be schema 1 with the fixed sheet file
/// names, and both sheets go through the strict validator again on import.
nonisolated enum SpeakerAvatarPackFile {
    static let fileExtension = "taptionavatar"
    static let formatVersion: UInt32 = 1
    static let magic = Data("FNLRAVTR".utf8)
    static let maximumHeaderByteCount = 64 * 1_024
    /// Same ceiling as the strict sheet validator, per sheet.
    static let maximumSheetByteCount = 64 * 1_024 * 1_024
    static var maximumFileByteCount: Int { magic.count + 4 + 4 + maximumHeaderByteCount + 2 * (4 + maximumSheetByteCount) }

    struct Header: Codable, Equatable, Sendable {
        let formatVersion: Int
        let manifest: SpeakerAvatarPackManifest
        let talkingByteCount: Int
        let talkingSHA256: String
        let expressionByteCount: Int
        let expressionSHA256: String
    }

    struct Decoded: Sendable {
        let manifest: SpeakerAvatarPackManifest
        let talking: SpeakerAvatarValidatedSheet
        let expression: SpeakerAvatarValidatedSheet
        /// The sheet bytes exactly as carried in the file (the fingerprinted bytes).
        let talkingPNG: Data
        let expressionPNG: Data
    }

    static func encode(
        manifest: SpeakerAvatarPackManifest,
        talkingPNG: Data,
        expressionPNG: Data
    ) throws -> Data {
        guard talkingPNG.count <= maximumSheetByteCount, expressionPNG.count <= maximumSheetByteCount else {
            throw SpeakerAvatarPackFileError.fileTooLarge(byteCount: talkingPNG.count + expressionPNG.count)
        }
        let header = Header(
            formatVersion: Int(formatVersion),
            manifest: manifest,
            talkingByteCount: talkingPNG.count,
            talkingSHA256: sha256Hex(talkingPNG),
            expressionByteCount: expressionPNG.count,
            expressionSHA256: sha256Hex(expressionPNG)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let headerData = try encoder.encode(header)
        guard headerData.count <= maximumHeaderByteCount else { throw SpeakerAvatarPackFileError.corruptHeader }
        var output = Data()
        output.append(magic)
        append(UInt32(formatVersion), to: &output)
        append(UInt32(headerData.count), to: &output)
        output.append(headerData)
        append(UInt32(talkingPNG.count), to: &output)
        output.append(talkingPNG)
        append(UInt32(expressionPNG.count), to: &output)
        output.append(expressionPNG)
        return output
    }

    /// Strict decode of untrusted bytes. Nothing in the file is a path or URL.
    static func decode(_ data: Data) throws -> Decoded {
        guard data.count <= maximumFileByteCount else {
            throw SpeakerAvatarPackFileError.fileTooLarge(byteCount: data.count)
        }
        var cursor = data.startIndex
        func take(_ count: Int) throws -> Data {
            guard count >= 0, data.distance(from: cursor, to: data.endIndex) >= count else {
                throw SpeakerAvatarPackFileError.truncated
            }
            let slice = data[cursor..<cursor + count]
            cursor += count
            return Data(slice)
        }
        func takeUInt32() throws -> Int {
            let bytes = try take(4)
            return Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian)
        }
        guard data.count >= magic.count, data[data.startIndex..<data.startIndex + magic.count] == magic else {
            throw SpeakerAvatarPackFileError.notAnAvatarPackFile
        }
        cursor += magic.count
        let version = try takeUInt32()
        guard version == Int(formatVersion) else { throw SpeakerAvatarPackFileError.unsupportedFormatVersion(version) }
        let headerCount = try takeUInt32()
        guard headerCount > 0, headerCount <= maximumHeaderByteCount else { throw SpeakerAvatarPackFileError.corruptHeader }
        let headerData = try take(headerCount)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: headerData),
              header.formatVersion == Int(formatVersion) else {
            throw SpeakerAvatarPackFileError.corruptHeader
        }
        let talkingCount = try takeUInt32()
        guard talkingCount == header.talkingByteCount, talkingCount > 0, talkingCount <= maximumSheetByteCount else {
            throw SpeakerAvatarPackFileError.corruptHeader
        }
        let talkingPNG = try take(talkingCount)
        let expressionCount = try takeUInt32()
        guard expressionCount == header.expressionByteCount, expressionCount > 0, expressionCount <= maximumSheetByteCount else {
            throw SpeakerAvatarPackFileError.corruptHeader
        }
        let expressionPNG = try take(expressionCount)
        guard cursor == data.endIndex else { throw SpeakerAvatarPackFileError.corruptHeader }
        guard sha256Hex(talkingPNG) == header.talkingSHA256 else { throw SpeakerAvatarPackFileError.sheetHashMismatch(.talking) }
        guard sha256Hex(expressionPNG) == header.expressionSHA256 else { throw SpeakerAvatarPackFileError.sheetHashMismatch(.expression) }

        let manifest = header.manifest
        guard manifest.schemaVersion == SpeakerAvatarPackManifest.currentSchemaVersion,
              manifest.character.isImported,
              manifest.talkingFilename == "talking.png",
              manifest.expressionFilename == "expression.png",
              isSafeIdentifier(manifest.character.characterID),
              isSafeIdentifier(manifest.character.versionID) else {
            throw SpeakerAvatarPackFileError.invalidManifest
        }
        let talking: SpeakerAvatarValidatedSheet
        let expression: SpeakerAvatarValidatedSheet
        do {
            talking = try SpeakerAvatarPackValidator.validate(data: talkingPNG, kind: .talking)
            expression = try SpeakerAvatarPackValidator.validate(data: expressionPNG, kind: .expression)
        } catch let error as SpeakerAvatarPackValidationError {
            throw SpeakerAvatarPackFileError.validation(error)
        }
        guard manifest.talkingTiles == talking.occupiedTiles,
              manifest.expressionTiles == expression.occupiedTiles else {
            throw SpeakerAvatarPackFileError.invalidManifest
        }
        // Versions are content fingerprints. A pack the library or the in-app
        // importer created carries exactly the fingerprinted bytes, so the
        // version must equal their fingerprint. A pack the folder sync created
        // fingerprinted the user's original file bytes, which are not stored;
        // for it the manifest must at least be self-consistent
        // (`sourceFingerprint == versionID`) and the SHA-256 checks above hold.
        let carried = SpeakerAvatarImageSheetStore.fingerprint(
            talkingData: talkingPNG,
            expressionData: expressionPNG
        )
        let revalidated = SpeakerAvatarImageSheetStore.fingerprint(
            talkingData: talking.pngData,
            expressionData: expression.pngData
        )
        let versionID = manifest.character.versionID
        guard versionID == carried || versionID == revalidated
                || (manifest.sourceFingerprint == versionID && manifest.sourceFingerprint != nil) else {
            throw SpeakerAvatarPackFileError.invalidManifest
        }
        return Decoded(
            manifest: manifest,
            talking: talking,
            expression: expression,
            talkingPNG: talkingPNG,
            expressionPNG: expressionPNG
        )
    }

    static func isSafeIdentifier(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 96 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            scalar == "-" || CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII
        }
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func append(_ value: UInt32, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}

// MARK: - Library operations

nonisolated enum SpeakerAvatarPackLibraryError: Error, Equatable, Sendable {
    case packNotFound
    case emptyName
    case notEnoughFreeSpace(needed: Int64, available: Int64)
    case file(SpeakerAvatarPackFileError)
    case validation(SpeakerAvatarPackValidationError)
}

/// Rename, duplicate, delete, export and import for the private pack library
/// (`AVTPCK1104`). Packs the image-sheet sync created keep working: their
/// Talking/Expression PNGs are removed with them so the sync cannot bring
/// them back, and a renamed pack keeps its character so projects never change.
nonisolated struct SpeakerAvatarPackLibrary: Sendable {
    static let shared = SpeakerAvatarPackLibrary()
    /// Source identifier prefix for packs the library itself created; the
    /// image-sheet sync ignores them.
    static let sourceIdentifierPrefix = "avatar-pack:"

    let packStore: SpeakerAvatarPackStore
    let imageSheetStore: SpeakerAvatarImageSheetStore
    private let fileManager: FileManager

    init(
        packStore: SpeakerAvatarPackStore = .shared,
        imageSheetStore: SpeakerAvatarImageSheetStore = .shared,
        fileManager: FileManager = .default
    ) {
        self.packStore = packStore
        self.imageSheetStore = imageSheetStore
        self.fileManager = fileManager
    }

    func rename(
        _ character: SpeakerAvatarCharacterReference,
        to displayName: String
    ) throws -> SpeakerAvatarPackManifest {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SpeakerAvatarPackLibraryError.emptyName }
        guard packStore.manifest(for: character) != nil else { throw SpeakerAvatarPackLibraryError.packNotFound }
        do {
            return try packStore.updateDisplayName(for: character, to: name)
        } catch let error as SpeakerAvatarPackValidationError {
            throw SpeakerAvatarPackLibraryError.validation(error)
        }
    }

    /// A new character with the same immutable content version.
    func duplicate(
        _ character: SpeakerAvatarCharacterReference,
        displayName: String
    ) throws -> SpeakerAvatarPackManifest {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SpeakerAvatarPackLibraryError.emptyName }
        let loaded = try loadPack(character)
        let (manifest, talking, expression) = (loaded.manifest, loaded.talking, loaded.expression)
        let copy = SpeakerAvatarPackManifest(
            character: SpeakerAvatarCharacterReference(
                characterID: "avatar-pack-" + UUID().uuidString.lowercased(),
                versionID: manifest.character.versionID,
                isImported: true
            ),
            displayName: name,
            category: manifest.category,
            sourceIdentifier: Self.sourceIdentifierPrefix + UUID().uuidString.lowercased(),
            sourceFingerprint: manifest.character.versionID,
            talkingTiles: talking.occupiedTiles,
            expressionTiles: expression.occupiedTiles
        )
        do {
            return try packStore.installValidatedPack(
                manifest: copy,
                talking: talking,
                expression: expression,
                talkingPNG: loaded.talkingPNG,
                expressionPNG: loaded.expressionPNG
            )
        } catch let error as SpeakerAvatarPackValidationError {
            throw SpeakerAvatarPackLibraryError.validation(error)
        }
    }

    /// Removes the pack from the library. A project that embeds this version
    /// keeps its copy under `AvatarCharacters` and reinstalls it on open.
    func delete(_ character: SpeakerAvatarCharacterReference) throws {
        guard let manifest = packStore.manifest(for: character) else {
            throw SpeakerAvatarPackLibraryError.packNotFound
        }
        try imageSheetStore.removeUserSheets(for: manifest)
        try packStore.removePack(for: character)
    }

    /// Writes `<Display Name>.taptionavatar` into `directory` and returns its URL.
    func export(
        _ character: SpeakerAvatarCharacterReference,
        to directory: URL
    ) throws -> URL {
        let loaded = try loadPack(character)
        let manifest = loaded.manifest
        let data: Data
        do {
            data = try SpeakerAvatarPackFile.encode(
                manifest: manifest,
                talkingPNG: loaded.talkingPNG,
                expressionPNG: loaded.expressionPNG
            )
        } catch let error as SpeakerAvatarPackFileError {
            throw SpeakerAvatarPackLibraryError.file(error)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let needed = Int64(data.count) * 2
        if let available = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage, available < needed {
            throw SpeakerAvatarPackLibraryError.notEnoughFreeSpace(needed: needed, available: available)
        }
        let filename = SpeakerAvatarImageSheetStore.fileSafeDisplayName(manifest.displayName)
            + "." + SpeakerAvatarPackFile.fileExtension
        let url = directory.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Strict import of an untrusted `.taptionavatar`. The file's character and
    /// version are kept so a project that references them resolves on this
    /// device; the source identifier is rewritten so the image-sheet sync, which
    /// has no PNG for it, never removes it. An identical pack already in the
    /// library is returned unchanged.
    func importPackFile(at url: URL) throws -> SpeakerAvatarPackManifest {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw SpeakerAvatarPackLibraryError.file(.notAnAvatarPackFile)
        }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > SpeakerAvatarPackFile.maximumFileByteCount {
            throw SpeakerAvatarPackLibraryError.file(.fileTooLarge(byteCount: size))
        }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.mappedIfSafe])
        } catch {
            throw SpeakerAvatarPackLibraryError.file(.notAnAvatarPackFile)
        }
        return try importPackFile(data: data)
    }

    func importPackFile(data: Data) throws -> SpeakerAvatarPackManifest {
        let decoded: SpeakerAvatarPackFile.Decoded
        do {
            decoded = try SpeakerAvatarPackFile.decode(data)
        } catch let error as SpeakerAvatarPackFileError {
            throw SpeakerAvatarPackLibraryError.file(error)
        }
        let source = decoded.manifest
        let sourceIdentifier = SpeakerAvatarImageSheetStore.isImageSheetSource(source.sourceIdentifier)
            ? Self.sourceIdentifierPrefix + source.character.characterID
            : (source.sourceIdentifier ?? Self.sourceIdentifierPrefix + source.character.characterID)
        let manifest = SpeakerAvatarPackManifest(
            character: source.character,
            displayName: source.displayName,
            category: source.category,
            sourceIdentifier: sourceIdentifier,
            sourceFingerprint: source.character.versionID,
            talkingTiles: decoded.talking.occupiedTiles,
            expressionTiles: decoded.expression.occupiedTiles,
            createdAt: source.createdAt
        )
        do {
            return try packStore.installValidatedPack(
                manifest: manifest,
                talking: decoded.talking,
                expression: decoded.expression,
                talkingPNG: decoded.talkingPNG,
                expressionPNG: decoded.expressionPNG
            )
        } catch let error as SpeakerAvatarPackValidationError {
            throw SpeakerAvatarPackLibraryError.validation(error)
        }
    }

    struct LoadedPack: Sendable {
        let manifest: SpeakerAvatarPackManifest
        let talking: SpeakerAvatarValidatedSheet
        let expression: SpeakerAvatarValidatedSheet
        let talkingPNG: Data
        let expressionPNG: Data
    }

    func loadPack(_ character: SpeakerAvatarCharacterReference) throws -> LoadedPack {
        guard let manifest = packStore.manifest(for: character),
              let talkingURL = packStore.sheetURL(for: character, kind: .talking),
              let expressionURL = packStore.sheetURL(for: character, kind: .expression),
              let talkingData = try? Data(contentsOf: talkingURL),
              let expressionData = try? Data(contentsOf: expressionURL) else {
            throw SpeakerAvatarPackLibraryError.packNotFound
        }
        do {
            return LoadedPack(
                manifest: manifest,
                talking: try SpeakerAvatarPackValidator.validate(data: talkingData, kind: .talking),
                expression: try SpeakerAvatarPackValidator.validate(data: expressionData, kind: .expression),
                talkingPNG: talkingData,
                expressionPNG: expressionData
            )
        } catch let error as SpeakerAvatarPackValidationError {
            throw SpeakerAvatarPackLibraryError.validation(error)
        }
    }
}
