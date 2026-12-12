import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import Taption

@Suite(.serialized)
struct CustomFontLibraryStoreTests {
    @Test func snapshotDeduplicatesImportedFontsByPostScriptName() {
        let older = CustomFontAsset(
            id: "older",
            filename: "font-older.ttf",
            displayName: "Demo Regular",
            postScriptName: "Demo-Regular",
            familyName: "Demo",
            createdAt: Date(timeIntervalSince1970: 10)
        )
        let newer = CustomFontAsset(
            id: "newer",
            filename: "font-newer.ttf",
            displayName: "Demo Regular Updated",
            postScriptName: "Demo-Regular",
            familyName: "Demo",
            createdAt: Date(timeIntervalSince1970: 20)
        )

        let snapshot = CustomFontLibrarySnapshot(importedFonts: [older, newer]).normalized

        #expect(snapshot.importedFonts == [newer])
        #expect(snapshot.containsFontName("Demo-Regular"))
        #expect(snapshot.containsFontName("Demo"))
    }

    @Test func storeRejectsUnsupportedFontExtensionsBeforeReadingData() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomFontLibraryStoreTests.unsupported.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let sourceURL = directoryURL.appendingPathComponent("not-a-font.txt")
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: sourceURL)
        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL.appendingPathComponent("Fonts"))

        #expect(throws: CustomFontLibraryStoreError.unsupportedFileType) {
            _ = try store.importFont(from: sourceURL)
        }
    }

    @Test func storeReportsSourceReadFailureForMissingFontURL() {
        let store = CustomFontLibraryStore(
            baseDirectoryURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("CustomFontLibraryStoreTests.read-failure.\(UUID().uuidString)")
        )
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-font-\(UUID().uuidString).ttf")

        do {
            _ = try store.importFont(from: missingURL)
            Issue.record("Expected sourceReadFailed")
        } catch let error as CustomFontLibraryStoreError {
            guard case .sourceReadFailed(let reason) = error else {
                Issue.record("Expected sourceReadFailed, got \(error)")
                return
            }
            #expect(reason?.isEmpty == false)
        } catch {
            Issue.record("Expected CustomFontLibraryStoreError, got \(error)")
        }
    }

    @Test func storeReportsOwnedCopyFailureForNonDirectoryDestination() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let destinationURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomFontLibraryStoreTests.copy-failure.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: destinationURL) }
        try Data("not-a-directory".utf8).write(to: destinationURL)

        let store = CustomFontLibraryStore(baseDirectoryURL: destinationURL)
        do {
            _ = try store.importFont(from: sourceURL)
            Issue.record("Expected ownedCopyFailed")
        } catch let error as CustomFontLibraryStoreError {
            guard case .ownedCopyFailed(let reason) = error else {
                Issue.record("Expected ownedCopyFailed, got \(error)")
                return
            }
            #expect(reason?.isEmpty == false)
        } catch {
            Issue.record("Expected CustomFontLibraryStoreError, got \(error)")
        }
    }

    @Test func loadSnapshotPrunesMissingFontFiles() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomFontLibraryStoreTests.missing.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let missing = CustomFontAsset(
            id: "missing",
            filename: "font-missing.ttf",
            displayName: "Missing Regular",
            postScriptName: "Missing-Regular",
            familyName: "Missing",
            createdAt: Date(timeIntervalSince1970: 30)
        )
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [missing]))

        let loaded = try store.loadSnapshot()

        #expect(loaded.importedFonts.isEmpty)
    }

    @Test func storeImportsRegistersAndReloadsTTFFace() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomFontLibraryStoreTests.import.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        var registeredURLs: [URL] = []
        defer { unregisterProcessFonts(at: registeredURLs) }

        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let importResult = try store.importAndSaveFont(from: sourceURL)
        let asset = importResult.font
        registeredURLs.append(store.fileURL(for: asset))

        let reloaded = store.registerInstalledFonts()
        let registeredFont = CTFontCreateWithName(asset.postScriptName as CFString, 12, nil)
        let reloadedAsset = try #require(reloaded.importedFonts.first)

        #expect(reloaded.importedFonts.count == 1)
        #expect(reloadedAsset.id == asset.id)
        #expect(reloadedAsset.filename == asset.filename)
        #expect(reloadedAsset.displayName == asset.displayName)
        #expect(reloadedAsset.postScriptName == asset.postScriptName)
        #expect(reloadedAsset.familyName == asset.familyName)
        #expect(abs(reloadedAsset.createdAt.timeIntervalSince(asset.createdAt)) < 1)
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: asset).path))
        #expect(CTFontCopyPostScriptName(registeredFont) as String == asset.postScriptName)
        #expect(CustomFontLibraryStore.isAllowedFontFile(URL(fileURLWithPath: "face.otf")))
        #expect(CustomFontLibraryStore.isAllowedFontFile(URL(fileURLWithPath: "face.ttf")))
    }

    @Test func storeOwnsUppercaseTTFBytesAfterExternalSourceDeletion() throws {
        let fixtureURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let fixtureBytes = try Data(contentsOf: fixtureURL)
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.owned-ttf.\(UUID().uuidString)",
                isDirectory: true
            )
        let externalURL = rootURL
            .appendingPathComponent("External", isDirectory: true)
            .appendingPathComponent("Imported-Face.TTF")
        let ownedDirectoryURL = rootURL.appendingPathComponent("Owned", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        var registeredURLs: [URL] = []
        defer { unregisterProcessFonts(at: registeredURLs) }

        try FileManager.default.createDirectory(
            at: externalURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try fixtureBytes.write(to: externalURL, options: .atomic)
        let store = CustomFontLibraryStore(baseDirectoryURL: ownedDirectoryURL)
        let importResult = try store.importAndSaveFont(from: externalURL)
        let asset = importResult.font
        let ownedURL = store.fileURL(for: asset)
        registeredURLs.append(ownedURL)

        try FileManager.default.removeItem(at: externalURL)
        let registration = store.registerInstalledFontResult()

        #expect(asset.filename.hasSuffix(".ttf"))
        #expect(try Data(contentsOf: ownedURL) == fixtureBytes)
        #expect(!FileManager.default.fileExists(atPath: externalURL.path))
        #expect(registration.failures.isEmpty)
        #expect(registration.libraryError == nil)
        let reloadedAsset = try #require(registration.snapshot.importedFonts.first)
        #expect(registration.snapshot.importedFonts.count == 1)
        expectPersistedFont(reloadedAsset, matches: asset)
    }

    @Test func storeImportsRegistersAndReloadsOTFFace() throws {
        // The fallback must be an OTF the iOS runtime does not ship itself:
        // the simulator registers its own `LastResort.otf` (different bytes
        // from the host file), so importing the host copy is a PostScript-name
        // duplicate that the store correctly refuses (CTFontManager 305).
        // DBG3901212: macOS 27.2 no longer ships the first face, which made
        // this test fail at its precondition; the first host face present wins.
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_OTF",
            fallbackPaths: [
                "/System/Library/Fonts/Supplemental/NotoSansCanadianAboriginal-Regular.otf",
                "/System/Library/Fonts/Supplemental/NotoSansJavanese-Regular.otf",
                "/System/Library/Fonts/Supplemental/NotoSansTifinagh-Regular.otf"
            ]
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.import-otf.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        var registeredURLs: [URL] = []
        defer { unregisterProcessFonts(at: registeredURLs) }

        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let importResult = try store.importAndSaveFont(from: sourceURL)
        let asset = importResult.font
        registeredURLs.append(store.fileURL(for: asset))
        let registration = store.registerInstalledFontResult()
        let registeredFont = CTFontCreateWithName(asset.postScriptName as CFString, 12, nil)

        #expect(asset.filename.hasSuffix(".otf"))
        #expect(registration.failures.isEmpty)
        #expect(registration.libraryError == nil)
        let reloadedAsset = try #require(registration.snapshot.importedFonts.first)
        #expect(registration.snapshot.importedFonts.count == 1)
        expectPersistedFont(reloadedAsset, matches: asset)
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: asset).path))
        #expect(CTFontCopyPostScriptName(registeredFont) as String == asset.postScriptName)
        #expect(CustomFontLibraryStore.isAllowedFontFile(URL(fileURLWithPath: "FACE.OTF")))
    }

    @Test func duplicatePostScriptNameReplacesManifestAndRemovesSupersededOwnedFile() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.duplicate.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        var registeredURLs: [URL] = []
        defer { unregisterProcessFonts(at: registeredURLs) }

        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let first = try store.importAndSaveFont(from: sourceURL).font
        let firstOwnedURL = store.fileURL(for: first)
        registeredURLs.append(firstOwnedURL)

        let replacement = try store.importAndSaveFont(from: sourceURL).font
        registeredURLs.append(store.fileURL(for: replacement))
        let reloadedSnapshot = try store.loadSnapshot()
        let reloaded = try #require(reloadedSnapshot.importedFonts.first)

        #expect(first.postScriptName == replacement.postScriptName)
        #expect(first.filename != replacement.filename)
        #expect(reloadedSnapshot.importedFonts.count == 1)
        expectPersistedFont(reloaded, matches: replacement)
        #expect(!FileManager.default.fileExists(atPath: firstOwnedURL.path))
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: replacement).path))
    }

    @Test func reimportingSamePostScriptWithDifferentBytesUsesReplacementRegistration() throws {
        let fixtureURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let fixtureBytes = try Data(contentsOf: fixtureURL)
        var replacementBytes = fixtureBytes
        replacementBytes.append(0)
        let replacementProvider = try #require(
            CGDataProvider(data: replacementBytes as CFData)
        )
        _ = try #require(CGFont(replacementProvider))

        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.reimport-order.\(UUID().uuidString)",
                isDirectory: true
            )
        let sourceDirectoryURL = rootURL.appendingPathComponent("Sources", isDirectory: true)
        let ownedDirectoryURL = rootURL.appendingPathComponent("Owned", isDirectory: true)
        let firstSourceURL = sourceDirectoryURL.appendingPathComponent("first.ttf")
        let replacementSourceURL = sourceDirectoryURL.appendingPathComponent("replacement.ttf")
        defer { try? FileManager.default.removeItem(at: rootURL) }
        try FileManager.default.createDirectory(
            at: sourceDirectoryURL,
            withIntermediateDirectories: true
        )
        try fixtureBytes.write(to: firstSourceURL, options: .atomic)
        try replacementBytes.write(to: replacementSourceURL, options: .atomic)

        let registration = FontRegistrationRecorder()
        let store = recordingStore(
            baseDirectoryURL: ownedDirectoryURL,
            registration: registration
        )
        let first = try store.importAndSaveFont(from: firstSourceURL).font
        let firstOwnedURL = store.fileURL(for: first)
        let replacement = try store.importAndSaveFont(from: replacementSourceURL).font
        let replacementOwnedURL = store.fileURL(for: replacement)

        #expect(first.postScriptName == replacement.postScriptName)
        #expect(fixtureBytes != replacementBytes)
        #expect(registration.events() == [
            "register:\(first.filename)",
            "unregister:\(first.filename)",
            "register:\(replacement.filename)"
        ])
        #expect(registration.activeFilenames() == [replacement.filename])
        #expect(!FileManager.default.fileExists(atPath: firstOwnedURL.path))
        #expect(try Data(contentsOf: replacementOwnedURL) == replacementBytes)
        let persisted = try #require(store.loadSnapshot().importedFonts.first)
        #expect(try store.loadSnapshot().importedFonts.count == 1)
        expectPersistedFont(persisted, matches: replacement)
    }

    @Test func coreTextReplacementResolvesDifferentBytesFromNewOwnedURL() throws {
        let fixtureURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let fixtureBytes = try Data(contentsOf: fixtureURL)
        var replacementBytes = fixtureBytes
        replacementBytes.append(0)
        let replacementProvider = try #require(
            CGDataProvider(data: replacementBytes as CFData)
        )
        _ = try #require(CGFont(replacementProvider))

        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.core-text-replacement.\(UUID().uuidString)",
                isDirectory: true
            )
        let sourcesURL = rootURL.appendingPathComponent("Sources", isDirectory: true)
        let ownedURL = rootURL.appendingPathComponent("Owned", isDirectory: true)
        let firstSourceURL = sourcesURL.appendingPathComponent("first.ttf")
        let replacementSourceURL = sourcesURL.appendingPathComponent("replacement.ttf")
        defer { try? FileManager.default.removeItem(at: rootURL) }
        var registeredURLs: [URL] = []
        defer { unregisterProcessFonts(at: registeredURLs) }
        try FileManager.default.createDirectory(at: sourcesURL, withIntermediateDirectories: true)
        try fixtureBytes.write(to: firstSourceURL, options: .atomic)
        try replacementBytes.write(to: replacementSourceURL, options: .atomic)

        let store = CustomFontLibraryStore(baseDirectoryURL: ownedURL)
        let first = try store.importAndSaveFont(from: firstSourceURL).font
        registeredURLs.append(store.fileURL(for: first))
        let replacement = try store.importAndSaveFont(from: replacementSourceURL).font
        registeredURLs.append(store.fileURL(for: replacement))
        let registeredFont = CTFontCreateWithName(
            replacement.postScriptName as CFString,
            12,
            nil
        )
        let registeredURL = try #require(
            CTFontCopyAttribute(registeredFont, kCTFontURLAttribute) as? URL
        )

        #expect(first.postScriptName == replacement.postScriptName)
        #expect(try Data(contentsOf: registeredURL) == replacementBytes)
        #expect(registeredURL.standardizedFileURL == store.fileURL(for: replacement).standardizedFileURL)
    }

    @Test func replacementRegistrationFailureRestoresOldState() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.reimport-register-failure.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let registration = FontRegistrationRecorder()
        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: registration
        )
        let original = try store.importAndSaveFont(from: sourceURL).font
        registration.failNextRegistration()

        do {
            _ = try store.importAndSaveFont(from: sourceURL)
            Issue.record("Expected replacement registration failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .registrationFailed = error else {
                Issue.record("Expected registrationFailed, got \(error)")
                return
            }
        }

        let persisted = try #require(store.loadSnapshot().importedFonts.first)
        #expect(try store.loadSnapshot().importedFonts.count == 1)
        expectPersistedFont(persisted, matches: original)
        #expect(registration.activeFilenames() == [original.filename])
        #expect(try ownedFontFilenames(in: directoryURL) == [original.filename])
    }

    @Test func replacementRollbackFailureIsReportedAndPersistedStateCanRetry() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.reimport-rollback-failure.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let registration = FontRegistrationRecorder()
        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: registration
        )
        let original = try store.importAndSaveFont(from: sourceURL).font
        registration.failNextRegistrations(2)

        do {
            _ = try store.importAndSaveFont(from: sourceURL)
            Issue.record("Expected replacement rollback failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .registrationFailed(let reason, _, _) = error else {
                Issue.record("Expected registrationFailed, got \(error)")
                return
            }
            #expect(reason?.contains("rollback failed") == true)
        }

        let persisted = try #require(store.loadSnapshot().importedFonts.first)
        #expect(try store.loadSnapshot().importedFonts.count == 1)
        expectPersistedFont(persisted, matches: original)
        #expect(registration.activeFilenames().isEmpty)
        #expect(try ownedFontFilenames(in: directoryURL) == [original.filename])

        let retry = store.registerInstalledFontResult()
        #expect(retry.failures.isEmpty)
        #expect(retry.snapshot.importedFonts.count == 1)
        #expect(registration.activeFilenames() == [original.filename])
    }

    @Test func replacementManifestWriteFailureRollsBack() throws {
        let sourceURL = try fontFixtureURL(
            environmentKey: "TAPTION_TEST_CUSTOM_FONT_TTF",
            fallbackPath: "/System/Library/Fonts/Geneva.ttf"
        )
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.reimport-manifest-failure.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let registration = FontRegistrationRecorder()
        let metadataWriter = MetadataWriterRecorder()
        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: registration,
            metadataWriter: metadataWriter
        )
        let original = try store.importAndSaveFont(from: sourceURL).font
        metadataWriter.failNextWrite()

        do {
            _ = try store.importAndSaveFont(from: sourceURL)
            Issue.record("Expected replacement manifest failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .librarySaveFailed = error else {
                Issue.record("Expected librarySaveFailed, got \(error)")
                return
            }
        }

        let persisted = try #require(store.loadSnapshot().importedFonts.first)
        #expect(try store.loadSnapshot().importedFonts.count == 1)
        expectPersistedFont(persisted, matches: original)
        #expect(registration.activeFilenames() == [original.filename])
        #expect(try ownedFontFilenames(in: directoryURL) == [original.filename])
    }

    @Test func storeDeletesImportedFontManifestAndOwnedFileTogether() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: FontRegistrationRecorder()
        )
        let asset = CustomFontAsset(
            id: "delete",
            filename: "font-delete.ttf",
            displayName: "Delete Face",
            postScriptName: "Delete-Face",
            familyName: "Delete",
            createdAt: Date(timeIntervalSince1970: 55)
        )
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        try Data("app-owned-font-bytes".utf8).write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))
        let ownedURL = store.fileURL(for: asset)

        let updated = try store.deleteImportedFont(asset)

        #expect(updated.importedFonts.isEmpty)
        #expect(try store.loadSnapshot().importedFonts.isEmpty)
        #expect(store.registerInstalledFonts().importedFonts.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: ownedURL.path))
    }

    @Test func failedFontDeletionLeavesManifestAndOwnedFileIntact() throws {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete-failure.\(UUID().uuidString)",
                isDirectory: true
            )
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer {
            try? fileManager.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: directoryURL.path
            )
            try? fileManager.removeItem(at: directoryURL)
        }

        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: FontRegistrationRecorder()
        )
        let asset = CustomFontAsset(
            id: "rollback",
            filename: "font-rollback.ttf",
            displayName: "Rollback Face",
            postScriptName: "Rollback-Face",
            familyName: "Rollback",
            createdAt: Date(timeIntervalSince1970: 60)
        )
        try Data("font-bytes".utf8).write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))
        try fileManager.setAttributes(
            [.posixPermissions: 0o500],
            ofItemAtPath: directoryURL.path
        )

        do {
            _ = try store.deleteImportedFont(asset)
            Issue.record("Expected deletion failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .deletionFailed = error else {
                Issue.record("Expected deletionFailed, got \(error)")
                return
            }
        }

        try fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directoryURL.path
        )
        #expect(try store.loadSnapshot().importedFonts == [asset])
        #expect(fileManager.fileExists(atPath: store.fileURL(for: asset).path))
    }

    @Test func pendingDeleteRecoveryRestoresStagedFont() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete-recovery-restore.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let asset = CustomFontAsset(
            id: "restore",
            filename: "font-restore.ttf",
            displayName: "Restore Face",
            postScriptName: "Restore-Face",
            familyName: "Restore",
            createdAt: Date(timeIntervalSince1970: 61)
        )
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        let bytes = Data("recover-font-bytes".utf8)
        try bytes.write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))
        let pending = pendingDeletion(for: asset)
        let stagedURL = directoryURL.appendingPathComponent(pending.stagedFilename)
        let journalURL = store.pendingDeletionJournalURL(for: pending.transactionID)
        try writePendingDeletion(pending, to: journalURL)
        try FileManager.default.moveItem(at: store.fileURL(for: asset), to: stagedURL)

        let recovered = try store.loadSnapshot()

        #expect(recovered.importedFonts == [asset])
        #expect(try Data(contentsOf: store.fileURL(for: asset)) == bytes)
        #expect(!FileManager.default.fileExists(atPath: stagedURL.path))
        #expect(!FileManager.default.fileExists(atPath: journalURL.path))
    }

    @Test func pendingDeleteRecoveryCompletesCommittedDelete() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete-recovery-complete.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let asset = CustomFontAsset(
            id: "complete",
            filename: "font-complete.otf",
            displayName: "Complete Face",
            postScriptName: "Complete-Face",
            familyName: "Complete",
            createdAt: Date(timeIntervalSince1970: 62)
        )
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        try store.saveSnapshot(CustomFontLibrarySnapshot())
        let pending = pendingDeletion(for: asset)
        let stagedURL = directoryURL.appendingPathComponent(pending.stagedFilename)
        let journalURL = store.pendingDeletionJournalURL(for: pending.transactionID)
        try Data("staged-font-bytes".utf8).write(to: stagedURL)
        try writePendingDeletion(pending, to: journalURL)

        let recovered = try store.loadSnapshot()

        #expect(recovered.importedFonts.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: stagedURL.path))
        #expect(!FileManager.default.fileExists(atPath: journalURL.path))
    }

    @Test func deleteManifestRollbackFailurePreservesRecoveryJournal() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete-rollback-journal.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let registration = FontRegistrationRecorder()
        let metadataWriter = MetadataWriterRecorder()
        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: registration,
            metadataWriter: metadataWriter
        )
        let asset = CustomFontAsset(
            id: "rollback-journal",
            filename: "font-rollback-journal.ttf",
            displayName: "Rollback Journal",
            postScriptName: "Rollback-Journal",
            familyName: "Rollback",
            createdAt: Date(timeIntervalSince1970: 63)
        )
        let bytes = Data("recoverable-font-bytes".utf8)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try bytes.write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))
        metadataWriter.failNextWrite(afterPerforming: {
            try? Data("conflicting-file".utf8).write(to: store.fileURL(for: asset))
        })

        do {
            _ = try store.deleteImportedFont(asset)
            Issue.record("Expected delete rollback failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .deletionFailed(let reason) = error else {
                Issue.record("Expected deletionFailed, got \(error)")
                return
            }
            #expect(reason?.contains("rollback failed") == true)
        }

        let artifacts = try FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        )
        #expect(artifacts.contains { $0.lastPathComponent.hasPrefix(".deleting-") && $0.pathExtension == "json" })
        #expect(artifacts.contains { $0.lastPathComponent.hasPrefix(".deleting-") && $0.pathExtension == "ttf" })

        try FileManager.default.removeItem(at: store.fileURL(for: asset))
        let recovered = try store.loadSnapshot()
        let recoveredAsset = try #require(recovered.importedFonts.first)
        #expect(recovered.importedFonts.count == 1)
        expectPersistedFont(recoveredAsset, matches: asset)
        #expect(try Data(contentsOf: store.fileURL(for: asset)) == bytes)
    }

    @Test func stagedRemovalRollbackFailureReportsAndRecoveryCompletesCommittedDelete() throws {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.delete-staged-removal.\(UUID().uuidString)",
                isDirectory: true
            )
        defer {
            try? fileManager.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: directoryURL.path
            )
            try? fileManager.removeItem(at: directoryURL)
        }
        let metadataWriter = MetadataWriterRecorder()
        let store = recordingStore(
            baseDirectoryURL: directoryURL,
            registration: FontRegistrationRecorder(),
            metadataWriter: metadataWriter
        )
        let asset = CustomFontAsset(
            id: "staged-removal",
            filename: "font-staged-removal.ttf",
            displayName: "Staged Removal",
            postScriptName: "Staged-Removal",
            familyName: "Staged",
            createdAt: Date(timeIntervalSince1970: 64)
        )
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try Data("staged-removal-font".utf8).write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))
        metadataWriter.performAfterNextSuccessfulWrite {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o500],
                ofItemAtPath: directoryURL.path
            )
        }

        do {
            _ = try store.deleteImportedFont(asset)
            Issue.record("Expected staged removal failure")
        } catch let error as CustomFontLibraryStoreError {
            guard case .deletionFailed(let reason) = error else {
                Issue.record("Expected deletionFailed, got \(error)")
                return
            }
            #expect(reason?.contains("rollback failed") == true)
        }

        try fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directoryURL.path
        )
        let recovered = try store.loadSnapshot()
        #expect(recovered.importedFonts.isEmpty)
        let artifacts = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        )
        #expect(!artifacts.contains { $0.lastPathComponent.hasPrefix(".deleting-") })
    }

    @Test func failedRelaunchRegistrationPreservesManifestAndFontForRetry() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.registration-failure.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let asset = CustomFontAsset(
            id: "invalid",
            filename: "font-invalid.ttf",
            displayName: "Invalid Face",
            postScriptName: "Invalid-Face",
            familyName: "Invalid",
            createdAt: Date(timeIntervalSince1970: 50)
        )
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        try Data("not-a-font".utf8).write(to: store.fileURL(for: asset))
        try store.saveSnapshot(CustomFontLibrarySnapshot(importedFonts: [asset]))

        let result = store.registerInstalledFontResult()

        #expect(result.snapshot.importedFonts.isEmpty)
        let failure = try #require(result.failures.first)
        #expect(failure.font == asset)
        if case .registrationFailed(let reason, let domain, let code) = failure.error {
            #expect(reason?.isEmpty == false)
            #expect(domain?.isEmpty == false)
            #expect(code != nil)
        } else {
            Issue.record("Expected registration failure")
        }
        #expect(result.failure(forFontName: asset.postScriptName) == failure.error)
        #expect(result.failure(forFontName: asset.familyName) == failure.error)
        #expect(result.failure(forFontName: asset.displayName) == failure.error)
        #expect(try store.loadSnapshot().importedFonts == [asset])
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: asset).path))
    }

    @Test func corruptManifestReportsLibraryFailureWithoutDeletingBytes() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "CustomFontLibraryStoreTests.corrupt-manifest.\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        let fontURL = directoryURL.appendingPathComponent("font-preserved.ttf")
        let fontBytes = Data("preserve-me".utf8)
        let manifestBytes = Data("{broken".utf8)
        try fontBytes.write(to: fontURL)
        try manifestBytes.write(to: store.metadataURL)

        let result = store.registerInstalledFontResult()

        #expect(result.snapshot.importedFonts.isEmpty)
        #expect(result.failures.isEmpty)
        if case .libraryLoadFailed(let reason) = result.libraryError {
            #expect(reason?.isEmpty == false)
        } else {
            Issue.record("Expected manifest load failure")
        }
        #expect(try Data(contentsOf: fontURL) == fontBytes)
        #expect(try Data(contentsOf: store.metadataURL) == manifestBytes)
    }

    @Test func styleFontCatalogCombinesBuiltInAndImportedFonts() {
        let imported = CustomFontAsset(
            id: "custom",
            filename: "font-custom.otf",
            displayName: "Creator Display Label",
            postScriptName: "CreatorDisplay-Regular",
            familyName: "Creator Display",
            createdAt: Date(timeIntervalSince1970: 40)
        )
        let snapshot = CustomFontLibrarySnapshot(importedFonts: [imported])

        #expect(SubtitleStyleFontCatalog.families(in: snapshot).contains("Apple SD Gothic Neo"))
        #expect(SubtitleStyleFontCatalog.families(in: snapshot).contains("CreatorDisplay-Regular"))
        #expect(snapshot.importedFont(named: "CreatorDisplay-Regular") == imported)
        #expect(snapshot.importedFont(named: "Creator Display") == imported)
        #expect(snapshot.importedFont(named: "Creator Display Label") == imported)
        #expect(snapshot.importedFont(named: "System") == nil)
        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                " CreatorDisplay-Regular ",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                " Creator Display ",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                " Creator Display Label ",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
        )
    }

    @Test func unavailableFontPolicyUsesPostScriptAliasesAndActivePrefixFonts() {
        let imported = CustomFontAsset(
            id: "custom",
            filename: "font-custom.otf",
            displayName: "Creator Display Label",
            postScriptName: "CreatorDisplay-Regular",
            familyName: "Creator Display",
            createdAt: Date(timeIntervalSince1970: 40)
        )
        let snapshot = CustomFontLibrarySnapshot(importedFonts: [imported])
        var settings = SubtitleStyleSettings(fontFamily: "Creator Display Label")

        #expect(
            SubtitleStyleFontCatalog.firstUnavailableFontName(
                in: settings,
                customSnapshot: snapshot
            ) == nil
        )

        settings.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
        var prefixStyle = settings.speakerPrefixStyle(for: 1)
        prefixStyle.usesCustomFont = true
        prefixStyle.fontFamily = "Missing Prefix Face"
        settings.setSpeakerPrefixStyle(prefixStyle, for: 1)

        #expect(
            SubtitleStyleFontCatalog.firstUnavailableFontName(
                in: settings,
                customSnapshot: snapshot
            ) == "Missing Prefix Face"
        )
    }

    @Test func styleFontCatalogDoesNotNeedCustomSnapshotForBuiltInFamilies() throws {
        #expect(SubtitleStyleFontCatalog.normalizedFamily(" Helvetica Neue ") == "Helvetica Neue")
        #expect(SubtitleStyleFontCatalog.normalizedFamily(" ") == SubtitleStyleFontCatalog.defaultFontFamily)

        let source = try sourceText("Taption/Core/Common/Models/SubtitleStyleSettings.swift")
        let body = try sourceSlice(
            in: source,
            from: "nonisolated static func normalizedFamily(_ value: String) -> String",
            to: "nonisolated static func normalizedFamily(\n        _ value: String,"
        )

        try expect(
            "guard !families.contains(trimmed) else",
            before: "CustomFontLibraryCatalog.registeredSnapshot()",
            in: body
        )
    }

    @Test func contentViewModelInitDoesNotForceCustomFontCatalogReload() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel.swift")
        let initSource = try sourceSlice(
            in: source,
            from: "init(\n        previewMode: Bool = false",
            to: "let initialSubtitleStyleSettings = Self.initialSubtitleStyleSettings("
        )

        #expect(!initSource.contains("CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)"))
    }

    @Test func projectOpenReportsMissingPersistedFontUsingRawProjectName() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift")

        #expect(source.contains("projectUserSettings?.subtitleStyle"))
        #expect(source.contains("?? assetState?.subtitleStyle"))
        #expect(source.contains("firstUnavailableFontName("))
        #expect(source.contains("subtitleStyleFontUnavailableMessage"))
        #expect(source.contains("subtitle_font_fallback"))
        #expect(source.contains("if missingSpeakerAvatarPackCount > 0"))
        #expect(source.contains("assetState == nil && plan.projectAssetStateWasReset"))
    }

    @Test func importUsesTheAtomicPersistedStoreTransaction() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleStylePanelView+Text.swift")
        let importHandler = try sourceSlice(
            in: source,
            from: "func handleCustomFontImportResult(",
            to: "    func reloadCustomFontLibrarySnapshot()"
        )

        #expect(importHandler.contains("sharedStore.importAndSaveFont("))
        #expect(!importHandler.contains("sharedStore.loadSnapshot()"))
        #expect(!importHandler.contains("sharedStore.saveSnapshot("))
        #expect(!importHandler.contains("var snapshot = CustomFontLibraryCatalog.registeredSnapshot()"))
        #expect(importHandler.contains("registeredSnapshot(\n                    forceReload: true"))
    }

    @Test func subtitleStyleUsesPopupOwnedDocumentPickerAndOneRealFontRowPopup() throws {
        let popupSource = try sourceText("Taption/UI/Release/SubtitleStylePanelView.swift")
        let textSource = try sourceText("Taption/UI/Release/SubtitleStylePanelView+Text.swift")
        let prefixSource = try sourceText(
            "Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift"
        )

        #expect(!popupSource.contains(".fileImporter("))
        #expect(popupSource.contains("SubtitleStyleDocumentPicker"))
        #expect(popupSource.contains("UIDocumentPickerViewController"))
        #expect(popupSource.contains(".sheet(item: $activeFileImportRoute)"))
        #expect(popupSource.contains("activeFileImportRoute"))
        #expect(popupSource.contains("handleFileImportResult"))
        #expect(!popupSource.contains("isFileImporterPresented"))
        #expect(!popupSource.contains("isCustomFontImporterPresented"))
        #expect(!popupSource.contains("isAvatarImporterPresented"))
        #expect(textSource.contains("LazyVStack"))
        #expect(textSource.contains("fontNameText("))
        #expect(textSource.contains("SubtitleStyleFontCatalog.presentationFontName("))
        #expect(textSource.contains("family == \"System\""))
        #expect(textSource.contains(".accessibilityValue(fontDisplayTitle(for: selectedFamily))"))
        #expect(prefixSource.contains("target: .speakerPrefix(speakerIndex)"))
        #expect(!textSource.contains("Menu {\n                        ForEach(SubtitleStyleFontCatalog"))
    }

    @Test func importedFontTrashIsSeparateAndActiveDraftReferencesFallBackImmediately() throws {
        let textSource = try sourceText("Taption/UI/Release/SubtitleStylePanelView+Text.swift")
        let row = try sourceSlice(
            in: textSource,
            from: "func fontSelectionRow(",
            to: "    @ViewBuilder\n    func fontNameText("
        )
        let deletion = try sourceSlice(
            in: textSource,
            from: "func deleteImportedFont(",
            to: "    func reloadCustomFontLibrarySnapshot()"
        )

        #expect(row.contains("importedFont: CustomFontAsset?"))
        #expect(row.contains("if let importedFont"))
        #expect(row.contains("Image(systemName: \"trash\")"))
        #expect(row.contains("button.subtitle_style.font.delete."))
        #expect(row.contains("TaptionControlMetrics.minimumTouchTargetHeight"))
        #expect(row.contains("deleteImportedFont(importedFont)"))
        #expect(deletion.contains("sharedStore.deleteImportedFont(font)"))
        #expect(deletion.contains("reloadCustomFontLibrarySnapshot()"))
        #expect(!deletion.contains("updateCachedSnapshot("))
        #expect(deletion.contains("replaceDeletedFontReferences(font)"))
        #expect(deletion.contains("if deletedNames.contains(draft.fontFamily)"))
        #expect(deletion.contains("for index in SpeakerPresentation.slots.indices"))
        #expect(deletion.contains("draft.setSpeakerPrefixStyle(style, for: index)"))
        #expect(deletion.contains("subtitleStyleFontDeleteFailedTemplate"))

        let korean = AppUILocalization(language: .korean)
        #expect(
            korean.text(
                AppUIStrings.subtitleStyleFontDeleteAccessibilityTemplate,
                replacements: ["{font}": "오카리나"]
            ) == "오카리나 삭제"
        )
    }

    @Test func fontImportStagesAndProjectFallbackHaveAuthoredKoreanCopy() {
        let korean = AppUILocalization(language: .korean)

        #expect(
            korean.text(AppUIStrings.subtitleStyleFontPickerFailedMessage)
                == "글꼴 선택기에서 선택을 완료하지 못했습니다."
        )
        #expect(
            korean.text(AppUIStrings.subtitleStyleFontSourceReadFailedMessage)
                == "선택한 글꼴 파일을 읽을 수 없습니다."
        )
        #expect(
            korean.text(AppUIStrings.subtitleStyleFontCopyFailedMessage)
                == "글꼴을 앱에 저장할 수 없습니다."
        )
        #expect(
            korean.text(
                AppUIStrings.subtitleStyleFontRegistrationDiagnosticTemplate,
                replacements: ["{domain}": "CoreText", "{code}": "105"]
            ) == "선택한 글꼴을 등록하지 못했습니다(CoreText, 코드 105)."
        )
        #expect(
            korean.text(AppUIStrings.subtitleStyleFontUnavailableMessage)
                == "저장된 글꼴을 사용할 수 없어 기본 글꼴을 사용합니다."
        )
    }

    private func recordingStore(
        baseDirectoryURL: URL,
        registration: FontRegistrationRecorder,
        metadataWriter: MetadataWriterRecorder = MetadataWriterRecorder()
    ) -> CustomFontLibraryStore {
        CustomFontLibraryStore(
            baseDirectoryURL: baseDirectoryURL,
            registerFont: { try registration.register($0) },
            unregisterFont: { try registration.unregister($0) },
            metadataWriter: { try metadataWriter.write($0, to: $1) }
        )
    }

    private func ownedFontFilenames(in directoryURL: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        )
        .filter { CustomFontLibraryStore.isAllowedFontFile($0) }
        .map(\.lastPathComponent)
        .sorted()
    }

    private func pendingDeletion(for asset: CustomFontAsset) -> CustomFontPendingDeletion {
        let transactionID = UUID().uuidString.lowercased()
        return CustomFontPendingDeletion(
            transactionID: transactionID,
            originalFilename: asset.filename,
            stagedFilename: ".deleting-\(transactionID)-\(asset.filename)"
        )
    }

    private func writePendingDeletion(
        _ pendingDeletion: CustomFontPendingDeletion,
        to url: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(pendingDeletion).write(to: url, options: .atomic)
    }

    private func unregisterProcessFonts(at urls: [URL]) {
        for url in urls.reversed() {
            var error: Unmanaged<CFError>?
            _ = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &error)
            _ = error?.takeRetainedValue()
        }
    }

    private final class FontRegistrationRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var recordedEvents: [String] = []
        private var active: Set<String> = []
        private var registrationFailuresRemaining = 0

        func register(_ url: URL) throws {
            let filename = url.lastPathComponent
            lock.lock()
            if registrationFailuresRemaining > 0 {
                registrationFailuresRemaining -= 1
                recordedEvents.append("register-failed:\(filename)")
                lock.unlock()
                throw CustomFontLibraryStoreError.registrationFailed(
                    reason: "injected",
                    domain: "CustomFontLibraryStoreTests",
                    code: 1
                )
            }
            recordedEvents.append("register:\(filename)")
            active.insert(filename)
            lock.unlock()
        }

        func unregister(_ url: URL) throws {
            let filename = url.lastPathComponent
            lock.lock()
            recordedEvents.append("unregister:\(filename)")
            active.remove(filename)
            lock.unlock()
        }

        func failNextRegistration() {
            failNextRegistrations(1)
        }

        func failNextRegistrations(_ count: Int) {
            lock.lock()
            registrationFailuresRemaining = max(0, count)
            lock.unlock()
        }

        func events() -> [String] {
            lock.lock()
            defer { lock.unlock() }
            return recordedEvents
        }

        func activeFilenames() -> [String] {
            lock.lock()
            defer { lock.unlock() }
            return active.sorted()
        }
    }

    private final class MetadataWriterRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var failsNextWrite = false
        private var actionBeforeFailure: (@Sendable () -> Void)?
        private var actionAfterSuccess: (@Sendable () -> Void)?

        func write(_ data: Data, to url: URL) throws {
            lock.lock()
            let shouldFail = failsNextWrite
            failsNextWrite = false
            let beforeFailure = actionBeforeFailure
            actionBeforeFailure = nil
            let afterSuccess = actionAfterSuccess
            actionAfterSuccess = nil
            lock.unlock()
            if shouldFail {
                beforeFailure?()
                throw CocoaError(.fileWriteUnknown)
            }
            try data.write(to: url, options: .atomic)
            afterSuccess?()
        }

        func failNextWrite() {
            failNextWrite(afterPerforming: {})
        }

        func failNextWrite(afterPerforming action: @escaping @Sendable () -> Void) {
            lock.lock()
            failsNextWrite = true
            actionBeforeFailure = action
            lock.unlock()
        }

        func performAfterNextSuccessfulWrite(_ action: @escaping @Sendable () -> Void) {
            lock.lock()
            actionAfterSuccess = action
            lock.unlock()
        }
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }

    private func expect(_ earlier: String, before later: String, in source: Substring) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }

    private func expectPersistedFont(
        _ persisted: CustomFontAsset,
        matches original: CustomFontAsset
    ) {
        #expect(persisted.id == original.id)
        #expect(persisted.filename == original.filename)
        #expect(persisted.displayName == original.displayName)
        #expect(persisted.postScriptName == original.postScriptName)
        #expect(persisted.familyName == original.familyName)
        #expect(abs(persisted.createdAt.timeIntervalSince(original.createdAt)) < 1)
    }

    private func fontFixtureURL(
        environmentKey: String,
        fallbackPath: String
    ) throws -> URL {
        let path = ProcessInfo.processInfo.environment[environmentKey] ?? fallbackPath
        let url = URL(fileURLWithPath: path)
        try #require(FileManager.default.fileExists(atPath: url.path))
        return url
    }

    private func fontFixtureURL(
        environmentKey: String,
        fallbackPaths: [String]
    ) throws -> URL {
        let path = ProcessInfo.processInfo.environment[environmentKey]
            ?? fallbackPaths.first { FileManager.default.fileExists(atPath: $0) }
            ?? fallbackPaths[0]
        return try fontFixtureURL(environmentKey: environmentKey, fallbackPath: path)
    }
}
