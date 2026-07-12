import AVFoundation
import Foundation
import Testing
@testable import Taption

struct VideoPreviewProxyCacheTests {
    @Test func policyUsesTierTargetsAndSkipsAlreadySmallMedia() throws {
        let lowPlan = try #require(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: CGSize(width: 960, height: 540)
        ))
        #expect(lowPlan.maximumResolution == CGSize(width: 960, height: 540))
        #expect(lowPlan.exportPresetName == AVAssetExportPreset960x540)

        let mediumPlan = try #require(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: CGSize(width: 1280, height: 720)
        ))
        #expect(mediumPlan.maximumResolution == CGSize(width: 1280, height: 720))
        #expect(mediumPlan.exportPresetName == AVAssetExportPreset1280x720)

        #expect(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 1280, height: 720),
            maximumResolution: CGSize(width: 1280, height: 720)
        ) == nil)
        #expect(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: .zero
        ) == nil)
    }

    @Test func cacheReusesMatchingSourceAndInvalidatesChangedSource() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.mov")
        let generated = root.appendingPathComponent("proxy.mp4")
        try Data(repeating: 1, count: 100).write(to: source)
        try Data(repeating: 2, count: 50).write(to: generated)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )

        let cached = try VideoPreviewProxyCache.store(
            generatedURL: generated,
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        )
        #expect(cached.lastPathComponent == "source_proxy_960x540.mp4")
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .hit(cached))

        try Data(repeating: 3, count: 101).write(to: source)
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.staleSource))
    }

    @Test func cacheSeparatesTargetResolutionAndEvictsLeastRecentEntry() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )
        var sources: [URL] = []
        for index in 0..<3 {
            let source = root.appendingPathComponent("source-\(index).mov")
            let generated = root.appendingPathComponent("proxy-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 2), count: 40).write(to: generated)
            _ = try VideoPreviewProxyCache.store(
                generatedURL: generated,
                sourceURL: source,
                sourceDuration: 5,
                plan: plan,
                now: Date(timeIntervalSince1970: TimeInterval(1_700_000_000 + index)),
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            sources.append(source)
        }
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: sources[0],
            sourceDuration: 5,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        let otherPlan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 1280, height: 720),
            exportPresetName: AVAssetExportPreset1280x720
        )
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: sources[1],
            sourceDuration: 5,
            plan: otherPlan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
    }
}
