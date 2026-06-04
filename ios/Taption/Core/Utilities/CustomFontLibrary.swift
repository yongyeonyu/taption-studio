import CoreGraphics
import CoreText
import Foundation

struct CustomFontAsset: Identifiable, Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case id
        case filename
        case displayName
        case postScriptName
        case familyName
        case createdAt
    }

    let id: String
    let filename: String
    let displayName: String
    let postScriptName: String
    let familyName: String
    let createdAt: Date

    nonisolated var fontName: String {
        postScriptName
    }

    nonisolated init(
        id: String,
        filename: String,
        displayName: String,
        postScriptName: String,
        familyName: String,
        createdAt: Date
    ) {
        self.id = id
        self.filename = filename
        self.displayName = displayName
        self.postScriptName = postScriptName
        self.familyName = familyName
        self.createdAt = createdAt
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            filename: try container.decode(String.self, forKey: .filename),
            displayName: try container.decode(String.self, forKey: .displayName),
            postScriptName: try container.decode(String.self, forKey: .postScriptName),
            familyName: try container.decode(String.self, forKey: .familyName),
            createdAt: try container.decode(Date.self, forKey: .createdAt)
        )
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(filename, forKey: .filename)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(postScriptName, forKey: .postScriptName)
        try container.encode(familyName, forKey: .familyName)
        try container.encode(createdAt, forKey: .createdAt)
    }

    nonisolated static func == (lhs: CustomFontAsset, rhs: CustomFontAsset) -> Bool {
        lhs.id == rhs.id
            && lhs.filename == rhs.filename
            && lhs.displayName == rhs.displayName
            && lhs.postScriptName == rhs.postScriptName
            && lhs.familyName == rhs.familyName
            && lhs.createdAt == rhs.createdAt
    }
}

struct CustomFontLibrarySnapshot: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case importedFonts
    }

    var importedFonts: [CustomFontAsset]

    nonisolated init(importedFonts: [CustomFontAsset] = []) {
        self.importedFonts = importedFonts
    }

    nonisolated var normalized: CustomFontLibrarySnapshot {
        var latestByPostScriptName: [String: CustomFontAsset] = [:]
        for font in importedFonts where !font.postScriptName.isEmpty && !font.filename.isEmpty {
            if let existing = latestByPostScriptName[font.postScriptName],
               existing.createdAt > font.createdAt {
                continue
            }
            latestByPostScriptName[font.postScriptName] = font
        }
        let sortedFonts = latestByPostScriptName.values.sorted { lhs, rhs in
            if lhs.createdAt == rhs.createdAt {
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
            return lhs.createdAt < rhs.createdAt
        }
        return CustomFontLibrarySnapshot(importedFonts: sortedFonts)
    }

    nonisolated func containsFontName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return normalized.importedFonts.contains { font in
            font.postScriptName == trimmed || font.familyName == trimmed
        }
    }

    nonisolated mutating func upsertImportedFont(_ font: CustomFontAsset) {
        importedFonts.removeAll { existing in
            existing.id == font.id || existing.postScriptName == font.postScriptName
        }
        importedFonts.append(font)
        self = normalized
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            importedFonts: try container.decodeIfPresent([CustomFontAsset].self, forKey: .importedFonts) ?? []
        )
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(importedFonts, forKey: .importedFonts)
    }

    nonisolated static func == (lhs: CustomFontLibrarySnapshot, rhs: CustomFontLibrarySnapshot) -> Bool {
        lhs.importedFonts == rhs.importedFonts
    }
}

struct CustomFontLibraryStore: Sendable {
    nonisolated static let allowedFileExtensions: Set<String> = ["otf", "ttf"]

