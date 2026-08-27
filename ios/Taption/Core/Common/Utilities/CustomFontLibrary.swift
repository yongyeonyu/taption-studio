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
        importedFont(named: name) != nil
    }

    nonisolated func importedFont(named name: String) -> CustomFontAsset? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let fonts = normalized.importedFonts
        return fonts.first { $0.postScriptName == trimmed }
            ?? fonts.first { $0.familyName == trimmed }
            ?? fonts.first { $0.displayName == trimmed }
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

struct CustomFontLibraryRegistrationFailure: Equatable, Sendable {
    let font: CustomFontAsset
    let error: CustomFontLibraryStoreError
}

struct CustomFontLibraryRegistrationResult: Equatable, Sendable {
    let snapshot: CustomFontLibrarySnapshot
    let failures: [CustomFontLibraryRegistrationFailure]
    let libraryError: CustomFontLibraryStoreError?

    nonisolated init(
        snapshot: CustomFontLibrarySnapshot,
        failures: [CustomFontLibraryRegistrationFailure],
        libraryError: CustomFontLibraryStoreError? = nil
    ) {
        self.snapshot = snapshot
        self.failures = failures
        self.libraryError = libraryError
    }

    nonisolated func failure(forFontName name: String) -> CustomFontLibraryStoreError? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return failures.first { failure in
            failure.font.postScriptName == trimmed
                || failure.font.familyName == trimmed
                || failure.font.displayName == trimmed
        }?.error
    }
}

struct CustomFontPendingDeletion: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case transactionID
        case originalFilename
        case stagedFilename
    }

    let transactionID: String
    let originalFilename: String
    let stagedFilename: String

    nonisolated init(
        transactionID: String,
        originalFilename: String,
        stagedFilename: String
    ) {
        self.transactionID = transactionID
        self.originalFilename = originalFilename
        self.stagedFilename = stagedFilename
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            transactionID: try container.decode(String.self, forKey: .transactionID),
            originalFilename: try container.decode(String.self, forKey: .originalFilename),
            stagedFilename: try container.decode(String.self, forKey: .stagedFilename)
        )
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(transactionID, forKey: .transactionID)
        try container.encode(originalFilename, forKey: .originalFilename)
        try container.encode(stagedFilename, forKey: .stagedFilename)
    }

    nonisolated static func == (
        lhs: CustomFontPendingDeletion,
        rhs: CustomFontPendingDeletion
    ) -> Bool {
        lhs.transactionID == rhs.transactionID
            && lhs.originalFilename == rhs.originalFilename
            && lhs.stagedFilename == rhs.stagedFilename
    }
}

struct CustomFontLibraryStore: Sendable {
    nonisolated static let allowedFileExtensions: Set<String> = ["otf", "ttf"]
    private nonisolated static let deletionArtifactPrefix = ".deleting-"

