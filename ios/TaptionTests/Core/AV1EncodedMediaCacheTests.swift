import Foundation
import Testing
@testable import Taption

struct AV1EncodedMediaCacheTests {
    @Test func concurrentSameAndDifferentKeyStoresPublishCompleteEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let sharedSource = root.appendingPathComponent("shared-source.webm")
        try Data(repeating: 1, count: 64).write(to: sharedSource)
        let sharedOutputs = try (0..<8).map { index in
            let output = root.appendingPathComponent("shared-output-\(index).mp4")
            try Data(repeating: UInt8(index + 2), count: 128).write(to: output)
            return output
        }
        let sharedResults = AV1CacheStoreResultCollector()
        let sharedGroup = DispatchGroup()
        for index in sharedOutputs.indices {
            sharedGroup.enter()
            DispatchQueue.global().async {
                defer { sharedGroup.leave() }
                do {
                    let url = try storeTestDerivative(
                        transcodedURL: sharedOutputs[index],
                        sourceURL: sharedSource,
                        sourceDuration: 20,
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
        #expect(sharedResults.urls.count == sharedOutputs.count)
        #expect(Set(sharedResults.urls.map(\.path)).count == 1)
        let sharedURL = try #require(sharedResults.urls.first)
        #expect(
            lookupTestDerivative(
                sourceURL: sharedSource,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .hit(sharedURL)
        )
        #expect(managedEntryCount(caches: caches) == 1)

        let sourcesAndOutputs = try (0..<8).map { index in
            let source = root.appendingPathComponent("source-\(index).webm")
            let output = root.appendingPathComponent("output-\(index).mp4")
            try Data(repeating: UInt8(index + 10), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 20), count: 128).write(to: output)
            return (source, output)
        }
        let distinctResults = AV1CacheStoreResultCollector()
        let distinctGroup = DispatchGroup()
        for index in sourcesAndOutputs.indices {
            distinctGroup.enter()
            DispatchQueue.global().async {
                defer { distinctGroup.leave() }
                let pair = sourcesAndOutputs[index]
                do {
                    let url = try storeTestDerivative(
                        transcodedURL: pair.1,
                        sourceURL: pair.0,
                        sourceDuration: 20,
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
            if case .hit = lookupTestDerivative(
                sourceURL: pair.0,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) { return true }
            return false
        })
        #expect(managedEntryCount(caches: caches) == 9)
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @Test func concurrentDifferentKeysRespectOneEntryTrimBound() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let pairs = try (0..<8).map { index in
            let source = root.appendingPathComponent("bounded-source-\(index).webm")
            let output = root.appendingPathComponent("bounded-output-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 20), count: 128).write(to: output)
            return (source, output)
        }
        let results = AV1CacheStoreResultCollector()
        let group = DispatchGroup()
        for index in pairs.indices {
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                do {
                    results.append(try storeTestDerivative(
                        transcodedURL: pairs[index].1,
                        sourceURL: pairs[index].0,
                        sourceDuration: 20,
                        maximumEntryCount: 1,
                        maximumByteCount: 10_000,
                        cachesDirectoryURL: caches
                    ))
                } catch { results.append(error) }
            }
        }
        group.wait()

        #expect(results.errors.isEmpty)
        #expect(managedEntryCount(caches: caches) == 1)
        let hitCount = pairs.filter { pair in
            if case .hit = lookupTestDerivative(
                sourceURL: pair.0,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) { return true }
            return false
        }.count
        #expect(hitCount == 1)
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @Test func concurrentDifferentKeysRespectTightByteBound() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let pairs = try (0..<2).map { index in
            let source = root.appendingPathComponent("byte-source-\(index).webm")
            let output = root.appendingPathComponent("byte-output-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 20), count: 128).write(to: output)
            return (source, output)
        }
        let results = AV1CacheStoreResultCollector()
        let group = DispatchGroup()
        for index in pairs.indices {
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                do {
                    results.append(try storeTestDerivative(
                        transcodedURL: pairs[index].1,
                        sourceURL: pairs[index].0,
                        sourceDuration: 20,
                        maximumEntryCount: 2,
                        maximumByteCount: 600,
                        cachesDirectoryURL: caches
                    ))
                } catch { results.append(error) }
            }
        }
        group.wait()

        #expect(results.errors.isEmpty)
        #expect(managedEntryCount(caches: caches) == 1)
        #expect(pairs.filter { pair in
            if case .hit = lookupTestDerivative(
                sourceURL: pair.0,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) { return true }
            return false
        }.count == 1)
        #expect(stagingEntries(caches: caches).isEmpty)
        #expect(managedCacheByteCount(caches: caches) <= 600)
    }

    @Test func clearWinsAgainstStoreCopyWithoutBlockingLookup() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let source = root.appendingPathComponent("clear-source.webm")
        let output = root.appendingPathComponent("clear-output.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: output)
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let result = AV1CacheStoreResultCollector()
        DispatchQueue.global().async {
            do {
                result.append(try storeTestDerivative(
                    transcodedURL: output,
                    sourceURL: source,
                    sourceDuration: 20,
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

        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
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
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        #expect(managedEntryCount(caches: caches) == 0)
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @Test func cancelledStoreDoesNotPublishAfterStagingCopy() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("cancel-source.webm")
        let output = root.appendingPathComponent("cancel-output.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: output)
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let storeTask = Task.detached {
            try storeTestDerivative(
                transcodedURL: output,
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches,
                stagingCopy: { input, staged in
                    copyStarted.signal()
                    allowCopy.wait()
                    try FileManager.default.copyItem(at: input, to: staged)
                }
            )
        }
        #expect(copyStarted.wait(timeout: .now() + 10) == .success)

        storeTask.cancel()
        allowCopy.signal()
        do {
            _ = try await storeTask.value
            Issue.record("A cancelled cache store must not publish.")
        } catch is CancellationError {
        } catch {
            Issue.record("Expected CancellationError, received \(error).")
        }

        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        #expect(managedEntryCount(caches: caches) == 0)
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @Test func sameKeyLookupNeverObservesPartialReplacement() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("replacement-source.webm")
        let oldOutput = root.appendingPathComponent("old.mp4")
        let newOutput = root.appendingPathComponent("new.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: oldOutput)
        try Data(repeating: 3, count: 256).write(to: newOutput)
        let oldURL = try storeTestDerivative(
            transcodedURL: oldOutput,
            sourceURL: source,
            sourceDuration: 20,
            cachesDirectoryURL: caches
        )
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let result = AV1CacheStoreResultCollector()
        DispatchQueue.global().async {
            do {
                result.append(try storeTestDerivative(
                    transcodedURL: newOutput,
                    sourceURL: source,
                    sourceDuration: 20,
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
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .hit(oldURL)
        )
        allowCopy.signal()
        let deadline = Date().addingTimeInterval(2)
        while result.urls.isEmpty, result.errors.isEmpty, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        let newURL = try #require(result.urls.first)
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .hit(newURL)
        )
        #expect((try Data(contentsOf: newURL)).count == 256)
        #expect(managedEntryCount(caches: caches) == 1)
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @MainActor
    @Test func blockedStagingCopyDoesNotHoldCacheRootLockOrMainActor() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("responsive-source.webm")
        let output = root.appendingPathComponent("responsive-output.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: output)
        let copyStarted = DispatchSemaphore(value: 0)
        let allowCopy = DispatchSemaphore(value: 0)
        let result = AV1CacheStoreResultCollector()
        DispatchQueue.global().async {
            do {
                result.append(try storeTestDerivative(
                    transcodedURL: output,
                    sourceURL: source,
                    sourceDuration: 20,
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

        var heartbeat = false
        await Task.yield()
        heartbeat = true
        #expect(heartbeat)
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        allowCopy.signal()
        let deadline = Date().addingTimeInterval(2)
        while result.urls.isEmpty, result.errors.isEmpty, Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(result.errors.isEmpty)
        #expect(result.urls.count == 1)
    }

    @Test func storedEncodeIsReusedOnlyWhileSourceContentHashMatches() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("source.mp4")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: encoded)
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: source.path)

        let cachedURL = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 12.5,
            cachesDirectoryURL: caches
        )
        let entryDirectory = cachedURL.deletingLastPathComponent()
        let compressedMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json.gz"
        )
        let legacyMetadataURL = entryDirectory.appendingPathComponent(
            "metadata.json"
        )
        let compressedMetadata = try Data(contentsOf: compressedMetadataURL)
        #expect(
            TaptionGzip.compatibleStorageFormat(of: compressedMetadata)
                == .versioned
        )
        #expect(!FileManager.default.fileExists(atPath: legacyMetadataURL.path))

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
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 12.5,
                cachesDirectoryURL: caches
            ) == .hit(cachedURL)
        )
        #expect(FileManager.default.fileExists(atPath: compressedMetadataURL.path))
        #expect(!FileManager.default.fileExists(atPath: legacyMetadataURL.path))

        #expect(cachedURL.lastPathComponent == "source_enc.mp4")
        #expect(FileManager.default.fileExists(atPath: cachedURL.path))
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 12.5,
                cachesDirectoryURL: caches
            ) == .hit(cachedURL)
        )

        try Data(repeating: 3, count: 65).write(to: source)
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 12.5,
                cachesDirectoryURL: caches
            ) == .miss(.staleSource)
        )
        #expect(!FileManager.default.fileExists(atPath: cachedURL.path))
    }

    @Test func durationIsNotPartOfExactDerivativeIdentity() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("duration-source.mkv")
        let encoded = root.appendingPathComponent("duration-output.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 32).write(to: source)
        try Data(repeating: 5, count: 48).write(to: encoded)
        let cachedURL = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 30,
            cachesDirectoryURL: caches
        )

        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 31,
                cachesDirectoryURL: caches
            ) == .hit(cachedURL)
        )
    }

