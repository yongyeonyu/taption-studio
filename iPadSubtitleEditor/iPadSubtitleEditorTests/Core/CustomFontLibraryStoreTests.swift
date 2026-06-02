import Foundation
import Testing
@testable import iPadSubtitleEditor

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
}