    let baseDirectoryURL: URL
    let metadataURL: URL
    private let registerFontHandler: @Sendable (URL) throws -> Void
    private let unregisterFontHandler: @Sendable (URL) throws -> Void
    private let metadataWriter: @Sendable (Data, URL) throws -> Void

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.metadataURL = resolvedBaseDirectoryURL.appendingPathComponent("library.json")
        self.registerFontHandler = { try Self.registerFontUsingCoreText(at: $0) }
        self.unregisterFontHandler = { try Self.unregisterFontUsingCoreText(at: $0) }
        self.metadataWriter = { data, url in
            try data.write(to: url, options: .atomic)
        }
    }

    init(
        baseDirectoryURL: URL,
        registerFont: @escaping @Sendable (URL) throws -> Void,
        unregisterFont: @escaping @Sendable (URL) throws -> Void,
        metadataWriter: @escaping @Sendable (Data, URL) throws -> Void
    ) {
        self.baseDirectoryURL = baseDirectoryURL
        self.metadataURL = baseDirectoryURL.appendingPathComponent("library.json")
        self.registerFontHandler = registerFont
        self.unregisterFontHandler = unregisterFont
        self.metadataWriter = metadataWriter
    }

    nonisolated func loadSnapshot() throws -> CustomFontLibrarySnapshot {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            return CustomFontLibrarySnapshot()
        }
        do {
            let data = try Data(contentsOf: metadataURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(CustomFontLibrarySnapshot.self, from: data).normalized
            try recoverPendingDeletions(
                referencedFilenames: Set(decoded.importedFonts.map(\.filename))
            )
            return CustomFontLibrarySnapshot(
                importedFonts: decoded.importedFonts.filter { font in
                    fileManager.fileExists(atPath: fileURL(for: font).path)
                }
            ).normalized
        } catch {
            throw CustomFontLibraryStoreError.libraryLoadFailed(error.localizedDescription)
        }
    }

    nonisolated func saveSnapshot(_ snapshot: CustomFontLibrarySnapshot) throws {
        let normalized = snapshot.normalized
        do {
            try writeSnapshot(normalized)
        } catch {
            throw CustomFontLibraryStoreError.librarySaveFailed(error.localizedDescription)
        }
        try? removeOrphanedFontFiles(keeping: Set(normalized.importedFonts.map(\.filename)))
    }

    nonisolated func importAndSaveFont(
        from sourceURL: URL
    ) throws -> (font: CustomFontAsset, snapshot: CustomFontLibrarySnapshot) {
        let original = try loadSnapshot()
        let font = try prepareOwnedFont(from: sourceURL)
        let replacedFont = original.normalized.importedFonts.first {
            $0.postScriptName == font.postScriptName
        }
        var updated = original
        updated.upsertImportedFont(font)

        do {
            if let replacedFont {
                try unregisterFontHandler(fileURL(for: replacedFont))
            }
            try registerFontHandler(fileURL(for: font))
            do {
                try writeSnapshot(updated)
            } catch {
                throw CustomFontLibraryStoreError.librarySaveFailed(error.localizedDescription)
            }
        } catch {
            let rollbackFailures = rollbackFontReplacement(
                newFont: font,
                replacedFont: replacedFont
            )
            guard !rollbackFailures.isEmpty else { throw error }
            throw Self.replacementFailure(
                primary: error,
                rollbackFailures: rollbackFailures
            )
        }

        try? removeOrphanedFontFiles(keeping: Set(updated.importedFonts.map(\.filename)))
        return (font, updated)
    }

    nonisolated func deleteImportedFont(_ font: CustomFontAsset) throws -> CustomFontLibrarySnapshot {
        let original = try loadSnapshot()
        guard original.importedFonts.contains(where: { stored in
            stored.id == font.id && stored.filename == font.filename
        }) else {
            return original
        }

        let fileManager = FileManager.default
        let fontURL = fileURL(for: font)
        let transactionID = UUID().uuidString.lowercased()
        let stagedFilename = Self.deletionArtifactPrefix
            + transactionID
            + "-"
            + font.filename
        let stagedURL = baseDirectoryURL.appendingPathComponent(stagedFilename)
        let pendingDeletion = CustomFontPendingDeletion(
            transactionID: transactionID,
            originalFilename: font.filename,
            stagedFilename: stagedFilename
        )
        let journalURL = pendingDeletionJournalURL(for: transactionID)

        do {
            try unregisterFontHandler(fontURL)
            try writePendingDeletion(pendingDeletion, to: journalURL)
        } catch {
            var rollbackFailures: [String] = []
            do {
                try registerFontHandler(fontURL)
            } catch {
                rollbackFailures.append("font registration: \(error.localizedDescription)")
            }
            try? fileManager.removeItem(at: journalURL)
            throw Self.deletionFailure(
                primary: error,
                rollbackFailures: rollbackFailures
            )
        }

        do {
            try fileManager.moveItem(at: fontURL, to: stagedURL)
        } catch {
            var rollbackFailures: [String] = []
            try? fileManager.removeItem(at: journalURL)
            do {
                try registerFontHandler(fontURL)
            } catch {
                rollbackFailures.append("font registration: \(error.localizedDescription)")
            }
            throw Self.deletionFailure(
                primary: error,
                rollbackFailures: rollbackFailures
            )
        }

        var updated = original
        updated.importedFonts.removeAll { stored in
            stored.id == font.id && stored.filename == font.filename
        }
        updated = updated.normalized

        do {
            try writeSnapshot(updated)
        } catch {
            var rollbackFailures: [String] = []
            var restoredFile = false
            do {
                try fileManager.moveItem(at: stagedURL, to: fontURL)
                restoredFile = true
            } catch {
                rollbackFailures.append("font restore: \(error.localizedDescription)")
            }
            if restoredFile {
                try? fileManager.removeItem(at: journalURL)
                do {
                    try registerFontHandler(fontURL)
                } catch {
                    rollbackFailures.append("font registration: \(error.localizedDescription)")
                }
            }
            throw Self.deletionFailure(
                primary: error,
                rollbackFailures: rollbackFailures
            )
        }

        do {
            try fileManager.removeItem(at: stagedURL)
        } catch {
            let deletionError = error
            var rollbackFailures: [String] = []
            var restoredManifest = false
            do {
                try writeSnapshot(original)
                restoredManifest = true
            } catch {
                rollbackFailures.append("manifest restore: \(error.localizedDescription)")
            }
            if restoredManifest {
                var restoredFile = false
                do {
                    try fileManager.moveItem(at: stagedURL, to: fontURL)
                    restoredFile = true
                } catch {
                    rollbackFailures.append("font restore: \(error.localizedDescription)")
                }
                if restoredFile {
                    try? fileManager.removeItem(at: journalURL)
                    do {
                        try registerFontHandler(fontURL)
                    } catch {
                        rollbackFailures.append("font registration: \(error.localizedDescription)")
                    }
                }
            }
            throw Self.deletionFailure(
                primary: deletionError,
                rollbackFailures: rollbackFailures
            )
        }

        try? fileManager.removeItem(at: journalURL)
        return updated
    }

    nonisolated func importFont(from sourceURL: URL) throws -> CustomFontAsset {
        let font = try prepareOwnedFont(from: sourceURL)
        do {
            try registerFontHandler(fileURL(for: font))
        } catch {
            try? FileManager.default.removeItem(at: fileURL(for: font))
            throw error
        }
        return font
    }

    private nonisolated func prepareOwnedFont(from sourceURL: URL) throws -> CustomFontAsset {
        guard Self.isAllowedFontFile(sourceURL) else {
            throw CustomFontLibraryStoreError.unsupportedFileType
        }

        let didAccessSecurityScope = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let data: Data
        do {
            data = try Data(contentsOf: sourceURL)
        } catch {
            throw CustomFontLibraryStoreError.sourceReadFailed(error.localizedDescription)
        }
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
        do {
            try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        } catch {
            throw CustomFontLibraryStoreError.ownedCopyFailed(error.localizedDescription)
        }

        let fontID = UUID().uuidString.lowercased()
        let fileExtension = sourceURL.pathExtension.lowercased()
        let filename = "font-\(fontID).\(fileExtension)"
        let destinationURL = baseDirectoryURL.appendingPathComponent(filename)
        do {
            try data.write(to: destinationURL, options: .atomic)
        } catch {
            throw CustomFontLibraryStoreError.ownedCopyFailed(error.localizedDescription)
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
        registerInstalledFontResult().snapshot
    }

    nonisolated func registerInstalledFontResult() -> CustomFontLibraryRegistrationResult {
        let snapshot: CustomFontLibrarySnapshot
        do {
            snapshot = try loadSnapshot()
        } catch let error as CustomFontLibraryStoreError {
            return CustomFontLibraryRegistrationResult(
                snapshot: CustomFontLibrarySnapshot(),
                failures: [],
                libraryError: error
            )
        } catch {
            return CustomFontLibraryRegistrationResult(
                snapshot: CustomFontLibrarySnapshot(),
                failures: [],
                libraryError: .libraryLoadFailed(error.localizedDescription)
            )
        }
        var registeredFonts: [CustomFontAsset] = []
        var failures: [CustomFontLibraryRegistrationFailure] = []
        for font in snapshot.normalized.importedFonts {
            do {
                try registerFontHandler(fileURL(for: font))
                registeredFonts.append(font)
            } catch let error as CustomFontLibraryStoreError {
                failures.append(CustomFontLibraryRegistrationFailure(font: font, error: error))
            } catch {
                failures.append(
                    CustomFontLibraryRegistrationFailure(
                        font: font,
                        error: .registrationFailed(
                            reason: error.localizedDescription,
                            domain: (error as NSError).domain,
                            code: (error as NSError).code
                        )
                    )
                )
            }
        }
        // A launch-time registration failure can be transient (protected file,
        // memory pressure, or a temporarily unavailable provider). Exclude the
        // face from this process snapshot so renderers cannot silently claim it,
        // but preserve both the manifest row and font bytes for a later retry.
        return CustomFontLibraryRegistrationResult(
            snapshot: CustomFontLibrarySnapshot(importedFonts: registeredFonts).normalized,
            failures: failures
        )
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

    nonisolated func pendingDeletionJournalURL(for transactionID: String) -> URL {
        baseDirectoryURL.appendingPathComponent(
            Self.deletionArtifactPrefix + transactionID + ".json"
        )
    }

    private nonisolated static func registerFontUsingCoreText(at url: URL) throws {
        var registrationError: Unmanaged<CFError>?
        let didRegister = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &registrationError)
        guard !didRegister else { return }

        let error = registrationError?.takeRetainedValue()
        if let error, Self.isUsableRegistrationError(error, for: url) {
            return
        }
        throw CustomFontLibraryStoreError.registrationFailed(
            reason: error?.localizedDescription,
            domain: error.map { CFErrorGetDomain($0) as String },
            code: error.map { Int(CFErrorGetCode($0)) }
        )
    }

    private nonisolated static func unregisterFontUsingCoreText(at url: URL) throws {
        var registrationError: Unmanaged<CFError>?
        let didUnregister = CTFontManagerUnregisterFontsForURL(
            url as CFURL,
            .process,
            &registrationError
        )
        guard !didUnregister else { return }

        let error = registrationError?.takeRetainedValue()
        if let error,
           CFErrorGetDomain(error) == kCTFontManagerErrorDomain,
           CFErrorGetCode(error) == CTFontManagerError.notRegistered.rawValue {
            return
        }
        throw CustomFontLibraryStoreError.registrationFailed(
            reason: error?.localizedDescription,
            domain: error.map { CFErrorGetDomain($0) as String },
            code: error.map { Int(CFErrorGetCode($0)) }
        )
    }

    private nonisolated func writeSnapshot(_ snapshot: CustomFontLibrarySnapshot) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot.normalized)
        try metadataWriter(data, metadataURL)
    }

    private nonisolated func writePendingDeletion(
        _ pendingDeletion: CustomFontPendingDeletion,
        to journalURL: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(pendingDeletion)
        try data.write(to: journalURL, options: .atomic)
    }

    private nonisolated func recoverPendingDeletions(
        referencedFilenames: Set<String>
    ) throws {
        let fileManager = FileManager.default
        let urls = try fileManager.contentsOfDirectory(
            at: baseDirectoryURL,
            includingPropertiesForKeys: nil
        )
        let decoder = JSONDecoder()

        for journalURL in urls where Self.isPendingDeletionJournal(journalURL) {
            guard let data = try? Data(contentsOf: journalURL),
                  let pendingDeletion = try? decoder.decode(
                    CustomFontPendingDeletion.self,
                    from: data
                  ),
                  pendingDeletionJournalURL(
                    for: pendingDeletion.transactionID
                  ).standardizedFileURL == journalURL.standardizedFileURL,
                  Self.isSafeOwnedFilename(pendingDeletion.originalFilename),
                  Self.isSafeStagedFilename(
                    pendingDeletion.stagedFilename,
                    transactionID: pendingDeletion.transactionID,
                    originalFilename: pendingDeletion.originalFilename
                  ) else {
                continue
            }

            let originalURL = baseDirectoryURL.appendingPathComponent(
                pendingDeletion.originalFilename
            )
            let stagedURL = baseDirectoryURL.appendingPathComponent(
                pendingDeletion.stagedFilename
            )
            let originalExists = fileManager.fileExists(atPath: originalURL.path)
            let stagedExists = fileManager.fileExists(atPath: stagedURL.path)

            if referencedFilenames.contains(pendingDeletion.originalFilename) {
                if !originalExists {
                    guard stagedExists else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    try fileManager.moveItem(at: stagedURL, to: originalURL)
                } else if stagedExists {
                    try? fileManager.removeItem(at: stagedURL)
                }
            } else if stagedExists {
                try? fileManager.removeItem(at: stagedURL)
            }

            if !fileManager.fileExists(atPath: stagedURL.path) {
                try? fileManager.removeItem(at: journalURL)
            }
        }
    }

    private nonisolated func removeOrphanedFontFiles(keeping filenames: Set<String>) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: baseDirectoryURL.path) else { return }
        let urls = try fileManager.contentsOfDirectory(
            at: baseDirectoryURL,
            includingPropertiesForKeys: nil
        )
        for url in urls where Self.isAllowedFontFile(url)
            && !url.lastPathComponent.hasPrefix(Self.deletionArtifactPrefix)
            && !filenames.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
        }
    }

    private nonisolated func rollbackFontReplacement(
        newFont: CustomFontAsset,
        replacedFont: CustomFontAsset?
    ) -> [String] {
        let fileManager = FileManager.default
        let newFontURL = fileURL(for: newFont)
        var failures: [String] = []
        do {
            try unregisterFontHandler(newFontURL)
        } catch {
            failures.append("new font unregister: \(error.localizedDescription)")
        }
        if let replacedFont {
            do {
                try registerFontHandler(fileURL(for: replacedFont))
            } catch {
                failures.append("previous font registration: \(error.localizedDescription)")
            }
        }
        if fileManager.fileExists(atPath: newFontURL.path) {
            do {
                try fileManager.removeItem(at: newFontURL)
            } catch {
                failures.append("new font removal: \(error.localizedDescription)")
            }
        }
        return failures
    }

    private nonisolated static func replacementFailure(
        primary: Error,
        rollbackFailures: [String]
    ) -> CustomFontLibraryStoreError {
        let rollback = "rollback failed (\(rollbackFailures.joined(separator: "; ")))"
        if let storeError = primary as? CustomFontLibraryStoreError,
           case .registrationFailed(let reason, let domain, let code) = storeError {
            return .registrationFailed(
                reason: [reason, rollback].compactMap { $0 }.joined(separator: "; "),
                domain: domain,
                code: code
            )
        }
        if let storeError = primary as? CustomFontLibraryStoreError,
           case .librarySaveFailed(let reason) = storeError {
            return .librarySaveFailed(
                [reason, rollback].compactMap { $0 }.joined(separator: "; ")
            )
        }
        return .librarySaveFailed(
            "\(primary.localizedDescription); \(rollback)"
        )
    }

    private nonisolated static func deletionFailure(
        primary: Error,
        rollbackFailures: [String]
    ) -> CustomFontLibraryStoreError {
        guard !rollbackFailures.isEmpty else {
            return .deletionFailed(primary.localizedDescription)
        }
        return .deletionFailed(
            "\(primary.localizedDescription); rollback failed ("
                + rollbackFailures.joined(separator: "; ")
                + ")"
        )
    }

    private nonisolated static func isUsableRegistrationError(
        _ error: CFError,
        for url: URL
    ) -> Bool {
        guard CFErrorGetDomain(error) == kCTFontManagerErrorDomain else {
            return false
        }
        let code = CFErrorGetCode(error)
        if code == CTFontManagerError.alreadyRegistered.rawValue {
            return true
        }
        guard code == CTFontManagerError.duplicatedName.rawValue else {
            return false
        }
        return registeredFontBytesMatchFile(at: url)
    }

    private nonisolated static func registeredFontBytesMatchFile(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let provider = CGDataProvider(data: data as CFData),
              let font = CGFont(provider),
              let postScriptName = font.postScriptName,
              let registeredURL = CTFontCopyAttribute(
                CTFontCreateWithName(postScriptName, 12, nil),
                kCTFontURLAttribute
              ) as? URL,
              let registeredData = try? Data(contentsOf: registeredURL) else {
            return false
        }
        return registeredData == data
    }

    private nonisolated static func isPendingDeletionJournal(_ url: URL) -> Bool {
        let filename = url.lastPathComponent
        return filename.hasPrefix(deletionArtifactPrefix) && url.pathExtension == "json"
    }

    private nonisolated static func isSafeOwnedFilename(_ filename: String) -> Bool {
        URL(fileURLWithPath: filename).lastPathComponent == filename
            && filename.hasPrefix("font-")
            && allowedFileExtensions.contains(
                URL(fileURLWithPath: filename).pathExtension.lowercased()
            )
    }

    private nonisolated static func isSafeStagedFilename(
        _ filename: String,
        transactionID: String,
        originalFilename: String
    ) -> Bool {
        UUID(uuidString: transactionID) != nil
            && filename == deletionArtifactPrefix
                + transactionID.lowercased()
                + "-"
                + originalFilename
    }
}