    let baseDirectoryURL: URL
    let metadataURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.metadataURL = resolvedBaseDirectoryURL.appendingPathComponent("library.json")
    }

    nonisolated func loadSnapshot() throws -> CustomFontLibrarySnapshot {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            return CustomFontLibrarySnapshot()
        }
        let data = try Data(contentsOf: metadataURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(CustomFontLibrarySnapshot.self, from: data).normalized
        return CustomFontLibrarySnapshot(
            importedFonts: decoded.importedFonts.filter { font in
                fileManager.fileExists(atPath: fileURL(for: font).path)
            }
        ).normalized
    }

    nonisolated func saveSnapshot(_ snapshot: CustomFontLibrarySnapshot) throws {
        let normalized = snapshot.normalized
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(normalized)
        try data.write(to: metadataURL, options: .atomic)
        try removeOrphanedFontFiles(keeping: Set(normalized.importedFonts.map(\.filename)))
    }

    nonisolated func importFont(from sourceURL: URL) throws -> CustomFontAsset {
        guard Self.isAllowedFontFile(sourceURL) else {
            throw CustomFontLibraryStoreError.unsupportedFileType
        }

        let didAccessSecurityScope = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: sourceURL)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgFont = CGFont(provider) else {
            throw CustomFontLibraryStoreError.invalidFontFile
        }
        guard let postScriptName = cgFont.postScriptName as String?,
              !postScriptName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CustomFontLibraryStoreError.missingFontName
        }

        let ctFont = CTFontCreateWithGraphicsFont(cgFont, 12, nil, nil)
        let familyName = (CTFontCopyFamilyName(ctFont) as String)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fullName = (CTFontCopyFullName(ctFont) as String)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = fullName.isEmpty ? postScriptName : fullName

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)

        let fontID = UUID().uuidString.lowercased()
        let fileExtension = sourceURL.pathExtension.lowercased()
        let filename = "font-\(fontID).\(fileExtension)"
        let destinationURL = baseDirectoryURL.appendingPathComponent(filename)
        try data.write(to: destinationURL, options: .atomic)
        do {
            try registerFont(at: destinationURL)
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }

        return CustomFontAsset(
            id: fontID,
            filename: filename,
            displayName: displayName,
            postScriptName: postScriptName,
            familyName: familyName.isEmpty ? postScriptName : familyName,
            createdAt: Date()
        )
    }

    nonisolated func registerInstalledFonts() -> CustomFontLibrarySnapshot {
        guard let snapshot = try? loadSnapshot() else {
            return CustomFontLibrarySnapshot()
        }
        let registeredFonts = snapshot.normalized.importedFonts.filter { font in
            do {
                try registerFont(at: fileURL(for: font))
                return true
            } catch {
                return false
            }
        }
        let registeredSnapshot = CustomFontLibrarySnapshot(importedFonts: registeredFonts).normalized
        if registeredSnapshot != snapshot.normalized {
            try? saveSnapshot(registeredSnapshot)
        }
        return registeredSnapshot
    }

    nonisolated func fileURL(for font: CustomFontAsset) -> URL {
        baseDirectoryURL.appendingPathComponent(font.filename)
    }

    nonisolated static func isAllowedFontFile(_ url: URL) -> Bool {
        allowedFileExtensions.contains(url.pathExtension.lowercased())
    }

    nonisolated static func defaultBaseDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let applicationSupportDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return applicationSupportDirectory
            .appendingPathComponent("Taption", isDirectory: true)
            .appendingPathComponent("Fonts", isDirectory: true)
    }

    private nonisolated func registerFont(at url: URL) throws {
        var registrationError: Unmanaged<CFError>?
        let didRegister = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &registrationError)
        guard !didRegister else { return }

        let error = registrationError?.takeRetainedValue()
        if let error, Self.isAlreadyRegisteredError(error) {
            return
        }
        throw CustomFontLibraryStoreError.registrationFailed(error?.localizedDescription)
    }

    private nonisolated func removeOrphanedFontFiles(keeping filenames: Set<String>) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: baseDirectoryURL.path) else { return }
        let urls = try fileManager.contentsOfDirectory(
            at: baseDirectoryURL,
            includingPropertiesForKeys: nil
        )
        for url in urls where Self.isAllowedFontFile(url) && !filenames.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
        }
    }

    private nonisolated static func isAlreadyRegisteredError(_ error: CFError) -> Bool {
        CFErrorGetDomain(error) == kCTFontManagerErrorDomain
            && CFErrorGetCode(error) == CTFontManagerError.alreadyRegistered.rawValue
    }
}

enum CustomFontLibraryCatalog {
    nonisolated static let sharedStore = CustomFontLibraryStore()
    nonisolated private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cachedSnapshot: CustomFontLibrarySnapshot?

    nonisolated static func registeredSnapshot(forceReload: Bool = false) -> CustomFontLibrarySnapshot {
        cacheLock.lock()
        if !forceReload, let cachedSnapshot {
            cacheLock.unlock()
            return cachedSnapshot
        }
        cacheLock.unlock()

        let snapshot = sharedStore.registerInstalledFonts()
        updateCachedSnapshot(snapshot)
        return snapshot
    }

    nonisolated static func updateCachedSnapshot(_ snapshot: CustomFontLibrarySnapshot) {
        cacheLock.lock()
        cachedSnapshot = snapshot.normalized
        cacheLock.unlock()
    }
}

enum CustomFontLibraryStoreError: LocalizedError, Equatable {
    case unsupportedFileType
    case invalidFontFile
    case missingFontName
    case registrationFailed(String?)

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType:
            return "Choose a .ttf or .otf font file."
        case .invalidFontFile:
            return "The selected file is not a valid font."
        case .missingFontName:
            return "The selected font has no usable name."
        case .registrationFailed(let reason):
            if let reason, !reason.isEmpty {
                return "The selected font could not be registered: \(reason)"
            }
            return "The selected font could not be registered."
        }
    }
}
