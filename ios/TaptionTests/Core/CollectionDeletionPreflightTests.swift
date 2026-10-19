import Foundation
import Testing
@testable import Taption

/// DEL019: a group delete preflights every child's source bookmark before it
/// records intent. The preserved-source list must stay identical to the serial
/// per-item path while each distinct bookmark resolves once and concurrently.
struct CollectionDeletionPreflightTests {
    private typealias Reference = BatchCaptionQueueAccessReference

    // MARK: - Fixture

    private struct Fixture {
        let root: URL
        let local: URL
        let folder: URL
        let documents: URL
        var job: BatchCaptionQueueJob
        /// Every user source file: each must survive any deletion unchanged.
        var sourceFiles: [URL] = []
        /// References in the order the serial path visited them.
        var references: [Reference] = []
        var childRoots: [URL] = []
        var nativePackages: [URL] = []
    }

    /// 20 children: 20 distinct clip sources, 5 distinct originals (children
    /// 5..<10) and one shared original reference (children 15..<20), so the
    /// serial path visits 30 references of which 26 are distinct.
    private func makeFixture(children: Int = 20, originals: Bool = true) throws -> Fixture {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("DEL019-" + UUID().uuidString)
        let folder = root.appendingPathComponent("group")
        let media = folder.appendingPathComponent("media")
        try fm.createDirectory(at: media, withIntermediateDirectories: true)
        var fixture = Fixture(root: root, local: root.appendingPathComponent("local"), folder: folder,
            documents: root.appendingPathComponent("Documents"), job: BatchCaptionQueueJob())
        fixture.job.collectionFolder = .init(url: folder)
        let shared = media.appendingPathComponent("shared-original.mov")
        try Data("shared original".utf8).write(to: shared)
        fixture.sourceFiles.append(shared)
        let sharedReference = Reference(url: shared)
        #expect(sharedReference.bookmark != nil)
        for index in 0..<children {
            let clip = media.appendingPathComponent("clip-\(index).mov")
            try Data("clip \(index)".utf8).write(to: clip)
            fixture.sourceFiles.append(clip)
            let source = Reference(url: clip)
            #expect(source.bookmark != nil)
            var item = BatchCaptionQueueItem(source: .file(source), displayName: "Clip \(index).mov")
            fixture.references.append(source)
            if !originals {
            } else if (5..<10).contains(index) {
                let original = media.appendingPathComponent("original-\(index).mov")
                try Data("original \(index)".utf8).write(to: original)
                fixture.sourceFiles.append(original)
                item.originalSource = Reference(url: original)
                fixture.references.append(item.originalSource!)
            } else if index >= 15 {
                item.originalSource = sharedReference
                fixture.references.append(sharedReference)
            }
            item.hasUserEdits = true
            fixture.job.items.append(item)
            let childRoot = folder.appendingPathComponent("children/\(item.id.uuidString)")
            let package = childRoot.appendingPathComponent("edits/project.finalier")
            try FinalierTestSupport.publishProject(at: package, text: "edit \(index)")
            fixture.childRoots.append(childRoot)
            fixture.nativePackages.append(package)
        }
        return fixture
    }

    // MARK: - Resolver seam

    /// Counts resolutions per thread. With one virtual unit per resolution the
    /// longest per-thread chain is the critical path, independent of wall clock.
    private final class ResolveProbe: @unchecked Sendable {
        private let lock = NSLock()
        private var perThread: [UInt32: Int] = [:]
        private var perReference: [String: Int] = [:]
        private var _calls = 0
        var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }
        let delay: TimeInterval

        init(delay: TimeInterval = 0) { self.delay = delay }

        var criticalPath: Int { lock.lock(); defer { lock.unlock() }; return perThread.values.max() ?? 0 }
        func count(of reference: Reference) -> Int { lock.lock(); defer { lock.unlock() }; return perReference[Self.key(reference)] ?? 0 }
        static func key(_ reference: Reference) -> String {
            reference.url.path + "#" + (reference.bookmark?.base64EncodedString() ?? "")
        }
        var threadCount: Int { lock.lock(); defer { lock.unlock() }; return perThread.count }