    @Test func contentHashInvalidatesSameSizeAndModificationTimeMutation() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("same-metadata.webm")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 64).write(to: source)
        try Data(repeating: 5, count: 128).write(to: encoded)
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: modifiedAt],
            ofItemAtPath: source.path
        )
        let cachedURL = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 20,
            cachesDirectoryURL: caches
        )

        try Data(repeating: 6, count: 64).write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: modifiedAt],
            ofItemAtPath: source.path
        )

        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.staleSource)
        )
        #expect(!FileManager.default.fileExists(atPath: cachedURL.path))
    }

    @Test func fullContentHashDetectsMiddleByteMutation() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("multi-chunk.webm")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var bytes = Data(repeating: 7, count: 3 * 1_024 * 1_024)
        try bytes.write(to: source)
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: modifiedAt],
            ofItemAtPath: source.path
        )
        let before = AV1EncodedMediaCache.sourceContentHash(sourceURL: source)

        bytes[bytes.count / 2] = 8
        try bytes.write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: modifiedAt],
            ofItemAtPath: source.path
        )
        let after = AV1EncodedMediaCache.sourceContentHash(sourceURL: source)

        #expect(before != nil)
        #expect(after != nil)
        #expect(before != after)
    }

    @Test func derivativeIdentityRequiresCodecContainerAndPolicyMatch() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("identity.webm")
        let encoded = root.appendingPathComponent("identity.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 64).write(to: source)
        try Data(repeating: 10, count: 128).write(to: encoded)
        let cachedURL = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 20,
            cachesDirectoryURL: caches
        )

        let mismatches: [(
            MediaCodecVideoCodec,
            String,
            MediaCodecVideoCodec,
            MediaCodecContainer,
            String
        )] = [
            (MediaCodecVideoCodec.vp9, "webm", .hevc, .mp4, testDerivativePolicyID),
            (.av1, "mkv", .hevc, .mp4, testDerivativePolicyID),
            (.av1, "webm", .h264, .mp4, testDerivativePolicyID),
            (.av1, "webm", .hevc, .mov, testDerivativePolicyID),
            (.av1, "webm", .hevc, .mp4, "different-policy")
        ]
        for (sourceCodec, sourceContainer, codec, container, policyID) in mismatches {
            #expect(
                AV1EncodedMediaCache.lookup(
                    sourceURL: source,
                    sourceDuration: 20,
                    sourceCodec: sourceCodec,
                    sourceContainer: sourceContainer,
                    outputCodec: codec,
                    outputContainer: container,
                    conversionPolicyID: policyID,
                    cachesDirectoryURL: caches
                ) == .miss(.staleSource)
            )
        }
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .hit(cachedURL)
        )
    }

    @Test func legacyV2MetadataIsNotReusedOrRewritten() throws {
        let fixture = try makeLegacyV2Entry()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        #expect(
            lookupTestDerivative(
                sourceURL: fixture.source,
                sourceDuration: 20,
                cachesDirectoryURL: fixture.caches
            ) == .miss(.unreadableMetadata)
        )
        #expect(FileManager.default.fileExists(atPath: fixture.legacyMetadata.path))
        #expect(!FileManager.default.fileExists(atPath: fixture.compressedMetadata.path))
        #expect(FileManager.default.fileExists(atPath: fixture.cachedURL.path))
    }

    @Test func legacyV2EntryIsReplacedAtomicallyByV4Store() throws {
        let fixture = try makeLegacyV2Entry()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let replacement = fixture.root.appendingPathComponent("replacement.mp4")
        try Data(repeating: 12, count: 256).write(to: replacement)

        let published = try storeTestDerivative(
            transcodedURL: replacement,
            sourceURL: fixture.source,
            sourceDuration: 20,
            cachesDirectoryURL: fixture.caches
        )

        #expect(published == fixture.cachedURL)
        #expect((try Data(contentsOf: published)).count == 256)
        #expect(!FileManager.default.fileExists(atPath: fixture.legacyMetadata.path))
        #expect(FileManager.default.fileExists(atPath: fixture.compressedMetadata.path))
        #expect(
            lookupTestDerivative(
                sourceURL: fixture.source,
                sourceDuration: 20,
                cachesDirectoryURL: fixture.caches
            ) == .hit(published)
        )
    }

    @Test func sourceMutationDuringStagingDoesNotPublish() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("mutating.webm")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 13, count: 64).write(to: source)
        try Data(repeating: 14, count: 128).write(to: encoded)

        #expect(throws: CocoaError.self) {
            _ = try storeTestDerivative(
                transcodedURL: encoded,
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches,
                stagingCopy: { input, staged in
                    try FileManager.default.copyItem(at: input, to: staged)
                    try Data(repeating: 15, count: 64).write(to: source)
                }
            )
        }
        #expect(
            lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        #expect(stagingEntries(caches: caches).isEmpty)
    }

    @Test func leastRecentlyUsedEntryIsEvictedAtBound() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var sources: [URL] = []
        for index in 0..<3 {
            let source = root.appendingPathComponent("source-\(index).webm")
            let encoded = root.appendingPathComponent("encoded-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 32).write(to: source)
            try Data(repeating: UInt8(index + 2), count: 64).write(to: encoded)
            _ = try storeTestDerivative(
                transcodedURL: encoded,
                sourceURL: source,
                sourceDuration: 20,
                now: Date(timeIntervalSince1970: TimeInterval(1_700_000_000 + index)),
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            sources.append(source)
        }

        #expect(
            lookupTestDerivative(
                sourceURL: sources[0],
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        for source in sources.dropFirst() {
            guard case .hit = lookupTestDerivative(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) else {
                Issue.record("Expected retained cache hit for \(source.lastPathComponent)")
                continue
            }
        }
    }

    @Test func storeRejectsOversizeOutputBeforeCreatingCacheEntry() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("source.webm")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 32).write(to: source)
        try Data(repeating: 2, count: 100).write(to: encoded)

        #expect(throws: CocoaError.self) {
            _ = try storeTestDerivative(
                transcodedURL: encoded,
                sourceURL: source,
                sourceDuration: 20,
                maximumByteCount: 100,
                cachesDirectoryURL: caches
            )
        }
        let cacheRoot = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        #expect(
            ((try? FileManager.default.contentsOfDirectory(
                at: cacheRoot,
                includingPropertiesForKeys: nil
            )) ?? []).isEmpty
        )
    }

    @Test func nextStorePrunesMalformedAndAbandonedStagingEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let cacheRoot = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let malformed = cacheRoot.appendingPathComponent(
            String(repeating: "a", count: 24),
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
        let source = root.appendingPathComponent("source.webm")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try Data(repeating: 1, count: 32).write(to: source)
        try Data(repeating: 2, count: 64).write(to: encoded)

        _ = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 20,
            cachesDirectoryURL: caches
        )

        #expect(!FileManager.default.fileExists(atPath: malformed.path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }

    private func makeLegacyV2Entry() throws -> (
        root: URL,
        caches: URL,
        source: URL,
        cachedURL: URL,
        legacyMetadata: URL,
        compressedMetadata: URL
    ) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("legacy-v2.webm")
        let encoded = root.appendingPathComponent("legacy-v2.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 10, count: 64).write(to: source)
        try Data(repeating: 11, count: 128).write(to: encoded)
        let cachedURL = try storeTestDerivative(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 20,
            cachesDirectoryURL: caches
        )
        guard let signature = AV1EncodedMediaCache.sourceSignature(
            sourceURL: source,
            sourceDuration: 20
        ) else {
            throw CocoaError(.fileReadUnknown)
        }
        let entryDirectory = cachedURL.deletingLastPathComponent()
        let compressedMetadata = entryDirectory.appendingPathComponent(
            "metadata.json.gz"
        )
        let legacyMetadata = entryDirectory.appendingPathComponent(
            "metadata.json"
        )
        let metadata: [String: Any] = [
            "schemaVersion": 2,
            "sourceSignature": [
                "fileSize": signature.fileSize,
                "modificationTimeMicros": signature.modificationTimeMicros,
                "durationMicros": signature.durationMicros
            ],
            "outputFilename": cachedURL.lastPathComponent,
            "createdAtMicros": 1_700_000_000_000_000 as Int64,
            "lastAccessedAtMicros": 1_700_000_000_000_000 as Int64
        ]
        try FileManager.default.removeItem(at: compressedMetadata)
        try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
            .write(to: legacyMetadata, options: .atomic)
        return (
            root,
            caches,
            source,
            cachedURL,
            legacyMetadata,
            compressedMetadata
        )
    }

    private func managedEntryCount(caches: URL) -> Int {
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        return ((try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []).filter { $0.lastPathComponent.count == 24 }.count
    }

    private func stagingEntries(caches: URL) -> [URL] {
        let root = TaptionManagedCacheWorkspace.encodedMediaStagingDirectory(
            cachesDirectoryURL: caches
        )
        return (try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
    }

    private func managedCacheByteCount(caches: URL) -> Int64 {
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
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

private let testDerivativePolicyID = "test-hevc-mp4-v4"

private func lookupTestDerivative(
    sourceURL: URL,
    sourceDuration: TimeInterval,
    sourceCodec: MediaCodecVideoCodec = .av1,
    sourceContainer: String = "webm",
    now: Date = Date(),
    fileManager: FileManager = .default,
    cachesDirectoryURL: URL? = nil
) -> AV1EncodedMediaCache.LookupResult {
    AV1EncodedMediaCache.lookup(
        sourceURL: sourceURL,
        sourceDuration: sourceDuration,
        sourceCodec: sourceCodec,
        sourceContainer: sourceContainer,
        outputCodec: .hevc,
        outputContainer: .mp4,
        conversionPolicyID: testDerivativePolicyID,
        now: now,
        fileManager: fileManager,
        cachesDirectoryURL: cachesDirectoryURL
    )
}

private func storeTestDerivative(
    transcodedURL: URL,
    sourceURL: URL,
    sourceDuration: TimeInterval,
    sourceCodec: MediaCodecVideoCodec = .av1,
    sourceContainer: String = "webm",
    now: Date = Date(),
    maximumEntryCount: Int = AV1EncodedMediaCache.defaultMaximumEntryCount,
    maximumByteCount: Int64 = AV1EncodedMediaCache.defaultMaximumByteCount,
    fileManager: FileManager = .default,
    cachesDirectoryURL: URL? = nil,
    stagingCopy: ((URL, URL) throws -> Void)? = nil
) throws -> URL {
    try AV1EncodedMediaCache.store(
        transcodedURL: transcodedURL,
        sourceURL: sourceURL,
        sourceDuration: sourceDuration,
        sourceCodec: sourceCodec,
        sourceContainer: sourceContainer,
        outputCodec: .hevc,
        outputContainer: .mp4,
        conversionPolicyID: testDerivativePolicyID,
        now: now,
        maximumEntryCount: maximumEntryCount,
        maximumByteCount: maximumByteCount,
        fileManager: fileManager,
        cachesDirectoryURL: cachesDirectoryURL,
        stagingCopy: stagingCopy
    )
}

private final class AV1CacheStoreResultCollector: @unchecked Sendable {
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
