import Foundation
import Testing
@testable import Taption

/// The background recognition scheduler: visible-first ordering, idle-time
/// yielding, file-priority merging, chunk-durable persistence and — the point
/// of persisting partial coverage at all — resume across an interruption or a
/// relaunch without re-transcribing a single covered frame.
@MainActor
struct NLESourceSubtitleRecognitionSchedulerTests {
    private static let sourceKey = "canonical|scheduler.mov|4096|1700000002"
    private static let fps: Double = 30
    private static let mediaFrameCount = 180

    private nonisolated final class ChunkRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var ranges: [Range<Int>] = []

        func append(_ range: Range<Int>) {
            lock.lock()
            ranges.append(range)
            lock.unlock()
        }

        var recognizedRanges: [Range<Int>] {
            lock.lock()
            defer { lock.unlock() }
            return ranges
        }
    }

    private actor AsyncGate {
        private var isOpen = false
        private var continuation: CheckedContinuation<Void, Never>?

        func wait() async {
            guard !isOpen else { return }
            await withCheckedContinuation { continuation in
                self.continuation = continuation
            }
        }

        func open() {
            isOpen = true
            continuation?.resume()
            continuation = nil
        }
    }

    private nonisolated struct CancellationIgnoringRecognizer: NLESourceSubtitleRangeRecognizing {
        let started: AsyncGate
        let release: AsyncGate

        func recognizeEntries(
            sourceKey: String,
            sourceFPS: Double,
            frameRange: Range<Int>
        ) async throws -> [NLESourceSubtitleEntry] {
            await started.open()
            await release.wait()
            return [
                NLESourceSubtitleEntry(
                    startFrame: frameRange.lowerBound,
                    endFrame: min(frameRange.lowerBound + 15, frameRange.upperBound),
                    text: "stale generation",
                    origin: .automaticRecognition
                )
            ]
        }
    }

    private nonisolated struct FakeRecognizer: NLESourceSubtitleRangeRecognizing {
        let recorder: ChunkRecorder
        /// Chunk indexes (1-based call order) that throw `CancellationError`.
        var cancelsOnCallIndex: Int?

        func recognizeEntries(
            sourceKey: String,
            sourceFPS: Double,
            frameRange: Range<Int>
        ) async throws -> [NLESourceSubtitleEntry] {
            recorder.append(frameRange)
            if let cancelsOnCallIndex,
               recorder.recognizedRanges.count >= cancelsOnCallIndex {
                throw CancellationError()
            }
            return [
                NLESourceSubtitleEntry(
                    startFrame: frameRange.lowerBound,
                    endFrame: min(frameRange.lowerBound + 15, frameRange.upperBound),
                    text: "auto \(frameRange.lowerBound)",
                    origin: .automaticRecognition
                )
            ]
        }
    }

    @MainActor
    private final class LogRecorder {
        private(set) var events: [String] = []
        private(set) var completedFields: [String: AutomationLogValue] = [:]

        func append(_ event: String, fields: [String: AutomationLogValue] = [:]) {
            events.append(event)
            if event == "source_subtitle_recognition_completed" {
                completedFields = fields
            }
        }
    }

    private final class RecognitionGenerationState {
        var isCurrent = true
        var persistedDomainCount = 0
    }

    private static func makeProjectURL() throws -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(
                "source-subtitle-scheduler-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("project.fcpxml")
    }

    // MARK: - Planner

    @Test("Every visible chunk is planned before any remainder chunk")
    func plannerOrdersVisibleBeforeRemainder() {
        let jobs = [
            NLESourceSubtitleRecognitionJob(
                sourceKey: "a",
                sourceFPS: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                visibleRanges: [0..<60],
                remainderRanges: [60..<180]
            ),
            NLESourceSubtitleRecognitionJob(
                sourceKey: "b",
                sourceFPS: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                visibleRanges: [30..<60],
                remainderRanges: []
            )
        ]
        let chunks = NLESourceSubtitleRecognitionPlanner.chunks(for: jobs, chunkDuration: 1)
        let passes = chunks.map(\.pass)
        let firstRemainderIndex = passes.firstIndex(of: .remainder) ?? passes.count
        #expect(!passes[..<firstRemainderIndex].contains(.remainder))
        #expect(!passes[firstRemainderIndex...].contains(.visible))
        // 30-frame chunks: visible 60+30 → 3, remainder 120 → 4.
        #expect(passes.filter { $0 == .visible }.count == 3)
        #expect(passes.filter { $0 == .remainder }.count == 4)
        #expect(chunks.allSatisfy { $0.frameRange.count <= 30 })
    }

    // MARK: - Scheduler runs

    @Test("Chunks are recognized visible-first and merged into the store")
    func runRecognizesVisibleFirstAndMerges() async throws {
        let store = NLESourceSubtitleStore()
        let recorder = ChunkRecorder()
        let logs = LogRecorder()
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [120..<180],
            remainderRanges: [0..<120]
        )
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job],
            chunkDuration: 2,
            recognizer: FakeRecognizer(recorder: recorder),
            pacing: .immediate,
            store: store,
            persist: { _, _ in },
            log: { event, fields in logs.append(event, fields: fields) }
        )
        // Visible (60 frames → one 60-frame chunk) precedes remainder chunks.
        #expect(recorder.recognizedRanges.first == 120..<180)
        #expect(summary.completedChunkCount == 3)
        #expect(summary.failedChunkCount == 0)
        #expect(!summary.wasCancelled)
        let domain = try #require(store.domain(for: Self.sourceKey))
        #expect(domain.isFullyRecognized)
        #expect(domain.entries.count == 3)
        #expect(logs.events.contains("source_subtitle_recognition_started"))
        #expect(logs.events.contains("source_subtitle_recognition_progress"))
        #expect(logs.events.contains("source_subtitle_recognition_completed"))
        #expect(logs.completedFields["status"] == .string("ok"))
    }

    @Test("A yielding pacing seam is counted and logged")
    func yieldingPacingIsCountedAndLogged() async {
        let store = NLESourceSubtitleStore()
        let recorder = ChunkRecorder()
        let logs = LogRecorder()
        let yieldedOnce = ChunkRecorder()
        let pacing = NLESourceSubtitleRecognitionPacing { pass in
            guard pass == .remainder, yieldedOnce.recognizedRanges.isEmpty else {
                return false
            }
            yieldedOnce.append(0..<1)
            return true
        }
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [0..<30],
            remainderRanges: [30..<90]
        )
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job],
            chunkDuration: 1,
            recognizer: FakeRecognizer(recorder: recorder),
            pacing: pacing,
            store: store,
            persist: { _, _ in },
            log: { event, _ in logs.append(event) }
        )
        #expect(summary.yieldedChunkCount == 1)
        #expect(logs.events.contains("source_subtitle_recognition_yielded"))
    }

    @Test("A replaced project generation cannot publish after recognition returns")
    func replacedGenerationDoesNotPublishAfterRecognitionReturns() async {
        let store = NLESourceSubtitleStore()
        let started = AsyncGate()
        let release = AsyncGate()
        let generation = RecognitionGenerationState()
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [0..<30],
            remainderRanges: []
        )
        let runTask = Task { @MainActor in
            await NLESourceSubtitleRecognitionScheduler.run(
                jobs: [job],
                chunkDuration: 1,
                recognizer: CancellationIgnoringRecognizer(
                    started: started,
                    release: release
                ),
                pacing: .immediate,
                store: store,
                isCurrent: { generation.isCurrent },
                persist: { _, _ in generation.persistedDomainCount += 1 },
                log: { _, _ in }
            )
        }

        await started.wait()
        generation.isCurrent = false
        runTask.cancel()
        await release.open()
        let summary = await runTask.value

        #expect(summary.wasCancelled)
        #expect(summary.completedChunkCount == 0)
        #expect(generation.persistedDomainCount == 0)
        #expect(store.domain(for: Self.sourceKey) == nil)
    }

    @Test("Coverage already owned by the store — including the imported file's — is never re-transcribed")
    func coveredChunksAreSkipped() async throws {
        let store = NLESourceSubtitleStore()
        let fileDomain = try #require(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [
                    SubtitleSegment(index: 1, start: 1, end: 2, text: "파일 자막")
                ],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        store.promote(fileDomain, for: Self.sourceKey) // covers 30..<60
        let recorder = ChunkRecorder()
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [0..<90],
            remainderRanges: []
        )
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job],
            chunkDuration: 1,
            recognizer: FakeRecognizer(recorder: recorder),
            pacing: .immediate,
            store: store,
            persist: { _, _ in },
            log: { _, _ in }
        )
        #expect(recorder.recognizedRanges == [0..<30, 60..<90])
        #expect(summary.skippedChunkCount == 1)
        // The file caption survives the automatic pass verbatim.
        let domain = try #require(store.domain(for: Self.sourceKey))
        #expect(domain.entries.contains(fileDomain.entries[0]))
    }

    @Test("An interrupted pass persists partial coverage and a relaunch resumes past it")
    func interruptedPassResumesFromPersistedCoverage() async throws {
        let projectURL = try Self.makeProjectURL()

        // First launch: the second chunk cancels mid-pass. The completed first
        // chunk was merged AND persisted (partial coverage on disk).
        let firstStore = NLESourceSubtitleStore()
        let firstRecorder = ChunkRecorder()
        let firstLogs = LogRecorder()
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [0..<Self.mediaFrameCount],
            remainderRanges: []
        )
        let firstSummary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job],
            chunkDuration: 2,
            recognizer: FakeRecognizer(recorder: firstRecorder, cancelsOnCallIndex: 2),
            pacing: .immediate,
            store: firstStore,
            persist: { sourceKey, domain in
                #expect(
                    AISSProjectSourceSubtitleAssetStore.save(
                        domain: domain,
                        sourceKey: sourceKey,
                        projectURL: projectURL
                    )
                )
            },
            log: { event, fields in firstLogs.append(event, fields: fields) }
        )
        #expect(firstSummary.wasCancelled)
        #expect(firstLogs.completedFields["status"] == .string("interrupted_resumable"))
        #expect(firstSummary.completedChunkCount == 1)
        #expect(firstLogs.events.contains("source_subtitle_recognition_interrupted"))

        // "Relaunch": a fresh store hydrates the persisted partial coverage —
        // the same restore the project-open path performs.
        let secondStore = NLESourceSubtitleStore()
        let restoreOutcome = AISSProjectSourceSubtitleAssetStore.restoreDomain(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        guard case .restored(let restoredDomain) = restoreOutcome else {
            Issue.record("expected restored domain, got \(restoreOutcome)")
            return
        }
        secondStore.promote(restoredDomain, for: Self.sourceKey)
        #expect(restoredDomain.recognizedRanges == [0..<60])

        // The relaunch job is rebuilt from what coverage still owes.
        let resumed = try #require(secondStore.domain(for: Self.sourceKey))
        let pendingRanges = NLESourceSubtitleDomain.subtracting(
            [0..<Self.mediaFrameCount],
            resumed.recognizedRanges
        )
        #expect(pendingRanges == [60..<180])
        let secondRecorder = ChunkRecorder()
        let secondSummary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [
                NLESourceSubtitleRecognitionJob(
                    sourceKey: Self.sourceKey,
                    sourceFPS: Self.fps,
                    mediaFrameCount: Self.mediaFrameCount,
                    visibleRanges: pendingRanges,
                    remainderRanges: []
                )
            ],
            chunkDuration: 2,
            recognizer: FakeRecognizer(recorder: secondRecorder),
            pacing: .immediate,
            store: secondStore,
            persist: { sourceKey, domain in
                #expect(
                    AISSProjectSourceSubtitleAssetStore.save(
                        domain: domain,
                        sourceKey: sourceKey,
                        projectURL: projectURL
                    )
                )
            },
            log: { _, _ in }
        )
        // Not one covered frame is re-transcribed.
        #expect(secondRecorder.recognizedRanges == [60..<120, 120..<180])
        #expect(secondSummary.completedChunkCount == 2)
        let finalDomain = try #require(secondStore.domain(for: Self.sourceKey))
        #expect(finalDomain.isFullyRecognized)
        // The first launch's adopted entry survived persistence and resume.
        #expect(finalDomain.entries.contains { $0.startFrame == 0 })
        #expect(finalDomain.entries.count == 3)
    }

    @Test("A failing source is abandoned while its persisted coverage stays intact")
    func failingSourceIsAbandoned() async throws {
        nonisolated struct FailingRecognizer: NLESourceSubtitleRangeRecognizing {
            struct Failure: Error {}
            let recorder: ChunkRecorder

            func recognizeEntries(
                sourceKey: String,
                sourceFPS: Double,
                frameRange: Range<Int>
            ) async throws -> [NLESourceSubtitleEntry] {
                recorder.append(frameRange)
                throw Failure()
            }
        }
        let store = NLESourceSubtitleStore()
        let recorder = ChunkRecorder()
        let logs = LogRecorder()
        let job = NLESourceSubtitleRecognitionJob(
            sourceKey: Self.sourceKey,
            sourceFPS: Self.fps,
            mediaFrameCount: Self.mediaFrameCount,
            visibleRanges: [0..<90],
            remainderRanges: []
        )
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job],
            chunkDuration: 1,
            recognizer: FailingRecognizer(recorder: recorder),
            pacing: .immediate,
            store: store,
            persist: { _, _ in },
            log: { event, fields in logs.append(event, fields: fields) }
        )
        // One failure abandons the source's remaining chunks.
        #expect(recorder.recognizedRanges.count == 1)
        #expect(summary.failedChunkCount == 1)
        #expect(summary.completedChunkCount == 0)
        #expect(logs.completedFields["status"] == .string("failed"))
        #expect(logs.completedFields["failed_chunk_count"] == .int(1))
        #expect(logs.events.contains("source_subtitle_recognition_chunk_failed"))
        #expect(store.domain(for: Self.sourceKey) == nil)
    }

    // MARK: - Open → hydrate round trip

    @Test("A failed source does not stop another source or report overall success")
    func failingSourceContinuesOtherSourceWithPartialFailure() async {
        nonisolated struct MixedRecognizer: NLESourceSubtitleRangeRecognizing {
            struct Failure: Error {}
            func recognizeEntries(sourceKey: String, sourceFPS: Double, frameRange: Range<Int>) async throws -> [NLESourceSubtitleEntry] {
                if sourceKey == "failed-source" { throw Failure() }
                return [NLESourceSubtitleEntry(startFrame: frameRange.lowerBound, endFrame: frameRange.upperBound, text: "preserved", origin: .automaticRecognition)]
            }
        }
        let store = NLESourceSubtitleStore()
        let logs = LogRecorder()
        let jobs = ["failed-source", "working-source"].map {
            NLESourceSubtitleRecognitionJob(sourceKey: $0, sourceFPS: 30, mediaFrameCount: 60, visibleRanges: [0..<60], remainderRanges: [])
        }
        var persistedKeys: [String] = []
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: jobs, chunkDuration: 1, recognizer: MixedRecognizer(), pacing: .immediate, store: store,
            persist: { key, _ in persistedKeys.append(key) },
            log: { event, fields in logs.append(event, fields: fields) }
        )
        #expect(summary.failedChunkCount == 1)
        #expect(summary.completedChunkCount == 2)
        #expect(logs.completedFields["status"] == .string("partial_failure"))
        #expect(persistedKeys == ["working-source", "working-source"])
        #expect(store.domain(for: "failed-source") == nil)
        #expect(store.domain(for: "working-source")?.recognizes(0..<60) == true)
    }

    @Test("No pending work is distinct from successful silent recognition")
    func emptyJobsAndSilentRecognitionHaveDistinctCompletion() async {
        nonisolated struct SilentRecognizer: NLESourceSubtitleRangeRecognizing {
            func recognizeEntries(sourceKey: String, sourceFPS: Double, frameRange: Range<Int>) async throws -> [NLESourceSubtitleEntry] { [] }
        }
        let emptyLogs = LogRecorder()
        let emptyStore = NLESourceSubtitleStore()
        _ = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [], recognizer: SilentRecognizer(), pacing: .immediate, store: emptyStore,
            persist: { _, _ in Issue.record("Empty work must not persist") },
            log: { event, fields in emptyLogs.append(event, fields: fields) }
        )
        #expect(emptyLogs.completedFields["status"] == .string("nothing_pending"))
        let silentLogs = LogRecorder()
        let job = NLESourceSubtitleRecognitionJob(sourceKey: Self.sourceKey, sourceFPS: 30, mediaFrameCount: 30, visibleRanges: [0..<30], remainderRanges: [])
        let summary = await NLESourceSubtitleRecognitionScheduler.run(
            jobs: [job], recognizer: SilentRecognizer(), pacing: .immediate, store: emptyStore,
            persist: { _, _ in }, log: { event, fields in silentLogs.append(event, fields: fields) }
        )
        #expect(summary.completedChunkCount == 1)
        #expect(summary.failedChunkCount == 0)
        #expect(silentLogs.completedFields["status"] == .string("ok"))
        #expect(emptyStore.domain(for: Self.sourceKey)?.recognizes(0..<30) == true)
        #expect(emptyStore.domain(for: Self.sourceKey)?.entries.isEmpty == true)
    }

    @Test("저장 → 재열기: domain and overlay hydrate a fresh store with edits intact")
    func openRestoreRoundTripHydratesStore() async throws {
        let projectURL = try Self.makeProjectURL()
        let rawEntry = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "원본",
            origin: .importedFile
        )
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [rawEntry],
                recognizedRanges: [0..<Self.mediaFrameCount]
            )
        )
        let overlay = NLESourceSubtitleOverlay()
            .applyingEdit(rawEntry.updatingText("수정본"))
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                overlay: overlay,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )

        // Reopen: the same restore + install sequence the project-open wiring
        // performs against a cold store.
        let store = NLESourceSubtitleStore()
        guard case .restored(let restoredDomain) = AISSProjectSourceSubtitleAssetStore.restoreDomain(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        ) else {
            Issue.record("domain restore missed")
            return
        }
        guard case .restored(let restoredOverlay) = AISSProjectSourceSubtitleAssetStore.restoreOverlay(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        ) else {
            Issue.record("overlay restore missed")
            return
        }
        store.promote(restoredDomain, for: Self.sourceKey)
        store.setOverlay(restoredOverlay, for: Self.sourceKey)

        #expect(store.domain(for: Self.sourceKey) == domain)
        #expect(store.overlay(for: Self.sourceKey) == overlay)
        let resolved = store.resolved(for: Self.sourceKey)
        #expect(resolved.count == 1)
        #expect(resolved[0].entry.text == "수정본")
        #expect(resolved[0].provenance == .revised)
    }

    @Test func staleOverlaySaveCannotAcknowledgeANewerEdit() async {
        let store = NLESourceSubtitleStore()
        let entry = NLESourceSubtitleEntry(startFrame: 0, endFrame: 30, text: "A", origin: .importedFile)
        let first = NLESourceSubtitleOverlay().applyingEdit(entry)
        let newer = first.applyingEdit(entry.updatingText("B"))
        let started = AsyncGate()
        let release = AsyncGate()
        store.setOverlay(first, for: Self.sourceKey)
        let save = store.persistOverlay(first, projectPath: "/project", sourceKey: Self.sourceKey) {
            await started.open()
            await release.wait()
            return true
        }
        await started.wait()
        store.setOverlay(newer, for: Self.sourceKey)
        await release.open()
        await save.value
        #expect(store.overlay(for: Self.sourceKey) == newer)
        #expect(!store.isOverlayPersisted(projectPath: "/project", sourceKey: Self.sourceKey))
    }

    @Test func overlayWritesAreOrderedAndEmptyRevisionSurvivesReopen() async throws {
        let projectURL = try Self.makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let store = NLESourceSubtitleStore()
        let entry = NLESourceSubtitleEntry(startFrame: 0, endFrame: 30, text: "A", origin: .importedFile)
        let first = NLESourceSubtitleOverlay().applyingEdit(entry)
        let started = AsyncGate()
        let release = AsyncGate()
        let completions = ChunkRecorder()
        store.setOverlay(first, for: Self.sourceKey)
        let firstSave = store.persistOverlay(first, projectPath: projectURL.path, sourceKey: Self.sourceKey) {
            await started.open()
            await release.wait()
            let saved = AISSProjectSourceSubtitleAssetStore.save(
                overlay: first, sourceKey: Self.sourceKey, projectURL: projectURL
            )
            completions.append(0..<1)
            return saved
        }
        await started.wait()
        store.setOverlay(.empty, for: Self.sourceKey)
        let nextSave = store.persistOverlay(.empty, projectPath: projectURL.path, sourceKey: Self.sourceKey) {
            #expect(completions.recognizedRanges == [0..<1])
            return AISSProjectSourceSubtitleAssetStore.save(
                overlay: .empty, sourceKey: Self.sourceKey, projectURL: projectURL
            )
        }
        await Task.yield()
        await release.open()
        await firstSave.value
        await nextSave.value
        #expect(store.isOverlayPersisted(projectPath: projectURL.path, sourceKey: Self.sourceKey))
        #expect(AISSProjectSourceSubtitleAssetStore.restoreOverlay(
            projectURL: projectURL, sourceKey: Self.sourceKey
        ) == .restored(.empty))
    }

    @Test func oldSessionCannotAcknowledgeAnIdenticalNewSessionOverlay() async {
        let store = NLESourceSubtitleStore()
        let started = AsyncGate()
        let release = AsyncGate()
        store.setOverlay(.empty, for: Self.sourceKey)
        let save = store.persistOverlay(.empty, projectPath: "/project", sourceKey: Self.sourceKey) {
            await started.open()
            await release.wait()
            return true
        }
        await started.wait()
        let queued = store.persistOverlay(.empty, projectPath: "/project", sourceKey: Self.sourceKey) {
            Issue.record("An old-session queued writer must not start")
            return true
        }
        store.removeAll()
        store.setOverlay(.empty, for: Self.sourceKey)
        await release.open()
        await save.value
        await queued.value
        #expect(!store.isOverlayPersisted(projectPath: "/project", sourceKey: Self.sourceKey))
    }

    @Test("An emptied overlay overwrites its persisted asset so cleared edits stay cleared")
    func emptiedOverlayOverwritesPersistedAsset() async throws {
        let projectURL = try Self.makeProjectURL()
        let rawEntry = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "원본",
            origin: .importedFile
        )
        let edited = NLESourceSubtitleOverlay().applyingEdit(rawEntry.updatingText("수정본"))
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                overlay: edited,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        // The user reverts every edit: the EMPTY overlay must land on disk in
        // place of the old asset (the save-path loop persists empty overlays
        // whenever a previous asset exists).
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                overlay: .empty,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let outcome = AISSProjectSourceSubtitleAssetStore.restoreOverlay(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        guard case .restored(let restored) = outcome else {
            Issue.record("expected restored overlay, got \(outcome)")
            return
        }
        #expect(restored.isEmpty)
    }
}