enum CustomFontLibraryCatalog {
    nonisolated static let sharedStore = CustomFontLibraryStore()
    nonisolated private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cachedResult: CustomFontLibraryRegistrationResult?

    nonisolated static func registeredSnapshot(forceReload: Bool = false) -> CustomFontLibrarySnapshot {
        registeredResult(forceReload: forceReload).snapshot
    }

    nonisolated static func registrationFailure(forFontName name: String) -> CustomFontLibraryStoreError? {
        registeredResult().failure(forFontName: name)
    }

    nonisolated static func libraryFailure() -> CustomFontLibraryStoreError? {
        registeredResult().libraryError
    }

    private nonisolated static func registeredResult(
        forceReload: Bool = false
    ) -> CustomFontLibraryRegistrationResult {
        cacheLock.lock()
        if !forceReload, let cachedResult {
            cacheLock.unlock()
            return cachedResult
        }
        cacheLock.unlock()

        let result = sharedStore.registerInstalledFontResult()
        cacheLock.lock()
        cachedResult = result
        cacheLock.unlock()
        return result
    }

    nonisolated static func updateCachedSnapshot(_ snapshot: CustomFontLibrarySnapshot) {
        cacheLock.lock()
        cachedResult = CustomFontLibraryRegistrationResult(
            snapshot: snapshot.normalized,
            failures: []
        )
        cacheLock.unlock()
    }
}

enum CustomFontLibraryStoreError: Error, Equatable, Sendable {
    case unsupportedFileType
    case sourceReadFailed(String?)
    case invalidFontFile
    case missingFontName
    case ownedCopyFailed(String?)
    case registrationFailed(reason: String?, domain: String?, code: Int?)
    case libraryLoadFailed(String?)
    case librarySaveFailed(String?)
    case deletionFailed(String?)

}
