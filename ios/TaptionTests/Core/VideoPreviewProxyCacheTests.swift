import AVFoundation
import Foundation
import Testing
@testable import Taption

struct VideoPreviewProxyCacheTests {
    @Test func concurrentProxyStoresPublishCompleteSameAndDifferentKeyEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )

        let sharedSource = root.appendingPathComponent("shared-source.mov")
        try Data(repeating: 1, count: 64).write(to: sharedSource)
        let sharedOutputs = try (0..<8).map { index in
            let output = root.appendingPathComponent("shared-proxy-\(index).mp4")
            try Data(repeating: UInt8(index + 2), count: 128).write(to: output)
            return output
        }
        let sharedResults = ProxyCacheStoreResultCollector()
        let sharedGroup = DispatchGroup()
        for index in sharedOutputs.indices {
            sharedGroup.enter()
            DispatchQueue.global().async {
                defer { sharedGroup.leave() }
                do {
                    let url = try VideoPreviewProxyCache.store(
                        generatedURL: sharedOutputs[index],
                        sourceURL: sharedSource,
                        sourceDuration: 20,
                        plan: plan,
                        maximumEntryCount: 16,
                        maximumByteCount: 100_000,
                        fileManager: FileManager(),
                        cachesDirectoryURL: caches
                    )
                    sharedResults.append(url)
                } catch {
                    sharedResults.append(error)
                }
            }
        }
        sharedGroup.wait()
        #expect(sharedResults.errors.isEmpty)
        #expect(Set(sharedResults.urls.map(\.path)).count == 1)
        let sharedURL = try #require(sharedResults.urls.first)
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: sharedSource,
            sourceDuration: 20,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .hit(sharedURL))

        let sourcesAndOutputs = try (0..<8).map { index in
            let source = root.appendingPathComponent("source-\(index).mov")
            let output = root.appendingPathComponent("proxy-\(index).mp4")
            try Data(repeating: UInt8(index + 10), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 20), count: 128).write(to: output)
            return (source, output)
        }
        let distinctResults = ProxyCacheStoreResultCollector()
        let distinctGroup = DispatchGroup()
        for index in sourcesAndOutputs.indices {
            distinctGroup.enter()
            DispatchQueue.global().async {
                defer { distinctGroup.leave() }
                let pair = sourcesAndOutputs[index]
                do {
                    let url = try VideoPreviewProxyCache.store(
                        generatedURL: pair.1,
                        sourceURL: pair.0,
                        sourceDuration: 20,
                        plan: plan,
                        maximumEntryCount: 16,
                        maximumByteCount: 100_000,
                        fileManager: FileManager(),
                        cachesDirectoryURL: caches
                    )
                    distinctResults.append(url)
                } catch {
                    distinctResults.append(error)
                }
            }
        }
        distinctGroup.wait()
        #expect(distinctResults.errors.isEmpty)
        #expect(Set(distinctResults.urls.map(\.path)).count == sourcesAndOutputs.count)
        #expect(sourcesAndOutputs.allSatisfy { pair in
            if case .hit = VideoPreviewProxyCache.lookup(
                sourceURL: pair.0,
                sourceDuration: 20,
                plan: plan,
                cachesDirectoryURL: caches
            ) { return true }
            return false
        })
        #expect(proxyEntryCount(caches: caches) == 9)
        #expect(sharedStagingEntries(caches: caches).isEmpty)
    }

    @Test func concurrentNLEStoresPublishCompleteSameAndDifferentKeyEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let plan = try #require(NLESeekOptimizedPreviewPolicy.plan(
            sourceSize: CGSize(width: 1920, height: 1080),
            fps: 60
        ))
        let outputs = try (0..<8).map { index in
            let output = root.appendingPathComponent("nle-proxy-\(index).mp4")
            try Data(repeating: UInt8(index + 2), count: 128).write(to: output)
            return output
        }

        let sharedResults = ProxyCacheStoreResultCollector()
        let sharedGroup = DispatchGroup()
        for index in outputs.indices {
            sharedGroup.enter()
            DispatchQueue.global().async {
                defer { sharedGroup.leave() }
                do {
                    let url = try NLESeekOptimizedPreviewCache.store(
                        generatedURL: outputs[index],
                        sourceKey: "shared-source",
                        sourceFPS: 60,
                        sourceTotalFrames: 120,
                        plan: plan,
                        maximumEntryCount: 16,
                        maximumByteCount: 100_000,
                        fileManager: FileManager(),
                        cachesDirectoryURL: caches
                    )
                    sharedResults.append(url)
                } catch {
                    sharedResults.append(error)
                }
            }
        }
        sharedGroup.wait()
        #expect(sharedResults.errors.isEmpty)
        #expect(Set(sharedResults.urls.map(\.path)).count == 1)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "shared-source",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) != nil)

        let distinctResults = ProxyCacheStoreResultCollector()
        let distinctGroup = DispatchGroup()
        for index in outputs.indices {
            distinctGroup.enter()
            DispatchQueue.global().async {
                defer { distinctGroup.leave() }
                do {
                    let url = try NLESeekOptimizedPreviewCache.store(
                        generatedURL: outputs[index],
                        sourceKey: "source-\(index)",
                        sourceFPS: 60,
                        sourceTotalFrames: 120,
                        plan: plan,
                        maximumEntryCount: 16,
                        maximumByteCount: 100_000,
                        fileManager: FileManager(),
                        cachesDirectoryURL: caches
                    )
                    distinctResults.append(url)
                } catch {
                    distinctResults.append(error)
                }
            }
        }
        distinctGroup.wait()
        #expect(distinctResults.errors.isEmpty)
        #expect(Set(distinctResults.urls.map(\.path)).count == outputs.count)
        #expect((0..<outputs.count).allSatisfy { index in
            NLESeekOptimizedPreviewCache.lookup(
                sourceKey: "source-\(index)",
                sourceFPS: 60,
                sourceTotalFrames: 120,
                plan: plan,
                cachesDirectoryURL: caches
            ) != nil
        })
        #expect(nleEntryCount(caches: caches) == 9)
        #expect(sharedStagingEntries(caches: caches).isEmpty)
    }

    @Test func concurrentProxyAndNLEStoresShareRootAndRespectTightBounds() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let proxyPlan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )
        let nlePlan = try #require(NLESeekOptimizedPreviewPolicy.plan(
            sourceSize: CGSize(width: 1920, height: 1080),
            fps: 60
        ))
        let proxySource = root.appendingPathComponent("bounded.mov")
        let proxyOutput = root.appendingPathComponent("bounded-proxy.mp4")
        let nleOutput = root.appendingPathComponent("bounded-nle.mp4")
        try Data(repeating: 1, count: 64).write(to: proxySource)
        try Data(repeating: 2, count: 128).write(to: proxyOutput)
        try Data(repeating: 3, count: 128).write(to: nleOutput)
        let results = ProxyCacheStoreResultCollector()
        let group = DispatchGroup()
        for index in 0..<2 {
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                do {
                    if index == 0 {
                        results.append(try VideoPreviewProxyCache.store(
                            generatedURL: proxyOutput,
                            sourceURL: proxySource,
                            sourceDuration: 20,
                            plan: proxyPlan,
                            maximumEntryCount: 1,
                            maximumByteCount: 600,
                            cachesDirectoryURL: caches
                        ))
                    } else {
                        results.append(try NLESeekOptimizedPreviewCache.store(
                            generatedURL: nleOutput,
                            sourceKey: "nle-bounded",
                            sourceFPS: 60,
                            sourceTotalFrames: 120,
                            plan: nlePlan,
                            maximumEntryCount: 1,
                            maximumByteCount: 600,
                            cachesDirectoryURL: caches
                        ))
                    }
                } catch { results.append(error) }
            }
        }
        group.wait()

        #expect(results.errors.isEmpty)
        #expect(proxyEntryCount(caches: caches) == 1)
        #expect(nleEntryCount(caches: caches) == 1)
        #expect(sharedStagingEntries(caches: caches).isEmpty)
        #expect(proxyCacheByteCount(caches: caches) <= 1_200)
    }

    @Test func clearWinsAgainstConcurrentProxyStore() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let source = root.appendingPathComponent("clear.mov")
        let output = root.appendingPathComponent("clear-proxy.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: output)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let result = ProxyCacheStoreResultCollector()
        DispatchQueue.global().async {
            do {
                result.append(try VideoPreviewProxyCache.store(
                    generatedURL: output,
                    sourceURL: source,
                    sourceDuration: 20,
                    plan: plan,
                    cachesDirectoryURL: caches,
                    stagingCopy: { input, staged in
                        copyStarted.signal()
                        allowCopy.wait()
                        try FileManager.default.copyItem(at: input, to: staged)
                    }
                ))
            } catch { result.append(error) }
        }
        #expect(copyStarted.wait(timeout: .now() + 10) == .success)
        _ = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        )
        allowCopy.signal()
        let deadline = Date().addingTimeInterval(2)
        while result.errors.isEmpty, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        #expect(result.urls.isEmpty)
        #expect(result.errors.first is CancellationError)
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 20,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(proxyEntryCount(caches: caches) == 0)
        #expect(sharedStagingEntries(caches: caches).isEmpty)
    }

    @Test func clearWinsAgainstConcurrentNLEStore() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let output = root.appendingPathComponent("clear-nle.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 2, count: 128).write(to: output)
        let plan = try #require(NLESeekOptimizedPreviewPolicy.plan(
            sourceSize: CGSize(width: 1920, height: 1080),
            fps: 60
        ))
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let result = ProxyCacheStoreResultCollector()
        DispatchQueue.global().async {
            do {
                result.append(try NLESeekOptimizedPreviewCache.store(
                    generatedURL: output,
                    sourceKey: "clear-nle",
                    sourceFPS: 60,
                    sourceTotalFrames: 120,
                    plan: plan,
                    cachesDirectoryURL: caches,
                    stagingCopy: { input, staged in
                        copyStarted.signal()
                        allowCopy.wait()
                        try FileManager.default.copyItem(at: input, to: staged)
                    }
                ))
            } catch { result.append(error) }
        }
        #expect(copyStarted.wait(timeout: .now() + 10) == .success)
        _ = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        )
        allowCopy.signal()
        let deadline = Date().addingTimeInterval(2)
        while result.errors.isEmpty, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        #expect(result.urls.isEmpty)
        #expect(result.errors.first is CancellationError)
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "clear-nle",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(nleEntryCount(caches: caches) == 0)
        #expect(sharedStagingEntries(caches: caches).isEmpty)
    }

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
        let entryDirectory = cached.deletingLastPathComponent()
        let compressedMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json.gz"
        )
        let legacyMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json"
        )
        let compressedMetadata = try Data(contentsOf: compressedMetadataURL)
        let legacyMetadata = try #require(
            TaptionGzip.decodeCompatible(
                compressedMetadata,
                maximumOutputByteCount: 1 * 1_024 * 1_024,
                allowsRaw: false
            )
        )
        #expect(!FileManager.default.fileExists(atPath: legacyMetadataURL.path))
        try legacyMetadata.write(to: legacyMetadataURL, options: .atomic)
        try Data("corrupt-gzip".utf8).write(
            to: compressedMetadataURL,
            options: .atomic
        )
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .hit(cached))
        #expect(FileManager.default.fileExists(atPath: compressedMetadataURL.path))
        #expect(!FileManager.default.fileExists(atPath: legacyMetadataURL.path))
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

    @Test func proxyCacheRejectsOversizeAndPrunesOrphanEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let cacheRoot = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        )
        let malformed = cacheRoot.appendingPathComponent(
            String(repeating: "b", count: 24),
            isDirectory: true
        )
        let staging = cacheRoot.appendingPathComponent(
            ".staging-abandoned",
            isDirectory: true
        )
        for directory in [malformed, staging] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(repeating: 9, count: 20).write(
                to: directory.appendingPathComponent("orphan.bin")
            )
        }
        let source = root.appendingPathComponent("source.mov")
        let generated = root.appendingPathComponent("proxy.mp4")
        try Data(repeating: 1, count: 32).write(to: source)
        try Data(repeating: 2, count: 100).write(to: generated)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )

        #expect(throws: CocoaError.self) {
            _ = try VideoPreviewProxyCache.store(
                generatedURL: generated,
                sourceURL: source,
                sourceDuration: 20,
                plan: plan,
                maximumByteCount: 100,
                cachesDirectoryURL: caches
            )
        }
        try Data(repeating: 2, count: 64).write(to: generated)
        _ = try VideoPreviewProxyCache.store(
            generatedURL: generated,
            sourceURL: source,
            sourceDuration: 20,
            plan: plan,
            cachesDirectoryURL: caches
        )

        #expect(!FileManager.default.fileExists(atPath: malformed.path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }

    @Test func nleSeekPreviewPolicyBoundsResolutionAndGOPDuration() throws {
        let landscape = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        #expect(landscape.renderSize == CGSize(width: 960, height: 540))
        #expect(landscape.keyFrameInterval == 12)
        #expect(landscape.averageBitRate >= 2_000_000)
        #expect(landscape.averageBitRate <= 5_000_000)

        let portrait = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1080, height: 1920),
                fps: 30
            )
        )
        #expect(portrait.renderSize == CGSize(width: 540, height: 960))
        #expect(portrait.keyFrameInterval == 6)
    }

    @Test func nleSeekPreviewCompositionAspectFitsRotatedAndLetterboxMedia()
        throws
    {
        let portraitTransform = CGAffineTransform(
            a: 0,
            b: 1,
            c: -1,
            d: 0,
            tx: 1_080,
            ty: 0
        )
        let portrait = try #require(
            NLESeekOptimizedPreviewVideoComposition.aspectFitTransform(
                naturalSize: CGSize(width: 1_920, height: 1_080),
                preferredTransform: portraitTransform,
                renderSize: CGSize(width: 540, height: 960)
            )
        )
        let portraitRect = CGRect(
            origin: .zero,
            size: CGSize(width: 1_920, height: 1_080)
        ).applying(portrait).standardized
        #expect(abs(portraitRect.minX) < 0.001)
        #expect(abs(portraitRect.minY) < 0.001)
        #expect(abs(portraitRect.width - 540) < 0.001)
        #expect(abs(portraitRect.height - 960) < 0.001)

        let letterbox = try #require(
            NLESeekOptimizedPreviewVideoComposition.aspectFitTransform(
                naturalSize: CGSize(width: 1_920, height: 1_080),
                preferredTransform: .identity,
                renderSize: CGSize(width: 960, height: 960)
            )
        )
        let letterboxRect = CGRect(
            origin: .zero,
            size: CGSize(width: 1_920, height: 1_080)
        ).applying(letterbox).standardized
        #expect(abs(letterboxRect.minX) < 0.001)
        #expect(abs(letterboxRect.minY - 210) < 0.001)
        #expect(abs(letterboxRect.width - 960) < 0.001)
        #expect(abs(letterboxRect.height - 540) < 0.001)
    }

    @Test func nleSeekPreviewCacheRequiresExactSourceIdentity() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let generated = root.appendingPathComponent("nle-proxy.mp4")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        try Data(repeating: 4, count: 128).write(to: generated)
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        let cached = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        )
        let entryDirectory = cached.deletingLastPathComponent()
        let compressedMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json.gz"
        )
        let legacyMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json"
        )
        let compressedMetadata = try Data(contentsOf: compressedMetadataURL)
        let legacyMetadata = try #require(
            TaptionGzip.decodeCompatible(
                compressedMetadata,
                maximumOutputByteCount: 1 * 1_024 * 1_024,
                allowsRaw: false
            )
        )
        try legacyMetadata.write(to: legacyMetadataURL, options: .atomic)
        try Data("corrupt-gzip".utf8).write(
            to: compressedMetadataURL,
            options: .atomic
        )
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        ) == cached)
        #expect(FileManager.default.fileExists(atPath: compressedMetadataURL.path))
        #expect(!FileManager.default.fileExists(atPath: legacyMetadataURL.path))
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_558,
            plan: plan,
            cachesDirectoryURL: caches
        ) == nil)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-b",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        ) == nil)
    }

    @Test func nleSeekPreviewFileIdentityChangesWithSourceRevision() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        let source = root.appendingPathComponent("source.mp4")
        try Data(repeating: 1, count: 128).write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 100)],
            ofItemAtPath: source.path
        )
        let first = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: "source-key",
                sourceURL: source,
                sourceDuration: 2
            )
        )

        try Data(repeating: 2, count: 128).write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 101)],
            ofItemAtPath: source.path
        )
        let second = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: "source-key",
                sourceURL: source,
                sourceDuration: 2
            )
        )
        #expect(first != second)
        #expect(first.contains("bytes=128"))
        #expect(second.contains("mtime_us=101000000"))
    }

    @Test func nleSeekPreviewCacheRemovesPartialAndCorruptEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let generated = root.appendingPathComponent("generated.mp4")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        try Data(repeating: 7, count: 128).write(to: generated)
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )

        let partial = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "partial",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        let partialDirectory = partial.deletingLastPathComponent()
        try FileManager.default.removeItem(
            at: partialDirectory.appendingPathComponent("metadata.json.gz")
        )
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "partial",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(!FileManager.default.fileExists(atPath: partialDirectory.path))

        let corrupt = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "corrupt",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        let corruptDirectory = corrupt.deletingLastPathComponent()
        try Data("not-json".utf8).write(
            to: corruptDirectory.appendingPathComponent("metadata.json.gz")
        )
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "corrupt",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.unreadableMetadata))
        #expect(!FileManager.default.fileExists(atPath: corruptDirectory.path))

        let corruptOutput = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "corrupt-output",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        try Data(repeating: 8, count: 64).write(to: corruptOutput)
        let corruptOutputDirectory =
            corruptOutput.deletingLastPathComponent()
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "corrupt-output",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.corruptOutput))
        #expect(
            !FileManager.default.fileExists(
                atPath: corruptOutputDirectory.path
            )
        )
    }

    @Test func nleSeekPreviewCacheEvictsOldEntriesAndRejectsOversizeOutput()
        throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        for index in 0..<3 {
            let generated = root.appendingPathComponent(
                "generated-\(index).mp4"
            )
            try Data(repeating: UInt8(index + 1), count: 80).write(
                to: generated
            )
            let cached = try NLESeekOptimizedPreviewCache.store(
                generatedURL: generated,
                sourceKey: "source-\(index)",
                sourceFPS: 60,
                sourceTotalFrames: 120,
                plan: plan,
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            try FileManager.default.setAttributes(
                [
                    .modificationDate:
                        Date(timeIntervalSince1970: TimeInterval(100 + index))
                ],
                ofItemAtPath: cached.deletingLastPathComponent().path
            )
        }
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "source-0",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "source-1",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) != nil)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "source-2",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) != nil)

        let oversized = root.appendingPathComponent("oversized.mp4")
        try Data(repeating: 9, count: 100).write(to: oversized)
        do {
            _ = try NLESeekOptimizedPreviewCache.store(
                generatedURL: oversized,
                sourceKey: "oversized",
                sourceFPS: 60,
                sourceTotalFrames: 120,
                plan: plan,
                maximumByteCount: 100,
                cachesDirectoryURL: caches
            )
            Issue.record("Expected cache-cap failure.")
        } catch let error as NLESeekOptimizedPreviewError {
            #expect(error.context.failureKind == .cacheCapacity)
            #expect(error.context.generatedTemporaryByteCount == 100)
            #expect(error.context.cacheMaximumByteCount == 100)
            #expect(error.context.nsErrorChain.map(\.domain) == [
                NSCocoaErrorDomain
            ])
            #expect(
                error.context.nsErrorChain.first?.code
                    == CocoaError.Code.fileWriteOutOfSpace.rawValue
            )
        }
    }

    @Test func nleSeekPreviewNextStorePrunesOrphanAndStagingEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let nleRoot = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        ).appendingPathComponent("nle-seek", isDirectory: true)
        let malformed = nleRoot.appendingPathComponent(
            String(repeating: "c", count: 24),
            isDirectory: true
        )
        let staging = nleRoot.appendingPathComponent(
            ".staging-abandoned",
            isDirectory: true
        )
        for directory in [malformed, staging] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(repeating: 9, count: 20).write(
                to: directory.appendingPathComponent("orphan.bin")
            )
        }
        let generated = root.appendingPathComponent("generated.mp4")
        try Data(repeating: 7, count: 128).write(to: generated)
        let plan = try #require(NLESeekOptimizedPreviewPolicy.plan(
            sourceSize: CGSize(width: 1920, height: 1080),
            fps: 60
        ))

        _ = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "source",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )

        #expect(!FileManager.default.fileExists(atPath: malformed.path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }

    @Test func nleSeekPreviewTemporaryOutputRemovesCancelledPartialFile()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            let _: URL = try await NLESeekOptimizedPreviewTemporaryOutput
                .withFile(directoryURL: root) { temporaryURL in
                    try Data(repeating: 3, count: 256).write(
                        to: temporaryURL
                    )
                    throw CancellationError()
                }
            Issue.record("Expected cancellation.")
        } catch is CancellationError {
            // Expected.
        }
        let leftovers = (
            try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil
            )
        ) ?? []
        #expect(leftovers.isEmpty)
    }

    @Test func nleSeekPreviewEncodesPlayableExactFrameAudioVideoArtifact()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let videoURL = root.appendingPathComponent("source.mp4")
        let audioURL = root.appendingPathComponent("source.caf")
        try await makeTinyNLEVideo(
            at: videoURL,
            width: 160,
            height: 90,
            frameRate: 30,
            frameCount: 30
        )
        try makeNLESeekPreviewAudio(
            at: audioURL,
            duration: 1
        )
        let source = try await makeNLESeekPreviewAudioVideoComposition(
            videoURL: videoURL,
            audioURL: audioURL
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 160, height: 90),
                fps: 30
            )
        )
        let artifact = try await NLESeekOptimizedPreviewService
            .generateArtifactAndStore(
                asset: source,
                sourceKey: "integration-source",
                sourceFPS: 30,
                sourceTotalFrames: 30,
                plan: plan,
                cachesDirectoryURL:
                    root.appendingPathComponent("Caches", isDirectory: true),
                temporaryDirectoryURL:
                    root.appendingPathComponent("Temporary", isDirectory: true)
            )
        #expect(artifact.videoSampleCount == 30)
        #expect(artifact.audioSampleCount > 0)
        #expect(artifact.byteCount > 0)
        #expect(FileManager.default.fileExists(atPath: artifact.url.path))

        let outputAsset = AVURLAsset(url: artifact.url)
        let duration = try await outputAsset.load(.duration)
        let videoTracks = try await outputAsset.loadTracks(
            withMediaType: .video
        )
        let audioTracks = try await outputAsset.loadTracks(
            withMediaType: .audio
        )
        let videoTrack = try #require(videoTracks.first)
        let audioTrack = try #require(audioTracks.first)
        let naturalSize = try await videoTrack.load(.naturalSize)
        let nominalFPS = try await videoTrack.load(.nominalFrameRate)
        #expect(abs(duration.seconds - 1) < 0.04)
        #expect(naturalSize == plan.renderSize)
        #expect(abs(Double(nominalFPS) - 30) < 0.1)

        let compressed = try readNLESeekPreviewCompressedVideo(
            asset: outputAsset,
            track: videoTrack
        )
        #expect(compressed.sampleCount == 30)
        #expect(compressed.decodeOrderMatchesPresentation)
        #expect(compressed.syncSampleIndexes.first == 0)
        for pair in zip(
            compressed.syncSampleIndexes,
            compressed.syncSampleIndexes.dropFirst()
        ) {
            #expect(pair.1 - pair.0 <= plan.keyFrameInterval)
        }
        #expect(try readFirstNLESeekPreviewDecodedSample(
            asset: outputAsset,
            track: videoTrack,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_32BGRA
            ]
        ))
        #expect(try readFirstNLESeekPreviewDecodedSample(
            asset: outputAsset,
            track: audioTrack,
            outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
        ))
    }

    @Test func nleSeekPreviewCacheCapacityFailurePreservesDiagnostics()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceURL = root.appendingPathComponent("source.mp4")
        try await makeTinyNLEVideo(
            at: sourceURL,
            width: 160,
            height: 90,
            frameRate: 30,
            frameCount: 30
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 160, height: 90),
                fps: 30
            )
        )
        do {
            _ = try await NLESeekOptimizedPreviewService
                .generateArtifactAndStore(
                    asset: AVURLAsset(url: sourceURL),
                    sourceKey: "cache-cap-source",
                    sourceFPS: 30,
                    sourceTotalFrames: 30,
                    plan: plan,
                    cachesDirectoryURL: root.appendingPathComponent(
                        "Caches",
                        isDirectory: true
                    ),
                    temporaryDirectoryURL: root.appendingPathComponent(
                        "Temporary",
                        isDirectory: true
                    ),
                    maximumCacheByteCount: 1
                )
            Issue.record("Expected cache-cap failure.")
        } catch let error as NLESeekOptimizedPreviewError {
            #expect(error.context.failureKind == .cacheCapacity)
            #expect((error.context.generatedTemporaryByteCount ?? 0) > 0)
            #expect(error.context.cacheMaximumByteCount == 1)
            #expect(error.context.readerStatus == nil)
            #expect(error.context.writerStatus == nil)
            #expect(error.context.nsErrorChain.first?.domain == NSCocoaErrorDomain)
            #expect(
                error.context.nsErrorChain.first?.code
                    == CocoaError.Code.fileWriteOutOfSpace.rawValue
            )
        }
    }

    @Test func nleSeekPreviewErrorContextRetainsReaderWriterAndCancellationKinds() {
        let nested = NSError(
            domain: "AVFoundationErrorDomain",
            code: -11800,
            userInfo: [NSLocalizedDescriptionKey: "reader failed"]
        )
        let underlying = NSError(
            domain: "NLETest",
            code: 42,
            userInfo: [
                NSLocalizedDescriptionKey: "writer failed",
                NSUnderlyingErrorKey: nested
            ]
        )
        let error = NLESeekOptimizedPreviewError(
            failureKind: .readerWriter,
            message: "encode failed",
            generatedTemporaryByteCount: 128,
            cacheMaximumByteCount: 512,
            readerStatus: "failed",
            writerStatus: "cancelled",
            underlyingError: underlying
        )
        #expect(error.context.failureKind == .readerWriter)
        #expect(error.context.generatedTemporaryByteCount == 128)
        #expect(error.context.cacheMaximumByteCount == 512)
        #expect(error.context.readerStatus == "failed")
        #expect(error.context.writerStatus == "cancelled")
        #expect(error.context.nsErrorChain.map(\.domain) == [
            "NLETest",
            "AVFoundationErrorDomain"
        ])
        #expect(
            NLESeekOptimizedPreviewFailureKind.cancellation.rawValue
                == "cancellation"
        )
    }

    @Test func nleSeekPreviewGenerationGateSeparatesCurrentStaleAndCancelled() {
        #expect(
            NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                taskIsCancelled: false,
                currentGeneration: 7,
                expectedGeneration: 7
            ) == nil
        )
        #expect(
            NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                taskIsCancelled: false,
                currentGeneration: 8,
                expectedGeneration: 7
            ) == "stale"
        )
        #expect(
            NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                taskIsCancelled: true,
                currentGeneration: 7,
                expectedGeneration: 7
            ) == "cancelled"
        )
    }

    @Test func nleSeekPreviewStagingOutOfSpaceIsFilesystemFailure()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceURL = root.appendingPathComponent("source.mp4")
        try await makeTinyNLEVideo(
            at: sourceURL,
            width: 160,
            height: 90,
            frameRate: 30,
            frameCount: 30
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 160, height: 90),
                fps: 30
            )
        )
        do {
            _ = try await NLESeekOptimizedPreviewService
                .generateArtifactAndStore(
                    asset: AVURLAsset(url: sourceURL),
                    sourceKey: "filesystem-source",
                    sourceFPS: 30,
                    sourceTotalFrames: 30,
                    plan: plan,
                    cachesDirectoryURL: root.appendingPathComponent(
                        "Caches",
                        isDirectory: true
                    ),
                    temporaryDirectoryURL: root.appendingPathComponent(
                        "Temporary",
                        isDirectory: true
                    ),
                    maximumCacheByteCount: 10_000_000,
                    stagingCopy: { _, _ in
                        throw CocoaError(.fileWriteOutOfSpace)
                    }
                )
            Issue.record("Expected staging filesystem failure.")
        } catch let error as NLESeekOptimizedPreviewError {
            #expect(error.context.failureKind == .filesystem)
            #expect((error.context.generatedTemporaryByteCount ?? 0) > 0)
            #expect(error.context.cacheMaximumByteCount == 10_000_000)
            #expect(error.context.nsErrorChain.first?.domain == NSCocoaErrorDomain)
            #expect(
                error.context.nsErrorChain.first?.code
                    == CocoaError.Code.fileWriteOutOfSpace.rawValue
            )
        }
    }

    private struct CompressedVideoEvidence {
        let sampleCount: Int
        let syncSampleIndexes: [Int]
        let decodeOrderMatchesPresentation: Bool
    }

    private func makeNLESeekPreviewAudio(
        at url: URL,
        duration: TimeInterval
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sampleRate = 48_000.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let frameCount = AVAudioFrameCount(
            max(1, Int(duration * sampleRate))
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        buffer.frameLength = frameCount
        if let samples = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                samples[frame] = Float(
                    sin(2 * Double.pi * 440 * Double(frame) / sampleRate)
                        * 0.05
                )
            }
        }
        try file.write(from: buffer)
    }

    private func makeNLESeekPreviewAudioVideoComposition(
        videoURL: URL,
        audioURL: URL
    ) async throws -> AVMutableComposition {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        let videoTrack = try #require(
            try await videoAsset.loadTracks(withMediaType: .video).first
        )
        let audioTrack = try #require(
            try await audioAsset.loadTracks(withMediaType: .audio).first
        )
        let duration = try await videoAsset.load(.duration)
        let timeRange = CMTimeRange(start: .zero, duration: duration)
        let composition = AVMutableComposition()
        let compositionVideoTrack = try #require(
            composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionVideoTrack.insertTimeRange(
            timeRange,
            of: videoTrack,
            at: .zero
        )
        compositionVideoTrack.preferredTransform = try await videoTrack.load(
            .preferredTransform
        )
        let compositionAudioTrack = try #require(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionAudioTrack.insertTimeRange(
            timeRange,
            of: audioTrack,
            at: .zero
        )
        return composition
    }

    private func readNLESeekPreviewCompressedVideo(
        asset: AVAsset,
        track: AVAssetTrack
    ) throws -> CompressedVideoEvidence {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: nil
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw CocoaError(.fileReadUnknown)
        }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        var sampleCount = 0
        var syncSampleIndexes: [Int] = []
        var decodeOrderMatchesPresentation = true
        while let sample = output.copyNextSampleBuffer() {
            let presentation = CMSampleBufferGetPresentationTimeStamp(sample)
            let duration = CMSampleBufferGetDuration(sample)
            guard presentation.isValid,
                  duration.isValid,
                  duration > .zero else {
                continue
            }
            let attachments = CMSampleBufferGetSampleAttachmentsArray(
                sample,
                createIfNecessary: false
            ) as? [[CFString: Any]]
            let isNotSync =
                attachments?.first?[kCMSampleAttachmentKey_NotSync]
                    as? Bool
                ?? false
            if !isNotSync {
                syncSampleIndexes.append(sampleCount)
            }
            let decode = CMSampleBufferGetDecodeTimeStamp(sample)
            if decode.isValid,
               abs(decode.seconds - presentation.seconds) > 0.000_001 {
                decodeOrderMatchesPresentation = false
            }
            sampleCount += 1
        }
        guard reader.status == .completed else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        return CompressedVideoEvidence(
            sampleCount: sampleCount,
            syncSampleIndexes: syncSampleIndexes,
            decodeOrderMatchesPresentation: decodeOrderMatchesPresentation
        )
    }

    private func readFirstNLESeekPreviewDecodedSample(
        asset: AVAsset,
        track: AVAssetTrack,
        outputSettings: [String: Any]
    ) throws -> Bool {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: outputSettings
        )
        guard reader.canAdd(output) else {
            throw CocoaError(.fileReadUnknown)
        }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        return output.copyNextSampleBuffer() != nil
    }

    private func proxyEntryCount(caches: URL) -> Int {
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        )
        return ((try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []).filter {
            $0.lastPathComponent.count == 24
        }.count
    }

    private func nleEntryCount(caches: URL) -> Int {
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        ).appendingPathComponent("nle-seek", isDirectory: true)
        return ((try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []).filter {
            $0.lastPathComponent.count == 24
        }.count
    }

    private func sharedStagingEntries(caches: URL) -> [URL] {
        let root = TaptionManagedCacheWorkspace.previewProxyStagingDirectory(
            cachesDirectoryURL: caches
        )
        return (try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
    }

    private func proxyCacheByteCount(caches: URL) -> Int64 {
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        )
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
        )
        var total: Int64 = 0
        while let url = enumerator?.nextObject() as? URL {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }
}

private final class ProxyCacheStoreResultCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storedURLs: [URL] = []
    private var storedErrors: [Error] = []

    var urls: [URL] {
        lock.withLock { storedURLs }
    }

    var errors: [Error] {
        lock.withLock { storedErrors }
    }

    func append(_ url: URL) {
        lock.withLock { storedURLs.append(url) }
    }

    func append(_ error: Error) {
        lock.withLock { storedErrors.append(error) }
    }
}
