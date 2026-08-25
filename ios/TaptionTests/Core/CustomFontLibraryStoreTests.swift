import CoreText
import Foundation
import Testing
@testable import Taption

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
        let sourceURL = URL(fileURLWithPath: "/System/Library/Fonts/Geneva.ttf")
        try #require(FileManager.default.fileExists(atPath: sourceURL.path))
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomFontLibraryStoreTests.import.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = CustomFontLibraryStore(baseDirectoryURL: directoryURL)
        let asset = try store.importFont(from: sourceURL)
        var snapshot = CustomFontLibrarySnapshot()
        snapshot.upsertImportedFont(asset)
        try store.saveSnapshot(snapshot)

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
        if case .registrationFailed(let reason) = failure.error {
            #expect(reason?.isEmpty == false)
        } else {
            Issue.record("Expected registration failure")
        }
        #expect(result.failure(forFontName: asset.postScriptName) == failure.error)
        #expect(result.failure(forFontName: asset.familyName) == failure.error)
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
            displayName: "Creator Display",
            postScriptName: "CreatorDisplay-Regular",
            familyName: "Creator Display",
            createdAt: Date(timeIntervalSince1970: 40)
        )
        let snapshot = CustomFontLibrarySnapshot(importedFonts: [imported])

        #expect(SubtitleStyleFontCatalog.families(in: snapshot).contains("Apple SD Gothic Neo"))
        #expect(SubtitleStyleFontCatalog.families(in: snapshot).contains("CreatorDisplay-Regular"))
        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                " CreatorDisplay-Regular ",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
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

    @Test func importStartsFromThePersistedManifestSoTransientFailuresSurvive() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleStylePanelView+Text.swift")
        let importHandler = try sourceSlice(
            in: source,
            from: "func handleCustomFontImportResult(",
            to: "    func reloadCustomFontLibrarySnapshot()"
        )

        try expect(
            "sharedStore.loadSnapshot()",
            before: "sharedStore.importFont(from: url)",
            in: importHandler
        )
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
}