        func resolver(
            _ map: @escaping @Sendable (Reference) throws -> URL = { try $0.resolve() }
        ) -> @Sendable (Reference) throws -> URL {
            { reference in
                self.lock.lock()
                self._calls += 1
                self.perReference[Self.key(reference), default: 0] += 1
                self.perThread[pthread_mach_thread_np(pthread_self()), default: 0] += 1
                self.lock.unlock()
                if self.delay > 0 { Thread.sleep(forTimeInterval: self.delay) }
                return try map(reference)
            }
        }
    }

    /// Holds resolutions until the test has cancelled the task.
    private final class CancelGate: @unchecked Sendable {
        private let condition = NSCondition()
        private var isOpen = false

        func open() { condition.lock(); isOpen = true; condition.broadcast(); condition.unlock() }
        func waitUntilOpen() {
            condition.lock(); defer { condition.unlock() }
            while !isOpen { _ = condition.wait(until: Date().addingTimeInterval(5)) }
        }
    }

    /// Test-only copy of the serial implementation this change replaced:
    /// one `resolve()` per item reference, in item order. It shares no code
    /// with the subject beyond the public relocation helper.
    private func legacySourceURLs(
        in job: BatchCaptionQueueJob, documents: URL, knownPreviousDocuments: [URL] = [],
        resolve: (Reference) throws -> URL
    ) -> [URL] {
        job.allItems.flatMap { item -> [URL] in
            var references: [Reference] = []
            if case .file(let reference) = item.source { references.append(reference) }
            if let original = item.originalSource { references.append(original) }
            return references.flatMap { reference in
                [reference.url, (try? resolve(reference)) ?? reference.url]
                    .flatMap { [$0, BatchCaptionCollectionStore.currentAppDocumentsURL(for: $0, documents: documents,
                        knownPreviousDocuments: knownPreviousDocuments)] }
            }
        }
    }

    private func canonical(_ url: URL) -> String { BatchCaptionCollectionStore.canonicalFilePath(url) }

    // MARK: - Tests

    @Test func preservedSourcesMatchSerialReferenceAndResolveEachBookmarkOnce() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        #expect(fixture.references.count == 30)

        let serial = ResolveProbe(), concurrent = ResolveProbe()
        let golden = legacySourceURLs(in: fixture.job, documents: fixture.documents, resolve: serial.resolver())
        let result = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: concurrent.resolver())
        #expect(result == golden)
        #expect(golden.count == 4 * 30)
        #expect(serial.calls == 30)
        #expect(concurrent.calls == 26, "one resolution per distinct (url, bookmark)")
        let preserved = Set(result.map(canonical))
        for file in fixture.sourceFiles {
            #expect(preserved.contains(canonical(file)), "\(file.lastPathComponent) must stay protected")
        }

        // Resolution output participates: a bookmark that resolves elsewhere
        // adds that location for both paths, and only an equal redirection
        // keeps them equal (negative control).
        let moved = fixture.root.appendingPathComponent("moved/clip-3.mov")
        let third = fixture.references[3]
        let redirectThird: @Sendable (Reference) throws -> URL = { $0 == third ? moved : try $0.resolve() }
        let redirectedGolden = legacySourceURLs(in: fixture.job, documents: fixture.documents, resolve: redirectThird)
        let redirected = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: redirectThird)
        #expect(redirected == redirectedGolden)
        #expect(redirected.contains(moved))
        #expect(redirected != golden)
        let fourth = fixture.references[4]
        let redirectFourth = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: { $0 == fourth ? moved : try $0.resolve() })
        #expect(redirectFourth != redirectedGolden)

        // A failed resolution falls back to the recorded URL, as before.
        struct Denied: Error {}
        let deniedGolden = legacySourceURLs(in: fixture.job, documents: fixture.documents, resolve: { _ in throw Denied() })
        let denied = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: { _ in throw Denied() })
        #expect(denied == deniedGolden)
        #expect(Set(denied) == Set(fixture.references.map(\.url)))
    }

    @Test(.tags(.timingSensitive)) func twentyDistinctThirtyMillisecondResolvesWaitAtMostCeilNOverWidthInTurn() throws {
        // 20 children, clip sources only: N = 20 distinct references.
        let fixture = try makeFixture(children: 20, originals: false)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        #expect(fixture.references.count == 20)
        let width = BatchCaptionCollectionStore.sourceResolutionWidth
        let bound = (20 + width - 1) / width

        // Lane plan: every distinct index exactly once, no lane longer than the bound.
        let lanes = BatchCaptionCollectionStore.sourceResolutionLanes(count: 20)
        #expect(lanes.flatMap { $0 }.sorted() == Array(0..<20))
        #expect(lanes.map(\.count).max() == bound)
        #expect(BatchCaptionCollectionStore.sourceResolutionLanes(count: 1).map(\.count) == [1])
        #expect(BatchCaptionCollectionStore.sourceResolutionLanes(count: 0).isEmpty)

        let serial = ResolveProbe(delay: 0.030), concurrent = ResolveProbe(delay: 0.030)
        let serialStart = Date()
        let golden = legacySourceURLs(in: fixture.job, documents: fixture.documents, resolve: serial.resolver())
        let serialMilliseconds = Int(Date().timeIntervalSince(serialStart) * 1000)
        let concurrentStart = Date()
        let result = try BatchCaptionCollectionStore.cancellableSourceURLs(in: fixture.job,
            documents: fixture.documents, resolve: concurrent.resolver())
        let concurrentMilliseconds = Int(Date().timeIntervalSince(concurrentStart) * 1000)
        #expect(result == golden)
        #expect(serial.criticalPath == 20)
        #expect(concurrent.calls == 20)
        for reference in fixture.references {
            #expect(concurrent.count(of: reference) == 1, "\(reference.url.lastPathComponent) resolves exactly once")
        }
        // Sequential waits = the longest chain run on one thread. A host with
        // fewer cores than lanes may stack lanes, so the bound scales with it.
        let stacking = (width + min(width, ProcessInfo.processInfo.activeProcessorCount) - 1)
            / min(width, ProcessInfo.processInfo.activeProcessorCount)
        #expect(concurrent.criticalPath <= bound * stacking,
            "chain \(concurrent.criticalPath) on \(concurrent.threadCount) threads, bound \(bound)")
        print("DEL019 preflight N=20 delay_ms=30 sequential_waits serial=\(serial.criticalPath) concurrent=\(concurrent.criticalPath) bound=\(bound) threads=\(concurrent.threadCount) wall_ms serial=\(serialMilliseconds) concurrent=\(concurrentMilliseconds)")
    }

    @Test func cancelledPreflightStopsLanesAndThrowsInsteadOfPartialList() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let probe = ResolveProbe()
        let gate = CancelGate()
        let job = fixture.job, documents = fixture.documents
        let resolver = probe.resolver { reference in
            gate.waitUntilOpen()
            return try reference.resolve()
        }
        let task = Task.detached {
            try BatchCaptionCollectionStore.cancellableSourceURLs(in: job, documents: documents, resolve: resolver)
        }
        for _ in 0..<500 where probe.calls == 0 { try await Task.sleep(nanoseconds: 2_000_000) }
        #expect(probe.calls > 0)
        task.cancel()
        gate.open()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        // Lanes in flight finish their current call; none starts another.
        #expect(probe.calls <= BatchCaptionCollectionStore.sourceResolutionWidth)
        #expect(probe.calls < 26)

        // The store's group delete inherits it: a cancelled request changes nothing.
        let store = BatchCaptionQueueStore(rootURL: fixture.local)
        try await store.save(fixture.job)
        let manifest = fixture.folder.appendingPathComponent("collection.json")
        let expectedID = fixture.job.id
        let delete = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.deleteCollectionProject(at: manifest, expectedID: expectedID, childID: nil)
        }
        await #expect(throws: CancellationError.self) { _ = try await delete.value }
        #expect(FileManager.default.fileExists(atPath: manifest.path))
        for package in fixture.nativePackages { #expect(FileManager.default.fileExists(atPath: package.path)) }
        let groupDeleted = try await store.isCollectionProjectDeleted(for: fixture.job.id)
        #expect(!groupDeleted)
    }

    @Test func relocatedContainerSourcesMatchSerialReferenceAndHoistedProtectedPaths() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        // Recorded under a previous app container; the relocation helper maps
        // each into the current Documents for both implementations.
        let previous = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID().uuidString)/Documents")
        var job = fixture.job
        job.items = job.items.enumerated().map { index, item in
            var item = item
            if index.isMultiple(of: 2) {
                item.source = .file(Reference(url: previous.appendingPathComponent("Imports/clip-\(index).mov")))
            }
            return item
        }
        let golden = legacySourceURLs(in: job, documents: fixture.documents, knownPreviousDocuments: [previous],
            resolve: { try $0.resolve() })
        let result = try BatchCaptionCollectionStore.cancellableSourceURLs(in: job, documents: fixture.documents,
            knownPreviousDocuments: [previous])
        #expect(result == golden)
        #expect(result.contains(fixture.documents.appendingPathComponent("Imports/clip-0.mov")))
        #expect(golden != legacySourceURLs(in: job, documents: fixture.documents, resolve: { try $0.resolve() }),
            "negative control: the previous container must change the list")

        // The group preflight hoists canonicalization: same protected set.
        let hoisted = BatchCaptionCollectionStore.protectedSourcePaths(result)
        #expect(Set(hoisted) == Set(result.map(canonical)))
        #expect(hoisted.count == Set(hoisted).count)
        for root in fixture.childRoots {
            #expect(try BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: root, protectedPaths: hoisted)
                == BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: root, preserving: result))
        }
    }

    @Test func resolvedSourceInsideNativePackageStillBlocksDeletion() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        // The recorded URL is a plain media file; only its bookmark reveals the
        // file now lives inside a native package that the delete would remove.
        let hidden = fixture.nativePackages[3].appendingPathComponent("Media/clip-3.mov")
        try FileManager.default.createDirectory(at: hidden.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("moved original".utf8).write(to: hidden)
        let third = fixture.references[3]
        let resolved = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: { $0 == third ? hidden : try $0.resolve() })
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: fixture.childRoots[3], preserving: resolved)
        }
        // Negative control: without the resolved location the plan would
        // delete the package, so the resolution is what protects the file.
        let recordedOnly = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents,
            resolve: { $0.url })
        #expect(try BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: fixture.childRoots[3], preserving: recordedOnly)
            .map(canonical) == [canonical(fixture.nativePackages[3])])
    }

    @Test func groupDeletionOfTwentyChildrenRemovesOnlyNativeTreesAndKeepsEverySource() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let fm = FileManager.default
        let store = BatchCaptionQueueStore(rootURL: fixture.local)
        try await store.save(fixture.job)
        let manifest = fixture.folder.appendingPathComponent("collection.json")
        #expect(fm.fileExists(atPath: manifest.path))
        let sourceBytes = try fixture.sourceFiles.map { try Data(contentsOf: $0) }

        // The deletion plan never names a source or anything above one.
        let sources = BatchCaptionCollectionStore.sourceURLs(in: fixture.job, documents: fixture.documents)
        let scanStart = Date()
        let plan = try fixture.childRoots.flatMap {
            try BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: $0, preserving: sources)
        }
        let scanMilliseconds = Int(Date().timeIntervalSince(scanStart) * 1000)
        #expect(Set(plan.map(canonical)) == Set(fixture.nativePackages.map(canonical)))
        for file in fixture.sourceFiles.map(canonical) {
            #expect(!plan.map(canonical).contains { file == $0 || file.hasPrefix($0 + "/") })
        }
        print("DEL019 20-child native scan wall_ms=\(scanMilliseconds) planned=\(plan.count)")

        let deleteStart = Date()
        let remaining = try await store.deleteCollectionProject(at: manifest, expectedID: fixture.job.id, childID: nil)
        print("DEL019 20-child group delete wall_ms=\(Int(Date().timeIntervalSince(deleteStart) * 1000))")
        #expect(remaining == nil)
        #expect(try await store.isCollectionProjectDeleted(for: fixture.job.id))
        #expect(try fixture.sourceFiles.map { try Data(contentsOf: $0) } == sourceBytes)
        for package in fixture.nativePackages { #expect(!fm.fileExists(atPath: package.path)) }
        #expect(!fm.fileExists(atPath: manifest.path))
        // The user's folder still holds their media; only empty folders go.
        #expect(fm.fileExists(atPath: fixture.folder.appendingPathComponent("media").path))
    }
}
