import CryptoKit
import Foundation

// MARK: - Downloadable font catalog (Phase 9 · E1)
//
// Replicates the Whisper recognition model download infrastructure
// (`WhisperRecognitionModelCatalogStore`) for open-license subtitle fonts:
// a pinned catalog, an artifact checksum module, an install-state store, and a
// download gate. Only Noto Sans / Noto Serif language packs shipped under the
// SIL Open Font License (OFL-1.1) are listed here.
//
// Like the Whisper catalog, download of a pack is gated on a *pinned artifact
// manifest* — a descriptor whose `checksum`/`checksumAlgorithm`/`expectedByteCount`
// have all been verified against the actual OFL artifact. Descriptors that are not
// yet pinned are surfaced in the catalog but their download stays blocked until the
// artifact is pinned (Dex verifies the artifact on-device, then fills the checksum),
// mirroring `WhisperRecognitionModelExpansionGate`.
//
// A verified download is registered and merged into the subtitle style font menu by
// reusing the existing `CustomFontLibraryStore` pipeline (CTFontManager registration
// + `CustomFontLibrarySnapshot`), so downloaded and file-imported fonts coexist.

nonisolated enum DownloadableFontFamilyKind: String, Codable, CaseIterable, Sendable {
    case sans
    case serif
}

nonisolated enum DownloadableFontID: String, CaseIterable, Codable, Hashable, Sendable {
    case notoSans = "noto_sans"
    case notoSerif = "noto_serif"
    case notoSansKR = "noto_sans_kr"
    case notoSerifKR = "noto_serif_kr"
    case notoSansJP = "noto_sans_jp"
    case notoSansSC = "noto_sans_sc"
    case notoSansTC = "noto_sans_tc"
    case notoSansThai = "noto_sans_thai"
    case notoSansArabic = "noto_sans_arabic"
    case notoSansDevanagari = "noto_sans_devanagari"
}

/// A single downloadable OFL font artifact. Mirrors
/// `WhisperRecognitionModelDescriptor`: catalog metadata plus an optional pinned
/// artifact manifest (`checksum` / `checksumAlgorithm` / `expectedByteCount`).
nonisolated struct DownloadableFontDescriptor: Equatable, Codable, Sendable {
    let id: DownloadableFontID
    /// Display name shown in the download list.
    let displayName: String
    /// CoreText family name the artifact registers under — this is what appears
    /// in the subtitle style font menu once installed.
    let fontFamily: String
    let familyKind: DownloadableFontFamilyKind
    /// Human-readable script / language coverage (e.g. "Korean").
    let script: String
    let licenseName: String
    let licenseURL: String
    /// Upstream repository the artifact is served from (e.g. "notofonts/notofonts.github.io").
    let sourceRepository: String
    /// Stable artifact path within the repository, resolved against
    /// `FontCatalog.downloadBaseURL`. Mirrors the Whisper `runtimeVariant`.
    let resourcePath: String
    /// On-disk filename once downloaded (.ttf / .otf).
    let archiveFilename: String
    let checksum: String?
    let checksumAlgorithm: String?
    let expectedByteCount: Int?
    let isDownloadSupported: Bool

    /// The version identifier callers compare against an installed record. There is
    /// no upstream version stream, so the pinned checksum doubles as the version.
    var availableVersion: String {
        checksum ?? resourcePath
    }

    /// A descriptor is pinned only when its checksum is a valid SHA-256 produced by
    /// this module's algorithm and its expected byte count is positive.
    var hasPinnedArtifactManifest: Bool {
        guard checksumAlgorithm == FontDownloadChecksum.algorithm,
              let checksum,
              FontDownloadChecksum.isSHA256(checksum),
              let expectedByteCount,
              expectedByteCount > 0 else {
            return false
        }
        return true
    }

    func pinnedArtifactMatches(checksum actualChecksum: String, byteCount actualByteCount: Int) -> Bool {
        hasPinnedArtifactManifest
            && checksum == actualChecksum
            && expectedByteCount == actualByteCount
    }

    /// Resolves the artifact URL from the shared download base and the descriptor's
    /// `resourcePath`. Returns nil if the composition is not a valid URL.
    func resolvedDownloadURL(base: URL = FontCatalog.downloadBaseURL) -> URL? {
        let trimmedPath = resourcePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmedPath.isEmpty else { return nil }
        return trimmedPath
            .split(separator: "/", omittingEmptySubsequences: true)
            .reduce(base) { partial, component in
                partial.appendingPathComponent(String(component))
            }
    }
}

