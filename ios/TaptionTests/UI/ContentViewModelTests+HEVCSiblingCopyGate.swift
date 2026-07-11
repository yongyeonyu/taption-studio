import Foundation
import Testing
@testable import Taption

extension ContentViewModelTests {
    // KPD-220: the permanent `<name>_HEVC.mp4` sibling copy is OFF by default
    // (owner: it silently accumulated a full-size video per AV1 transcode). It
    // must only be created when explicitly opted in.
    @Test func hevcSiblingCopyIsOffByDefault() {
        let defaults = UserDefaults(suiteName: "kpd220.default")!
        defaults.removePersistentDomain(forName: "kpd220.default")
        #expect(
            ContentViewModel.shouldKeepConvertedHEVCSiblingCopy(
                userDefaults: defaults,
                environment: [:]
            ) == false
        )
    }

    @Test func hevcSiblingCopyOptInViaEnvironment() {
        let defaults = UserDefaults(suiteName: "kpd220.env")!
        defaults.removePersistentDomain(forName: "kpd220.env")
        #expect(
            ContentViewModel.shouldKeepConvertedHEVCSiblingCopy(
                userDefaults: defaults,
                environment: ["AISS_KEEP_AV1_HEVC_SIBLING_COPY": "1"]
            ) == true
        )
    }

    @Test func hevcSiblingCopyOptInViaUserDefaults() {
        let defaults = UserDefaults(suiteName: "kpd220.ud")!
        defaults.removePersistentDomain(forName: "kpd220.ud")
        defaults.set(true, forKey: "AISSKeepConvertedHEVCCopy")
        #expect(
            ContentViewModel.shouldKeepConvertedHEVCSiblingCopy(
                userDefaults: defaults,
                environment: [:]
            ) == true
        )
        defaults.removePersistentDomain(forName: "kpd220.ud")
    }

    // DEX-204: the model download-cache reclaim must be blocked while a model
    // download is in flight so it cannot delete the active .cache staging tree.
    @Test func modelDownloadCacheReclaimBlockedDuringActiveDownload() {
        #expect(ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: false, phaseDownloading: false) == true)
        #expect(ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: true, phaseDownloading: false) == false)
        #expect(ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: false, phaseDownloading: true) == false)
        #expect(ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: true, phaseDownloading: true) == false)
    }

    // The storage-reclaim size helper must sum regular-file bytes under a tree.
    @Test func directoryAllocatedSizeSumsFiles() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("kpd220-size-\(UUID().uuidString)", isDirectory: true)
        let nested = root.appendingPathComponent("a/b", isDirectory: true)
        try fileManager.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 2048).write(to: root.appendingPathComponent("x.bin"))
        try Data(repeating: 0, count: 1024).write(to: nested.appendingPathComponent("y.bin"))
        defer { try? fileManager.removeItem(at: root) }

        let size = ContentViewModel.directoryAllocatedSize(at: root, fileManager: fileManager)
        // Allocated size rounds up to block boundaries, so assert a sane lower bound.
        #expect(size >= 3072)
    }
}
