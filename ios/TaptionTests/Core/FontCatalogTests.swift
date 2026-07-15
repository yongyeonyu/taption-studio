import CryptoKit
import Foundation
import Testing
@testable import Taption

struct FontCatalogTests {
    // MARK: - Catalog

    @Test func catalogListsOnlyOpenFontLicenseNotoPacks() {
        let descriptors = FontCatalog.descriptors

        #expect(!descriptors.isEmpty)
        #expect(descriptors.allSatisfy { $0.licenseName == "OFL-1.1" })
        #expect(descriptors.allSatisfy { $0.displayName.hasPrefix("Noto") })
        #expect(descriptors.allSatisfy { $0.isDownloadSupported })
        // Every enum case is represented exactly once.
        #expect(Set(descriptors.map(\.id)) == Set(DownloadableFontID.allCases))
        #expect(descriptors.count == DownloadableFontID.allCases.count)
    }

    @Test func catalogSplitsSansAndSerifFamilies() {
        #expect(FontCatalog.sansDescriptors.allSatisfy { $0.familyKind == .sans })
        #expect(FontCatalog.serifDescriptors.allSatisfy { $0.familyKind == .serif })
        #expect(FontCatalog.serifDescriptors.map(\.id).contains(.notoSerif))
        #expect(FontCatalog.serifDescriptors.map(\.id).contains(.notoSerifKR))
        #expect(FontCatalog.sansDescriptors.map(\.id).contains(.notoSansKR))
        #expect(
            FontCatalog.sansDescriptors.count + FontCatalog.serifDescriptors.count
                == FontCatalog.descriptors.count
        )
    }

    @Test func catalogLookupsResolveByID() {
        let korean = FontCatalog.descriptor(for: .notoSansKR)
        #expect(korean?.fontFamily == "Noto Sans KR")
        #expect(korean?.script == "Korean")
        #expect(FontCatalog.downloadIsSupported(for: .notoSansKR))
        #expect(FontCatalog.descriptor(for: .notoSerif)?.familyKind == .serif)
    }

    // MARK: - Pinned artifact manifest

    @Test func realCatalogDescriptorsAreNotYetPinned() {
        // Real Noto artifacts ship unpinned until Dex verifies the on-device download
        // and fills the checksum, exactly like the unpinned Whisper descriptors.
        for descriptor in FontCatalog.descriptors {
            #expect(!descriptor.hasPinnedArtifactManifest)
        }
    }

    @Test func pinnedDescriptorMatchesOnlyExactArtifact() {
        let checksum = String(repeating: "a", count: 64)
        let descriptor = Self.pinnedDescriptor(checksum: checksum, byteCount: 4096)

        #expect(descriptor.hasPinnedArtifactManifest)
        #expect(descriptor.pinnedArtifactMatches(checksum: checksum, byteCount: 4096))
        #expect(!descriptor.pinnedArtifactMatches(checksum: checksum, byteCount: 4097))
        #expect(!descriptor.pinnedArtifactMatches(checksum: String(repeating: "b", count: 64), byteCount: 4096))
    }

    @Test func descriptorWithNonSHA256ChecksumIsNotPinned() {
        let descriptor = Self.pinnedDescriptor(checksum: "not-a-sha", byteCount: 4096)
        #expect(!descriptor.hasPinnedArtifactManifest)
    }

    @Test func descriptorResolvesDownloadURLFromResourcePath() {
        let descriptor = FontCatalog.descriptor(for: .notoSans)
        let url = descriptor?.resolvedDownloadURL(base: URL(string: "https://raw.githubusercontent.com")!)
        #expect(url?.absoluteString
            == "https://raw.githubusercontent.com/notofonts/notofonts.github.io/main/fonts/NotoSans/unhinted/ttf/NotoSans-Regular.ttf")
    }

    // MARK: - Checksum

    @Test func checksumDigestMatchesIndependentSHA256() throws {
        let fileURL = try Self.writeFixture(Data("Taption Noto pack fixture".utf8))
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let expected = SHA256.hash(data: try Data(contentsOf: fileURL))
            .map { String(format: "%02x", $0) }.joined()

        #expect(try FontDownloadChecksum.digest(for: fileURL) == expected)
        #expect(FontDownloadChecksum.isSHA256(expected))
        #expect(FontDownloadChecksum.algorithm == "sha256-file-v1")
    }

    @Test func checksumByteCountReportsFileSize() throws {
        let payload = Data(repeating: 0x7A, count: 2048)
        let fileURL = try Self.writeFixture(payload)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        #expect(try FontDownloadChecksum.byteCount(for: fileURL) == 2048)
    }

    @Test func checksumRejectsNonHexAndWrongLengthStrings() {
        #expect(!FontDownloadChecksum.isSHA256(String(repeating: "a", count: 63)))
        #expect(!FontDownloadChecksum.isSHA256(String(repeating: "g", count: 64)))
        #expect(FontDownloadChecksum.isSHA256(String(repeating: "F", count: 64)))
    }

    // MARK: - Install-state store

    @Test func storeTransitionsThroughInstallLifecycle() async {
        let store = FontDownloadStore(clock: { Date(timeIntervalSince1970: 100) })
        let id = DownloadableFontID.notoSansKR

        #expect(await store.record(for: id).state == .missing)

        await store.markDownloading(id)
        #expect(await store.record(for: id).state == .downloading)

        let localURL = URL(fileURLWithPath: "/tmp/NotoSansKR-Regular.otf")
        await store.markInstalled(id, localURL: localURL, checksum: String(repeating: "c", count: 64), installedFontName: "NotoSansKR-Regular")
        let installed = await store.record(for: id)
        #expect(installed.state == .installed)
        #expect(installed.localURL == localURL)
        #expect(installed.installedFontName == "NotoSansKR-Regular")

        await store.delete(id)
        #expect(await store.record(for: id).state == .missing)
        #expect(await store.record(for: id).localURL == nil)
    }

    @Test func storeMarksFailureWithoutLocalArtifact() async {
        let store = FontDownloadStore()
        await store.markFailed(.notoSans)
        let record = await store.record(for: .notoSans)
        #expect(record.state == .failed)
        #expect(record.localURL == nil)
    }

    @Test func downloadPlanNeverDeclaresExecutableCode() async {
        let store = FontDownloadStore()
        let plan = await store.downloadPlan(for: .notoSansJP)
        #expect(!plan.downloadsExecutableCode)
        #expect(plan.requiresChecksumVerification)
        #expect(plan.storesInAppContainer)
        #expect(plan.fontFamily == "Noto Sans JP")
        #expect(plan.licenseName == "OFL-1.1")
    }

    // MARK: - Download gate

    @Test func gateBlocksUnpinnedCatalogFonts() {
        for id in DownloadableFontID.allCases {
            let decision = FontDownloadGate.decision(for: id)
            #expect(decision.isCatalogued)
            #expect(!decision.isDownloadEnabled)
            #expect(decision.reason == "font_artifact_manifest_unpinned")
        }
    }

    // MARK: - Storage directory

    @Test func stagingDirectoryIsANonFontSubdirectoryOfTheInstallDirectory() throws {
        let installDir = FontDownloadStorage.installDirectoryURL()
        let stagingDir = FontDownloadStorage.stagingDirectoryURL()

        #expect(installDir == CustomFontLibraryStore.defaultBaseDirectoryURL())
        #expect(stagingDir.deletingLastPathComponent() == installDir)
        #expect(stagingDir.lastPathComponent == "Downloads")
        // "Downloads" carries no font extension, so library orphan cleanup skips it.
        #expect(!CustomFontLibraryStore.isAllowedFontFile(stagingDir))

        let descriptor = try #require(FontCatalog.descriptor(for: .notoSansKR))
        let staged = FontDownloadStorage.stagingFileURL(for: descriptor)
        #expect(staged.lastPathComponent == "NotoSansKR-Regular.otf")
        #expect(staged.deletingLastPathComponent() == stagingDir)
    }

    // MARK: - Verification

    @Test func verifyAcceptsMatchingPinnedArtifact() throws {
        let payload = Data("noto-sans-artifact".utf8)
        let fileURL = try Self.writeFixture(payload)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let checksum = try FontDownloadChecksum.digest(for: fileURL)
        let descriptor = Self.pinnedDescriptor(checksum: checksum, byteCount: payload.count)

        // Does not throw.
        try FontDownloadInstaller.verify(descriptor: descriptor, downloadedFileURL: fileURL)
    }

    @Test func verifyRejectsByteCountMismatch() throws {
        let payload = Data("noto-sans-artifact".utf8)
        let fileURL = try Self.writeFixture(payload)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let checksum = try FontDownloadChecksum.digest(for: fileURL)
        let descriptor = Self.pinnedDescriptor(checksum: checksum, byteCount: payload.count + 1)

        #expect(throws: FontDownloadError.byteCountMismatch(expected: payload.count + 1, actual: payload.count)) {
            try FontDownloadInstaller.verify(descriptor: descriptor, downloadedFileURL: fileURL)
        }
    }

    @Test func verifyRejectsChecksumMismatch() throws {
        let payload = Data("noto-sans-artifact".utf8)
        let fileURL = try Self.writeFixture(payload)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let wrongChecksum = String(repeating: "d", count: 64)
        let descriptor = Self.pinnedDescriptor(checksum: wrongChecksum, byteCount: payload.count)

        #expect {
            try FontDownloadInstaller.verify(descriptor: descriptor, downloadedFileURL: fileURL)
        } throws: { error in
            guard case .checksumMismatch(let expected, _) = error as? FontDownloadError else { return false }
            return expected == wrongChecksum
        }
    }

    @Test func verifyRejectsUnpinnedDescriptor() throws {
        let fileURL = try Self.writeFixture(Data("x".utf8))
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let unpinned = try #require(FontCatalog.descriptor(for: .notoSans))
        #expect(throws: FontDownloadError.artifactManifestUnpinned) {
            try FontDownloadInstaller.verify(descriptor: unpinned, downloadedFileURL: fileURL)
        }
    }

    // MARK: - Fixtures

    private static func pinnedDescriptor(checksum: String, byteCount: Int) -> DownloadableFontDescriptor {
        DownloadableFontDescriptor(
            id: .notoSans,
            displayName: "Noto Sans",
            fontFamily: "Noto Sans",
            familyKind: .sans,
            script: "Latin",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSans/unhinted/ttf/NotoSans-Regular.ttf",
            archiveFilename: "NotoSans-Regular.ttf",
            checksum: checksum,
            checksumAlgorithm: FontDownloadChecksum.algorithm,
            expectedByteCount: byteCount,
            isDownloadSupported: true
        )
    }

    private static func writeFixture(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("FontCatalogTests.\(UUID().uuidString).bin")
        try data.write(to: url, options: .atomic)
        return url
    }
}