nonisolated enum FontCatalog {
    static let downloadBaseURL = URL(string: "https://raw.githubusercontent.com")!

    static let descriptors: [DownloadableFontDescriptor] = [
        DownloadableFontDescriptor(
            id: .notoSans,
            displayName: "Noto Sans",
            fontFamily: "Noto Sans",
            familyKind: .sans,
            script: "Latin, Greek, Cyrillic",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSans/unhinted/ttf/NotoSans-Regular.ttf",
            archiveFilename: "NotoSans-Regular.ttf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSerif,
            displayName: "Noto Serif",
            fontFamily: "Noto Serif",
            familyKind: .serif,
            script: "Latin, Greek, Cyrillic",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSerif/unhinted/ttf/NotoSerif-Regular.ttf",
            archiveFilename: "NotoSerif-Regular.ttf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansKR,
            displayName: "Noto Sans Korean",
            fontFamily: "Noto Sans KR",
            familyKind: .sans,
            script: "Korean",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/noto-cjk",
            resourcePath: "notofonts/noto-cjk/main/Sans/OTF/Korean/NotoSansCJKkr-Regular.otf",
            archiveFilename: "NotoSansKR-Regular.otf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSerifKR,
            displayName: "Noto Serif Korean",
            fontFamily: "Noto Serif KR",
            familyKind: .serif,
            script: "Korean",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/noto-cjk",
            resourcePath: "notofonts/noto-cjk/main/Serif/OTF/Korean/NotoSerifCJKkr-Regular.otf",
            archiveFilename: "NotoSerifKR-Regular.otf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansJP,
            displayName: "Noto Sans Japanese",
            fontFamily: "Noto Sans JP",
            familyKind: .sans,
            script: "Japanese",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/noto-cjk",
            resourcePath: "notofonts/noto-cjk/main/Sans/OTF/Japanese/NotoSansCJKjp-Regular.otf",
            archiveFilename: "NotoSansJP-Regular.otf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansSC,
            displayName: "Noto Sans Simplified Chinese",
            fontFamily: "Noto Sans SC",
            familyKind: .sans,
            script: "Simplified Chinese",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/noto-cjk",
            resourcePath: "notofonts/noto-cjk/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf",
            archiveFilename: "NotoSansSC-Regular.otf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansTC,
            displayName: "Noto Sans Traditional Chinese",
            fontFamily: "Noto Sans TC",
            familyKind: .sans,
            script: "Traditional Chinese",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/noto-cjk",
            resourcePath: "notofonts/noto-cjk/main/Sans/OTF/TraditionalChinese/NotoSansCJKtc-Regular.otf",
            archiveFilename: "NotoSansTC-Regular.otf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansThai,
            displayName: "Noto Sans Thai",
            fontFamily: "Noto Sans Thai",
            familyKind: .sans,
            script: "Thai",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSansThai/unhinted/ttf/NotoSansThai-Regular.ttf",
            archiveFilename: "NotoSansThai-Regular.ttf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansArabic,
            displayName: "Noto Sans Arabic",
            fontFamily: "Noto Sans Arabic",
            familyKind: .sans,
            script: "Arabic",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSansArabic/unhinted/ttf/NotoSansArabic-Regular.ttf",
            archiveFilename: "NotoSansArabic-Regular.ttf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        ),
        DownloadableFontDescriptor(
            id: .notoSansDevanagari,
            displayName: "Noto Sans Devanagari",
            fontFamily: "Noto Sans Devanagari",
            familyKind: .sans,
            script: "Devanagari",
            licenseName: "OFL-1.1",
            licenseURL: "https://openfontlicense.org",
            sourceRepository: "notofonts/notofonts.github.io",
            resourcePath: "notofonts/notofonts.github.io/main/fonts/NotoSansDevanagari/unhinted/ttf/NotoSansDevanagari-Regular.ttf",
            archiveFilename: "NotoSansDevanagari-Regular.ttf",
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isDownloadSupported: true
        )
    ]

    static var sansDescriptors: [DownloadableFontDescriptor] {
        descriptors.filter { $0.familyKind == .sans }
    }

    static var serifDescriptors: [DownloadableFontDescriptor] {
        descriptors.filter { $0.familyKind == .serif }
    }

    static func descriptor(for id: DownloadableFontID) -> DownloadableFontDescriptor? {
        descriptors.first { $0.id == id }
    }

    static func downloadIsSupported(for id: DownloadableFontID) -> Bool {
        descriptor(for: id)?.isDownloadSupported == true
    }
}

// MARK: - Artifact checksum

/// Single-file SHA-256 digest for downloaded font artifacts. Mirrors
/// `WhisperRecognitionModelChecksum`, but font packs are single files rather than
/// model directories, so the algorithm hashes one file's bytes.
nonisolated enum FontDownloadChecksum {
    static let algorithm = "sha256-file-v1"

    static func digest(for fileURL: URL) throws -> String {
        var hasher = SHA256()
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func byteCount(for fileURL: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        return (attributes[.size] as? NSNumber)?.intValue ?? 0
    }

    static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { character in
            character.isNumber || ("a"..."f").contains(character.lowercased())
        }
    }
}

// MARK: - Download storage

/// On-disk locations for downloaded font artifacts. Mirrors the Whisper model
/// storage-directory concept, but the *install* directory reuses the same
/// Application Support tree as file-imported fonts (`CustomFontLibraryStore`), so
/// downloaded and imported fonts share one CTFontManager registration + style-menu
/// pipeline. The *staging* directory is where an in-flight download lands before
/// checksum verification, and is a non-font subdirectory so the library's orphan
/// cleanup leaves it untouched.
nonisolated enum FontDownloadStorage {
    static func installDirectoryURL() -> URL {
        CustomFontLibraryStore.defaultBaseDirectoryURL()
    }

    static func stagingDirectoryURL() -> URL {
        installDirectoryURL().appendingPathComponent("Downloads", isDirectory: true)
    }

    static func stagingFileURL(for descriptor: DownloadableFontDescriptor) -> URL {
        stagingDirectoryURL().appendingPathComponent(descriptor.archiveFilename)
    }

    @discardableResult
    static func ensureStagingDirectory() throws -> URL {
        let url = stagingDirectoryURL()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

// MARK: - Install-state store

nonisolated enum DownloadableFontInstallState: String, Codable, Equatable, Sendable {
    case missing
    case downloading
    case installed
    case deleting
    case failed
}

nonisolated struct DownloadableFontRecord: Equatable, Sendable {
    let id: DownloadableFontID
    let state: DownloadableFontInstallState
    let localURL: URL?
    let checksum: String?
    let installedFontName: String?
    let updatedAt: Date
}

nonisolated struct FontDownloadPlan: Equatable, Sendable {
    let id: DownloadableFontID
    let fontFamily: String
    let sourceRepository: String
    let downloadURL: URL?
    let licenseName: String
    let requiresChecksumVerification: Bool
    let storesInAppContainer: Bool
    let downloadsExecutableCode: Bool
}

/// Tracks per-font install state. Mirrors `WhisperRecognitionModelStore`: a pure,
/// clock-injectable actor with no side effects, so the state machine is unit-testable.
actor FontDownloadStore {
    private var records: [DownloadableFontID: DownloadableFontRecord] = [:]
    private let clock: @Sendable () -> Date

    init(clock: @escaping @Sendable () -> Date = Date.init) {
        self.clock = clock
    }

    func record(for id: DownloadableFontID) -> DownloadableFontRecord {
        records[id] ?? DownloadableFontRecord(
            id: id,
            state: .missing,
            localURL: nil,
            checksum: nil,
            installedFontName: nil,
            updatedAt: clock()
        )
    }

    func downloadPlan(for id: DownloadableFontID) -> FontDownloadPlan {
        let descriptor = FontCatalog.descriptor(for: id)
        return FontDownloadPlan(
            id: id,
            fontFamily: descriptor?.fontFamily ?? "",
            sourceRepository: descriptor?.sourceRepository ?? "",
            downloadURL: descriptor?.resolvedDownloadURL(),
            licenseName: descriptor?.licenseName ?? "",
            requiresChecksumVerification: true,
            storesInAppContainer: true,
            downloadsExecutableCode: false
        )
    }

    func markDownloading(_ id: DownloadableFontID) {
        records[id] = DownloadableFontRecord(
            id: id,
            state: .downloading,
            localURL: nil,
            checksum: nil,
            installedFontName: nil,
            updatedAt: clock()
        )
    }

    func markInstalled(
        _ id: DownloadableFontID,
        localURL: URL,
        checksum: String,
        installedFontName: String
    ) {
        records[id] = DownloadableFontRecord(
            id: id,
            state: .installed,
            localURL: localURL,
            checksum: checksum,
            installedFontName: installedFontName,
            updatedAt: clock()
        )
    }

    func markFailed(_ id: DownloadableFontID) {
        records[id] = DownloadableFontRecord(
            id: id,
            state: .failed,
            localURL: nil,
            checksum: nil,
            installedFontName: nil,
            updatedAt: clock()
        )
    }

    func delete(_ id: DownloadableFontID) {
        records[id] = DownloadableFontRecord(
            id: id,
            state: .missing,
            localURL: nil,
            checksum: nil,
            installedFontName: nil,
            updatedAt: clock()
        )
    }
}

// MARK: - Download gate

nonisolated struct FontDownloadDecision: Equatable, Sendable {
    let id: DownloadableFontID
    let isCatalogued: Bool
    let isDownloadEnabled: Bool
    let reason: String
}

/// Decides whether a catalog font may actually be downloaded. A font is only
/// download-enabled once its artifact manifest is pinned (checksum + byte count),
/// mirroring `WhisperRecognitionModelExpansionGate`: the catalog advertises the pack,
/// but downloads stay blocked until the artifact is verified and pinned.
nonisolated enum FontDownloadGate {
    static func decision(for id: DownloadableFontID) -> FontDownloadDecision {
        guard let descriptor = FontCatalog.descriptor(for: id) else {
            return FontDownloadDecision(
                id: id,
                isCatalogued: false,
                isDownloadEnabled: false,
                reason: "font_not_in_catalog"
            )
        }
        guard descriptor.isDownloadSupported else {
            return FontDownloadDecision(
                id: id,
                isCatalogued: true,
                isDownloadEnabled: false,
                reason: "font_download_unsupported"
            )
        }
        guard descriptor.hasPinnedArtifactManifest else {
            return FontDownloadDecision(
                id: id,
                isCatalogued: true,
                isDownloadEnabled: false,
                reason: "font_artifact_manifest_unpinned"
            )
        }
        guard descriptor.resolvedDownloadURL() != nil else {
            return FontDownloadDecision(
                id: id,
                isCatalogued: true,
                isDownloadEnabled: false,
                reason: "font_download_url_unresolved"
            )
        }
        return FontDownloadDecision(
            id: id,
            isCatalogued: true,
            isDownloadEnabled: true,
            reason: "font_artifact_pinned"
        )
    }
}

// MARK: - Artifact verification + install

nonisolated enum FontDownloadError: LocalizedError, Equatable {
    case downloadUnsupported
    case artifactManifestUnpinned
    case byteCountMismatch(expected: Int, actual: Int)
    case checksumMismatch(expected: String, actual: String)

    var errorDescription: String? {
        switch self {
        case .downloadUnsupported:
            return "This font is not available for download."
        case .artifactManifestUnpinned:
            return "This font's download has not been verified yet."
        case .byteCountMismatch:
            return "The downloaded font did not match its expected size."
        case .checksumMismatch:
            return "The downloaded font failed its integrity check."
        }
    }
}

/// Verifies a downloaded artifact against the catalog's pinned manifest and installs
/// it. Verification is a pure function (`verify`) so it is unit-testable without
/// network or CoreText; installation delegates to the existing
/// `CustomFontLibraryStore` so a downloaded font is registered with CTFontManager and
/// merged into the subtitle style font menu exactly like a file-imported font.
nonisolated struct FontDownloadInstaller {
    let store: CustomFontLibraryStore

    init(store: CustomFontLibraryStore = CustomFontLibraryCatalog.sharedStore) {
        self.store = store
    }

    /// Confirms the artifact's byte count and SHA-256 match the descriptor's pinned
    /// manifest. Throws `FontDownloadError` on any mismatch.
    static func verify(descriptor: DownloadableFontDescriptor, downloadedFileURL: URL) throws {
        guard descriptor.isDownloadSupported else {
            throw FontDownloadError.downloadUnsupported
        }
        guard descriptor.hasPinnedArtifactManifest,
              let expectedChecksum = descriptor.checksum,
              let expectedByteCount = descriptor.expectedByteCount else {
            throw FontDownloadError.artifactManifestUnpinned
        }
        let actualByteCount = try FontDownloadChecksum.byteCount(for: downloadedFileURL)
        guard actualByteCount == expectedByteCount else {
            throw FontDownloadError.byteCountMismatch(expected: expectedByteCount, actual: actualByteCount)
        }
        let actualChecksum = try FontDownloadChecksum.digest(for: downloadedFileURL)
        guard actualChecksum == expectedChecksum else {
            throw FontDownloadError.checksumMismatch(expected: expectedChecksum, actual: actualChecksum)
        }
    }

    /// Verifies then registers the artifact through `CustomFontLibraryStore`, returning
    /// the merged snapshot so the caller can refresh the style menu. The imported asset
    /// is recorded in the shared library snapshot, so it survives orphan cleanup and
    /// appears in `SubtitleStyleFontCatalog.families(in:)`.
    func install(
        descriptor: DownloadableFontDescriptor,
        downloadedFileURL: URL
    ) throws -> (asset: CustomFontAsset, snapshot: CustomFontLibrarySnapshot) {
        try Self.verify(descriptor: descriptor, downloadedFileURL: downloadedFileURL)

        var snapshot = try store.loadSnapshot()
        let asset = try store.importFont(from: downloadedFileURL)
        snapshot.upsertImportedFont(asset)
        try store.saveSnapshot(snapshot)
        return (asset, snapshot.normalized)
    }
}
