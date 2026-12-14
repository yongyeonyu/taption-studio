import CryptoKit
import Foundation
import Testing
@testable import Taption

/// CTR1208A03: Cohere Transcribe as an optional on-device engine. Every test
/// uses stand-ins for the model, the audio and the download: no model file is
/// fetched or loaded here.
@Suite struct CohereTranscribeTests {
    private static func range(_ start: Double, _ end: Double) -> RecognitionTimeRange {
        RecognitionTimeRange(start: start, end: end)
    }

    private static let gibibyte: UInt64 = 1024 * 1024 * 1024

    // MARK: - Stand-ins

    /// Audio of constant level, or silence inside `silentRanges`.
    private struct ToneAudio: CohereTranscribeAudioReading {
        var silentRanges: [RecognitionTimeRange] = []
        var quietMiddle = false

        func samples(in range: RecognitionTimeRange) throws -> [Float] {
            let count = Int((range.duration * 16_000).rounded())
            if silentRanges.contains(where: { $0.start <= range.start && $0.end >= range.end }) {
                return [Float](repeating: 0, count: count)
            }
            var samples = [Float](repeating: 0.2, count: count)
            if quietMiddle, count > 16_000 {
                let middle = count / 2
                for index in (middle - 1_600) ..< (middle + 1_600) { samples[index] = 0.002 }
            }
            return samples
        }
    }

    private final class ScriptedDecoder: CohereTranscribeWindowDecoding, @unchecked Sendable {
        struct Call: Equatable {
            let seconds: Double
            let languageCode: String?
            let antiLoop: Bool
        }

        private let lock = NSLock()
        private var recorded: [Call] = []
        private let respond: @Sendable (Call, Int) throws -> CohereTranscribeWindowResult

        init(_ respond: @escaping @Sendable (Call, Int) throws -> CohereTranscribeWindowResult) {
            self.respond = respond
        }

        var calls: [Call] { lock.withLock { recorded } }

        func decode(
            samples: [Float],
            languageCode: String?,
            antiLoop: Bool
        ) async throws -> CohereTranscribeWindowResult {
            let call = Call(
                seconds: Double(samples.count) / 16_000,
                languageCode: languageCode,
                antiLoop: antiLoop
            )
            let index = lock.withLock { () -> Int in
                recorded.append(call)
                return recorded.count - 1
            }
            return try respond(call, index)
        }
    }

    private static func text(_ value: String) -> CohereTranscribeWindowResult {
        CohereTranscribeWindowResult(text: value, reachedTokenLimit: false)
    }

    // MARK: - Catalog and device gate

    @Test func bothCheckpointsAreOptionalBetaAndCarryNoWordTimestamps() throws {
        #expect(CohereTranscribeEngineCatalog.descriptors.map(\.id) == [.transcribe2Nano, .transcribe2])
        for descriptor in CohereTranscribeEngineCatalog.descriptors {
            #expect(descriptor.isBeta)
            #expect(!descriptor.providesWordTimestamps)
            #expect(descriptor.codeLicense == "Apache-2.0")
            #expect(descriptor.modelLicense == "Apache-2.0")
            #expect(descriptor.packageVersion == "0.18.6")
            #expect(descriptor.hasPinnedArtifactManifest)
        }
    }

    @Test func aFreshInstallHasNoCohereChoiceSoTheDefaultEngineRuns() throws {
        let suite = "CohereTranscribeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CohereTranscribeSelectionStore(defaults: defaults)
        #expect(store.selectedModelID == nil)

        store.selectedModelID = .transcribe2Nano
        let reopened = CohereTranscribeSelectionStore(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.selectedModelID == .transcribe2Nano)

        reopened.selectedModelID = nil
        #expect(store.selectedModelID == nil)

        defaults.set("some_removed_model", forKey: CohereTranscribeSelectionStore.selectedModelKey)
        #expect(store.selectedModelID == nil)
    }

    @Test func pinnedManifestsAreIntactAndAnEditedPinFailsClosed() throws {
        for id in CohereTranscribeModelID.allCases {
            let manifest = try #require(CohereTranscribeArtifacts.manifest(for: id))
            let descriptor = try #require(CohereTranscribeEngineCatalog.descriptor(for: id))
            #expect(manifest.entries.count == 11)
            #expect(manifest.entriesAreWellFormed)
            #expect(manifest.manifestDigestIsIntact)
            #expect(manifest.totalByteCount == descriptor.expectedByteCount)
            #expect(manifest.revision.count == 40)
            #expect(manifest.revision != "main")

            var entries = manifest.entries
            entries[0] = SpeakerDiarizationEngineArtifactEntry(
                entries[0].relativePath, entries[0].byteCount + 1, entries[0].sha256
            )
            let edited = SpeakerDiarizationEngineArtifactManifest(
                repository: manifest.repository,
                revision: manifest.revision,
                modelSubdirectory: manifest.modelSubdirectory,
                entries: entries,
                manifestDigest: manifest.manifestDigest
            )
            #expect(!edited.manifestDigestIsIntact)
        }
    }

    @Test func downloadURLsArePinnedToTheRevisionAndThePrecisionFolder() throws {
        let nano = try #require(CohereTranscribeArtifacts.manifest(for: .transcribe2Nano))
        let vocabulary = try #require(nano.entries.first { $0.relativePath == "vocab.json" })
        let url = try #require(CohereTranscribeModelInstaller.downloadURL(for: vocabulary, in: nano))
        #expect(url.absoluteString == "https://huggingface.co/FluidInference/cohere-transcribe-2.0-nano-coreml"
            + "/resolve/e662d2c9cf781c4a6303f023d99999e8acfcbe87/q8/vocab.json")

        let full = try #require(CohereTranscribeArtifacts.manifest(for: .transcribe2))
        let encoder = try #require(full.entries.first { $0.relativePath.hasSuffix("cohere_encoder.mlmodelc/weights/weight.bin") })
        let fullURL = try #require(CohereTranscribeModelInstaller.downloadURL(for: encoder, in: full))
        #expect(fullURL.absoluteString.contains("/resolve/3e9a4f2e3a86282173b26554533434beae79d29e/f16/"))
        #expect(!fullURL.absoluteString.contains("/main/"))
    }

    @Test func theLargeCheckpointIsOfferedOnEightGigabyteM1DevicesAndRefusedOnSixGigabyteOnes() throws {
        let nano = try #require(CohereTranscribeEngineCatalog.descriptor(for: .transcribe2Nano))
        let full = try #require(CohereTranscribeEngineCatalog.descriptor(for: .transcribe2))
        // Devices report a little under their nominal size: an 8 GB M1 iPad
        // about 7.5 GiB, a 6 GB device about 5.6 GiB.
        let sixAsReported = 5 * Self.gibibyte + 600 * 1024 * 1024
        let eightAsReported = 7 * Self.gibibyte + 500 * 1024 * 1024
        let sixteen = 16 * Self.gibibyte

        #expect(CohereTranscribeDevicePolicy.availability(
            for: nano, osMajorVersion: 18, physicalMemoryBytes: sixAsReported
        ) == .available)
        #expect(CohereTranscribeDevicePolicy.availability(
            for: full, osMajorVersion: 26, physicalMemoryBytes: sixAsReported
        ) == .insufficientMemory(nominalGigabytes: 8))
        #expect(CohereTranscribeDevicePolicy.availability(
            for: full, osMajorVersion: 26, physicalMemoryBytes: eightAsReported
        ) == .available)
        #expect(CohereTranscribeDevicePolicy.availability(
            for: full, osMajorVersion: 26, physicalMemoryBytes: sixteen
        ) == .available)
        #expect(CohereTranscribeDevicePolicy.availability(
            for: nano, osMajorVersion: 17, physicalMemoryBytes: sixteen
        ) == .requiresNewerOS(minimumMajorVersion: 18))

        // A refused device cannot start even with the files installed.
        #expect(CohereTranscribeStartPolicy.readiness(
            for: full,
            availability: .insufficientMemory(nominalGigabytes: 8),
            installState: .installed
        ) == .unavailable(.insufficientMemory(nominalGigabytes: 8)))
        #expect(CohereTranscribeStartPolicy.readiness(
            for: full, availability: .available, installState: .installed
        ).canStart)
        #expect(CohereTranscribeStartPolicy.readiness(
            for: nano, availability: .available, installState: .missing
        ) == .needsDownload)
    }

    @Test func storagePreflightUsesEachCheckpointsOwnSize() {
        let headroom = CohereTranscribeStartPolicy.downloadFreeSpaceHeadroomBytes
        let nanoBytes: Int64 = 529_794_507
        let fullBytes: Int64 = 4_255_175_806

        #expect(CohereTranscribeStartPolicy.downloadSpaceShortfallBytes(
            for: .transcribe2Nano, availableByteCount: nanoBytes + headroom
        ) == nil)
        #expect(CohereTranscribeStartPolicy.downloadSpaceShortfallBytes(
            for: .transcribe2Nano, availableByteCount: nanoBytes + headroom - 1
        ) == 1)
        // Room for Nano is not room for 2.0.
        #expect(CohereTranscribeStartPolicy.downloadSpaceShortfallBytes(
            for: .transcribe2, availableByteCount: nanoBytes + headroom
        ) == fullBytes - nanoBytes)
        // An unknown free-space sample does not block the download.
        #expect(CohereTranscribeStartPolicy.downloadSpaceShortfallBytes(
            for: .transcribe2, availableByteCount: nil
        ) == nil)
    }

    // MARK: - Installer

    @Test func theInstallerRefusesFilesThatDoNotMatchThePinsAndLeavesNothingBehind() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereTranscribeTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let fetched = FetchLog()

        // Each "download" is a small file of the wrong size and content.
        await #expect(throws: CohereTranscribeModelInstaller.InstallError.self) {
            _ = try await CohereTranscribeModelInstaller.download(
                .transcribe2Nano,
                baseURL: base,
                availableByteCount: .some(.some(Int64.max)),
                fetch: { url, onBytes in
                    fetched.record(url)
                    let file = FileManager.default.temporaryDirectory
                        .appendingPathComponent("cohere-fixture-\(UUID().uuidString)")
                    try Data("not the pinned file".utf8).write(to: file)
                    onBytes(19)
                    return file
                }
            )
        }
        #expect(fetched.urls.count == 11)
        #expect(fetched.urls.allSatisfy {
            $0.absoluteString.contains("/resolve/e662d2c9cf781c4a6303f023d99999e8acfcbe87/q8/")
        })
        #expect(CohereTranscribeModelInstaller.installState(for: .transcribe2Nano, baseURL: base) == .missing)
        #expect(CohereTranscribeModelInstaller.verifiedArtifactDirectory(for: .transcribe2Nano, baseURL: base) == nil)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        #expect(leftovers.isEmpty)
    }

    @Test func theInstallerStopsBeforeTheFirstByteWhenSpaceIsShort() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereTranscribeTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let fetched = FetchLog()
        do {
            _ = try await CohereTranscribeModelInstaller.download(
                .transcribe2,
                baseURL: base,
                availableByteCount: .some(.some(1_000_000_000)),
                fetch: { url, _ in
                    fetched.record(url)
                    throw URLError(.badServerResponse)
                }
            )
            Issue.record("the download must not start")
        } catch let error as CohereTranscribeModelInstaller.InstallError {
            guard case let .insufficientSpace(shortfall) = error else {
                Issue.record("unexpected error \(error)")
                return
            }
            #expect(shortfall == 4_255_175_806 + 256 * 1024 * 1024 - 1_000_000_000)
            #expect(error.errorDescription == AppUIStrings.cohereDownloadSpaceMessage)
        }
        #expect(fetched.urls.isEmpty)
    }

    @Test func aFailedFetchIsReportedAsADownloadFailureAndACancelAsCancelled() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereTranscribeTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }

        func outcome(_ thrown: @escaping @Sendable () -> Error) async -> CohereTranscribeModelInstaller.InstallError? {
            do {
                _ = try await CohereTranscribeModelInstaller.download(
                    .transcribe2Nano,
                    baseURL: base,
                    availableByteCount: .some(.some(Int64.max)),
                    fetch: { _, _ in throw thrown() }
                )
                return nil
            } catch {
                return error as? CohereTranscribeModelInstaller.InstallError
            }
        }
        let failed = await outcome { URLError(.notConnectedToInternet) }
        if case .downloadFailed = failed {} else { Issue.record("expected downloadFailed, got \(String(describing: failed))") }
        let urlCancelled = await outcome { URLError(.cancelled) }
        let taskCancelled = await outcome { CancellationError() }
        #expect(urlCancelled == .cancelled)
        #expect(taskCancelled == .cancelled)
    }

    /// The settings screen starts the download from a main-actor task. The
    /// fetch, the multi-GB verification and the moves must still run off the
    /// main thread; `onProgress` is called inline by the installer, so the
    /// thread it reports is the installer's own.
    @MainActor
    @Test func theInstallerRunsOffTheMainThreadWhenStartedFromTheMainActor() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereTranscribeTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let threads = ThreadLog()
        await #expect(throws: CohereTranscribeModelInstaller.InstallError.self) {
            _ = try await CohereTranscribeModelInstaller.download(
                .transcribe2Nano,
                baseURL: base,
                availableByteCount: .some(.some(Int64.max)),
                fetch: { _, _ in
                    let file = FileManager.default.temporaryDirectory
                        .appendingPathComponent("cohere-fixture-\(UUID().uuidString)")
                    try Data("not the pinned file".utf8).write(to: file)
                    return file
                },
                onProgress: { _ in threads.record(Thread.isMainThread) }
            )
        }
        #expect(!threads.values.isEmpty)
        #expect(threads.values.allSatisfy { !$0 })
    }

    private final class ThreadLog: @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [Bool] = []
        var values: [Bool] { lock.withLock { recorded } }
        func record(_ isMain: Bool) { lock.withLock { recorded.append(isMain) } }
    }

    private final class FetchLog: @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [URL] = []
        var urls: [URL] { lock.withLock { recorded } }
        func record(_ url: URL) { lock.withLock { recorded.append(url) } }
    }

    // MARK: - Decode plan

    @Test func speechSectionsBecomeUnitsWithoutInventingTime() {
        let plan = CohereTranscribeDecodePlanner.plan(
            speechRanges: [
                Self.range(1, 3), Self.range(3.2, 6), Self.range(8, 8.05),
                Self.range(10, 20), Self.range(20.2, 45), Self.range(50, 130)
            ],
            duration: 120
        )
        // Close sections join, a blip is dropped, a join that would exceed
        // 30 s is not made, and nothing runs past the media.
        #expect(plan.units.map(\.range) == [
            Self.range(1, 6), Self.range(10, 20), Self.range(20.2, 45), Self.range(50, 120)
        ])
        #expect(plan.droppedShortRangeCount == 1)
        #expect(plan.units.map(\.isLong) == [false, false, false, true])
    }

    @Test func aLongSectionUsesThirtyFiveSecondWindowsWithFiveSecondOverlap() throws {
        let unit = try #require(CohereTranscribeDecodePlanner.plan(
            speechRanges: [Self.range(50, 120)], duration: 120
        ).units.first)
        let windows = CohereTranscribeDecodePlanner.windows(for: unit)
        #expect(windows == [Self.range(50, 85), Self.range(80, 115), Self.range(110, 120)])
        #expect(windows.allSatisfy { $0.duration <= 35 })
        let owned = CohereTranscribeDecodePlanner.ownedRanges(for: windows, in: unit)
        #expect(owned == [Self.range(50, 82.5), Self.range(82.5, 112.5), Self.range(112.5, 120)])

        let short = CohereTranscribeDecodeUnit(range: Self.range(4, 30))
        #expect(CohereTranscribeDecodePlanner.windows(for: short) == [Self.range(4, 30)])
    }

    // MARK: - Seam and repetition

    @Test func overlappingWindowTextsJoinAtTheSharedRun() {
        let english = CohereTranscribeTextStitcher.stitch([
            "we went to the market and bought some fresh apples for the pie",
            "bought some fresh apples for the pie and then we went home early"
        ])
        #expect(english.text == "we went to the market and bought some fresh apples for the pie and then we went home early")
        #expect(english.unmatchedSeamCount == 0)

        let korean = CohereTranscribeTextStitcher.stitch([
            "오늘은 날씨가 좋아서 공원에 갔습니다 그리고 친구를 만났습니다",
            "공원에 갔습니다 그리고 친구를 만났습니다 같이 점심을 먹었습니다"
        ])
        #expect(korean.text == "오늘은 날씨가 좋아서 공원에 갔습니다 그리고 친구를 만났습니다 같이 점심을 먹었습니다")

        let japanese = CohereTranscribeTextStitcher.stitch([
            "今日は天気がいいので公園に行きました",
            "いいので公園に行きましたそしてアイスを食べました"
        ])
        #expect(japanese.text == "今日は天気がいいので公園に行きましたそしてアイスを食べました")
    }

    /// Measured on the real model (CTR1208A03): a window whose audio stops
    /// inside a sentence ends its text with a full stop the speaker never
    /// made. The later window heard the rest, so its copy of the word wins.
    @Test func aSentenceCutByTheWindowEdgeKeepsNoFullStopAtTheSeam() {
        let english = CohereTranscribeTextStitcher.stitch([
            "A long lecture means hundreds of subtitle lines. Every line snaps to an exact frame so.",
            "Of subtitle lines. Every line snaps to an exact frame so nothing drifts. Split, merge, and trim."
        ])
        #expect(english.text
            == "A long lecture means hundreds of subtitle lines. Every line snaps to an exact frame so nothing drifts. Split, merge, and trim.")
        #expect(english.unmatchedSeamCount == 0)

        let korean = CohereTranscribeTextStitcher.stitch([
            "강의가 길면 자막이 수백 줄이 됩니다. 모든 줄이 정확한 프레임에.",
            "길면 자막이 수백 줄이 됩니다. 모든 줄이 정확한 프레임에 맞아서 싱크가 밀리지 않아요."
        ])
        #expect(korean.text == "강의가 길면 자막이 수백 줄이 됩니다. 모든 줄이 정확한 프레임에 맞아서 싱크가 밀리지 않아요.")

        // A sentence that really ends at the seam stays whole in the earlier window.
        let whole = CohereTranscribeTextStitcher.stitch([
            "Everything stays on your device. Export a project for your video editor.",
            "Export a project for your video editor. Finally, edit and finish."
        ])
        #expect(whole.pieces == [
            "Everything stays on your device. Export a project for your video editor.",
            "Finally, edit and finish."
        ])
    }

    @Test func aSeamWithNoSharedRunKeepsBothTextsAndIsCounted() {
        let result = CohereTranscribeTextStitcher.stitch([
            "completely different words here",
            "nothing shared at all in this one"
        ])
        // Nothing is dropped on a guess.
        #expect(result.pieces == ["completely different words here", "nothing shared at all in this one"])
        #expect(result.unmatchedSeamCount == 1)
    }

    @Test func aRepetitionLoopIsCollapsedAndOrdinaryRepeatsAreKept() {
        let loop = CohereTranscribeRepetitionGuard.collapse(
            "thank you thank you thank you thank you thank you thank you thank you thank you"
        )
        #expect(loop.text == "thank you")
        #expect(loop.collapsedRepeatCount == 7)
        #expect(loop.isDegenerate)

        let korean = CohereTranscribeRepetitionGuard.collapse(
            Array(repeating: "네", count: 14).joined(separator: " ")
        )
        #expect(korean.text == "네")
        #expect(korean.isDegenerate)

        let japanese = CohereTranscribeRepetitionGuard.collapse(
            String(repeating: "ありがとう", count: 6)
        )
        #expect(japanese.text == "ありがとう")
        #expect(japanese.isDegenerate)

        for ordinary in ["I think that that is fine", "no no no, I said no", "ha ha ha",
                         "the cat sat on the mat and the dog sat on the rug"] {
            let kept = CohereTranscribeRepetitionGuard.collapse(ordinary)
            #expect(kept.text == ordinary)
            #expect(kept.collapsedRepeatCount == 0)
            #expect(!kept.isDegenerate)
        }
    }

    // MARK: - Subtitle times

    @Test func subtitleTimesAreTheSpeechSectionEdgesAndInnerEdgesAreMarkedEstimated() {
        let one = CohereTranscribeChunkMapper.chunks(text: "  just one line  ", range: Self.range(2, 4))
        #expect(one == [CohereTranscribeChunk(
            startTime: 2, endTime: 4, text: "just one line",
            startIsEstimated: false, endIsEstimated: false
        )])

        let two = CohereTranscribeChunkMapper.chunks(
            text: "Hello there. How are you doing today my friend?", range: Self.range(10, 16)
        )
        #expect(two.map(\.text) == ["Hello there.", "How are you doing today my friend?"])
        #expect(two.first?.startTime == 10)
        #expect(two.last?.endTime == 16)
        #expect(two.first?.endTime == two.last?.startTime)
        #expect(two.map(\.startIsEstimated) == [false, true])
        #expect(two.map(\.endIsEstimated) == [true, false])

        // Too short to place a sentence edge: one subtitle, both edges real.
        let short = CohereTranscribeChunkMapper.chunks(text: "Yes. No. Maybe so.", range: Self.range(0, 1.2))
        #expect(short.count == 1)
        #expect(short.first?.startIsEstimated == false)
        #expect(short.first?.endIsEstimated == false)

        #expect(CohereTranscribeChunkMapper.chunks(text: "   ", range: Self.range(2, 4)).isEmpty)
        #expect(CohereTranscribeChunkMapper.sentences(in: "It costs 3.5 dollars! 좋아요. 그렇죠?")
            == ["It costs 3.5 dollars!", "좋아요.", "그렇죠?"])
    }

    // MARK: - Run

    @Test func aRunDecodesEachSpeechSectionOnceAndKeepsItsEdges() async throws {
        let decoder = ScriptedDecoder { _, index in Self.text("line \(index)") }
        let progress = ProgressLog()
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(),
            speechRanges: [Self.range(1, 4), Self.range(9, 15)],
            duration: 20,
            languageCode: "ko",
            decoder: decoder,
            onProgress: { progress.record($0) }
        )
        #expect(output.chunks.map(\.text) == ["line 0", "line 1"])
        #expect(output.chunks.map(\.startTime) == [1, 9])
        #expect(output.chunks.map(\.endTime) == [4, 15])
        #expect(output.chunks.allSatisfy { !$0.startIsEstimated && !$0.endIsEstimated })
        #expect(decoder.calls.count == 2)
        #expect(decoder.calls.allSatisfy { $0.languageCode == "ko" && !$0.antiLoop })
        // The model hears a little padding; the subtitle does not move.
        #expect(decoder.calls.allSatisfy { $0.seconds <= 35 })
        #expect(abs(decoder.calls[0].seconds - 3.24) < 0.001)
        #expect(output.diagnostics.unitCount == 2)
        #expect(output.diagnostics.windowCount == 2)
        #expect(output.diagnostics.estimatedEdgeCount == 0)
        #expect(output.diagnostics.automationFields["word_timestamps_supported"] == .bool(false))
        #expect(progress.values.last == 1)
        #expect(progress.values == progress.values.sorted())
    }

    @Test func aSilentSectionNeverReachesTheModel() async throws {
        let decoder = ScriptedDecoder { _, _ in Self.text("spoken") }
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(silentRanges: [Self.range(0, 5)]),
            speechRanges: [Self.range(1, 4), Self.range(9, 15)],
            duration: 20,
            languageCode: nil,
            decoder: decoder
        )
        #expect(decoder.calls.count == 1)
        #expect(decoder.calls.first?.languageCode == nil)
        #expect(output.chunks.map(\.startTime) == [9])
        #expect(output.diagnostics.silentWindowCount == 1)
        #expect(output.diagnostics.emptyUnitCount == 1)
    }

    @Test func aLoopingWindowIsDecodedAgainWithTheAntiLoopSettings() async throws {
        let loop = Array(repeating: "thank you", count: 12).joined(separator: " ")
        let decoder = ScriptedDecoder { call, _ in
            call.antiLoop ? Self.text("thank you for coming") : Self.text(loop)
        }
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(),
            speechRanges: [Self.range(0, 8)],
            duration: 8,
            languageCode: "en",
            decoder: decoder
        )
        #expect(decoder.calls.map(\.antiLoop) == [false, true])
        #expect(output.chunks.map(\.text) == ["thank you for coming"])
        #expect(output.diagnostics.retriedWindowCount == 1)
        #expect(output.diagnostics.tokenLimitWindowCount == 0)
    }

    @Test func aWindowThatRunsOutOfTokensIsCutAtItsQuietestPoint() async throws {
        let decoder = ScriptedDecoder { call, index in
            if call.seconds > 15 {
                return CohereTranscribeWindowResult(text: "cut short", reachedTokenLimit: true)
            }
            return Self.text(index == 2 ? "first half" : "second half")
        }
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(quietMiddle: true),
            speechRanges: [Self.range(0, 20)],
            duration: 20,
            languageCode: "en",
            decoder: decoder
        )
        #expect(decoder.calls.count == 4)
        #expect(decoder.calls.map(\.antiLoop) == [false, true, true, true])
        #expect(output.chunks.map(\.text) == ["first half", "second half"])
        #expect(output.chunks.first?.startTime == 0)
        #expect(output.chunks.last?.endTime == 20)
        let split = try #require(output.chunks.first?.endTime)
        #expect(abs(split - 10) < 0.3)
        #expect(output.chunks.last?.startTime == split)
        #expect(output.diagnostics.splitWindowCount == 1)
        #expect(output.diagnostics.tokenLimitWindowCount == 0)
    }

    @Test func aShortWindowThatStillRunsOutOfTokensIsReportedNotHidden() async throws {
        let decoder = ScriptedDecoder { _, _ in
            CohereTranscribeWindowResult(text: "only the beginning", reachedTokenLimit: true)
        }
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(),
            speechRanges: [Self.range(0, 6)],
            duration: 6,
            languageCode: "en",
            decoder: decoder
        )
        #expect(output.chunks.map(\.text) == ["only the beginning"])
        #expect(output.diagnostics.tokenLimitWindowCount == 1)
        #expect(output.diagnostics.automationFields["cohere_token_limit_window_count"] == .int(1))
    }

    @Test func aLongSectionIsStitchedFromOverlappingWindows() async throws {
        let texts = [
            "we went to the market and bought some fresh apples for the pie",
            "bought some fresh apples for the pie and then we went home early"
        ]
        let decoder = ScriptedDecoder { _, index in Self.text(texts[index]) }
        let output = try await CohereTranscribeRecognitionRuntime.transcribe(
            audio: ToneAudio(),
            speechRanges: [Self.range(0, 60)],
            duration: 60,
            languageCode: "en",
            decoder: decoder
        )
        #expect(decoder.calls.count == 2)
        #expect(decoder.calls.allSatisfy { $0.seconds <= 35.001 })
        #expect(output.chunks.map(\.text).joined(separator: " ")
            == "we went to the market and bought some fresh apples for the pie and then we went home early")
        #expect(output.chunks.first?.startTime == 0)
        #expect(output.chunks.last?.endTime == 60)
        // The seam between the windows is an estimate and is recorded as one.
        #expect(output.diagnostics.longUnitCount == 1)
        #expect(output.diagnostics.estimatedEdgeCount == 2)
        #expect(output.diagnostics.unmatchedSeamCount == 0)
    }

    @Test func aModelErrorEndsTheRunSoTheDefaultEngineCanTakeOver() async throws {
        let decoder = ScriptedDecoder { _, _ in throw CohereTranscribeRecognitionError.decodeFailed }
        await #expect(throws: CohereTranscribeRecognitionError.decodeFailed) {
            _ = try await CohereTranscribeRecognitionRuntime.transcribe(
                audio: ToneAudio(),
                speechRanges: [Self.range(0, 6)],
                duration: 6,
                languageCode: "en",
                decoder: decoder
            )
        }
    }

    private final class ProgressLog: @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [Double] = []
        var values: [Double] { lock.withLock { recorded } }
        func record(_ value: Double) { lock.withLock { recorded.append(value) } }
    }

    // MARK: - Fallback and language

    @Test func everyFailureFallsBackToTheDefaultEngineWithOneLineAndAStopDoesNot() {
        let expected: [(CohereTranscribeRecognitionError, String, String)] = [
            (.modelNotInstalled, AppUIStrings.cohereFallbackModelMissing, "model_not_installed"),
            (.modelVerificationFailed, AppUIStrings.cohereFallbackModelMissing, "model_verification_failed"),
            (.deviceNotSupported, AppUIStrings.cohereFallbackDeviceNotSupported, "device_not_supported"),
            (.speechSectionsUnavailable, AppUIStrings.cohereFallbackNoSpeechSections, "speech_sections_unavailable"),
            (.modelLoadFailed, AppUIStrings.cohereFallbackRunFailed, "model_load_failed"),
            (.decodeFailed, AppUIStrings.cohereFallbackRunFailed, "decode_failed")
        ]
        for (error, notice, reason) in expected {
            #expect(CohereTranscribeFallbackPolicy.decision(for: error)
                == .runDefaultEngine(notice: notice, reason: reason))
        }
        #expect(CohereTranscribeFallbackPolicy.decision(for: URLError(.unknown))
            == .runDefaultEngine(notice: AppUIStrings.cohereFallbackRunFailed, reason: "decode_failed"))
        #expect(CohereTranscribeFallbackPolicy.decision(for: CancellationError()) == .stop)
    }

    @Test func onlyAPinnedSupportedLanguageIsHandedToTheModel() {
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: "ko-KR") == "ko")
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: "en_US") == "en")
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: "ja") == "ja")
        // Not a trained language, or no pin: the model detects it.
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: "th-TH") == nil)
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: nil) == nil)
        #expect(CohereTranscribeRecognitionRuntime.languageCode(forLocaleIdentifier: "") == nil)
    }

    // MARK: - Run gate

    @MainActor
    private static func gate(
        selected: CohereTranscribeModelID?,
        installed: Set<CohereTranscribeModelID>,
        memoryIsEnough: Bool = true,
        filesVerify: Bool = false
    ) throws -> (gate: CohereTranscribeRunGate, base: URL, suite: String) {
        let suite = "CohereTranscribeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let store = CohereTranscribeSelectionStore(defaults: defaults)
        store.selectedModelID = selected
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereTranscribeTests-\(UUID().uuidString)", isDirectory: true)
        let gate = CohereTranscribeRunGate(
            selection: store,
            availability: { _ in memoryIsEnough ? .available : .insufficientMemory(nominalGigabytes: 12) },
            installState: { installed.contains($0) ? .installed : .missing },
            verifiedDirectory: { filesVerify && installed.contains($0) ? base : nil },
            loadDecoder: { _, _ in throw CohereTranscribeRecognitionError.modelLoadFailed }
        )
        return (gate, base, suite)
    }

    private static func cleanUp(_ base: URL, _ suite: String) {
        try? FileManager.default.removeItem(at: base)
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    @MainActor
    @Test func aRunIsArmedOnlyWhenAModelIsChosenInstalledAndAllowedOnTheDevice() throws {
        let generation = UUID()

        let off = try Self.gate(selected: nil, installed: [.transcribe2Nano])
        defer { Self.cleanUp(off.base, off.suite) }
        off.gate.arm(restart: {})
        off.gate.bindArmedRun(toGeneration: generation)
        #expect(off.gate.consumeArmedRun(currentGeneration: generation) == nil)

        let missing = try Self.gate(selected: .transcribe2Nano, installed: [])
        defer { Self.cleanUp(missing.base, missing.suite) }
        #expect(missing.gate.readiness(for: .transcribe2Nano) == .needsDownload)
        missing.gate.arm(restart: {})
        missing.gate.bindArmedRun(toGeneration: generation)
        #expect(missing.gate.consumeArmedRun(currentGeneration: generation) == nil)

        let refused = try Self.gate(selected: .transcribe2Nano, installed: [.transcribe2Nano], memoryIsEnough: false)
        defer { Self.cleanUp(refused.base, refused.suite) }
        refused.gate.arm(restart: {})
        refused.gate.bindArmedRun(toGeneration: generation)
        #expect(refused.gate.consumeArmedRun(currentGeneration: generation) == nil)

        let ready = try Self.gate(selected: .transcribe2Nano, installed: [.transcribe2Nano])
        defer { Self.cleanUp(ready.base, ready.suite) }
        #expect(ready.gate.startableModelID() == .transcribe2Nano)
        ready.gate.arm(restart: {})
        ready.gate.bindArmedRun(toGeneration: generation)
        // A different run (a queue run, a later run) never gets it.
        #expect(ready.gate.consumeArmedRun(currentGeneration: UUID()) == nil)
        #expect(ready.gate.consumeArmedRun(currentGeneration: generation) == nil)

        ready.gate.arm(restart: {})
        ready.gate.bindArmedRun(toGeneration: generation)
        let run = try #require(ready.gate.consumeArmedRun(currentGeneration: generation))
        #expect(run.modelID == .transcribe2Nano)
        // Armed for one run only.
        #expect(ready.gate.consumeArmedRun(currentGeneration: generation) == nil)
    }

    /// The Auto Caption stage asks this before it insists on the default
    /// engine's model: only the run Cohere is armed for may skip that check.
    @MainActor
    @Test func onlyTheRunCohereIsArmedForMayStartWithoutTheDefaultModel() throws {
        let generation = UUID()

        let missing = try Self.gate(selected: .transcribe2Nano, installed: [])
        defer { Self.cleanUp(missing.base, missing.suite) }
        missing.gate.arm(restart: {})
        missing.gate.bindArmedRun(toGeneration: generation)
        #expect(!missing.gate.hasArmedRun(forGeneration: generation))

        let ready = try Self.gate(selected: .transcribe2Nano, installed: [.transcribe2Nano])
        defer { Self.cleanUp(ready.base, ready.suite) }
        ready.gate.arm(restart: {})
        // Armed but not yet bound to a run: nothing may skip the check.
        #expect(!ready.gate.hasArmedRun(forGeneration: generation))
        #expect(!ready.gate.hasArmedRun(forGeneration: nil))
        ready.gate.bindArmedRun(toGeneration: generation)
        #expect(ready.gate.hasArmedRun(forGeneration: generation))
        #expect(!ready.gate.hasArmedRun(forGeneration: UUID()))
        // Asking does not use the run up.
        #expect(ready.gate.hasArmedRun(forGeneration: generation))
        _ = ready.gate.consumeArmedRun(currentGeneration: generation)
        #expect(!ready.gate.hasArmedRun(forGeneration: generation))

        // The fallback run after a failed Cohere run is a default-engine run.
        ready.gate.skipNextRun()
        ready.gate.arm(restart: {})
        ready.gate.bindArmedRun(toGeneration: generation)
        #expect(!ready.gate.hasArmedRun(forGeneration: generation))
    }

    @MainActor
    @Test func theFallbackRunIsNotArmedAgainSoItUsesTheDefaultEngine() throws {
        let generation = UUID()
        let ready = try Self.gate(selected: .transcribe2Nano, installed: [.transcribe2Nano])
        defer { Self.cleanUp(ready.base, ready.suite) }

        ready.gate.skipNextRun()
        ready.gate.arm(restart: {})
        ready.gate.bindArmedRun(toGeneration: generation)
        #expect(ready.gate.consumeArmedRun(currentGeneration: generation) == nil)

        // Only that one run is skipped; the choice itself is untouched.
        ready.gate.arm(restart: {})
        ready.gate.bindArmedRun(toGeneration: generation)
        #expect(ready.gate.consumeArmedRun(currentGeneration: generation) != nil)
        #expect(ready.gate.selection.selectedModelID == .transcribe2Nano)
    }

    @MainActor
    @Test func aRunRefusesFilesThatFailVerificationAndRefusesToInventSpeechSections() async throws {
        let ready = try Self.gate(selected: .transcribe2Nano, installed: [.transcribe2Nano])
        defer { Self.cleanUp(ready.base, ready.suite) }
        let run = CohereTranscribeArmedRun(modelID: .transcribe2Nano, restart: {})
        let audio = ready.base.appendingPathComponent("audio.wav")

        await #expect(throws: CohereTranscribeRecognitionError.speechSectionsUnavailable) {
            _ = try await ready.gate.transcribe(
                run: run, extractedAudioURL: audio, speechRanges: [],
                speechSectionsAreKnown: false, pinnedLocaleIdentifier: nil,
                resolvedLocaleIdentifier: "en-US", mediaDurationSeconds: 10
            )
        }
        // Files that are present but do not match their pins are never loaded.
        await #expect(throws: CohereTranscribeRecognitionError.modelVerificationFailed) {
            _ = try await ready.gate.transcribe(
                run: run, extractedAudioURL: audio, speechRanges: [Self.range(0, 5)],
                speechSectionsAreKnown: true, pinnedLocaleIdentifier: nil,
                resolvedLocaleIdentifier: "en-US", mediaDurationSeconds: 10
            )
        }

        let refused = try Self.gate(selected: .transcribe2, installed: [], memoryIsEnough: false)
        defer { Self.cleanUp(refused.base, refused.suite) }
        await #expect(throws: CohereTranscribeRecognitionError.deviceNotSupported) {
            _ = try await refused.gate.transcribe(
                run: CohereTranscribeArmedRun(modelID: .transcribe2, restart: {}),
                extractedAudioURL: audio, speechRanges: [Self.range(0, 5)],
                speechSectionsAreKnown: true, pinnedLocaleIdentifier: nil,
                resolvedLocaleIdentifier: "en-US", mediaDurationSeconds: 10
            )
        }
    }

    @Test func cohereChunksEnterTheSharedSubtitlePathAsAnEngineWithoutWordTimes() {
        let output = CohereTranscribeRunGate.recognitionOutput(
            from: CohereTranscribeRecognitionOutput(
                chunks: [
                    CohereTranscribeChunk(startTime: 1, endTime: 4, text: "안녕하세요", startIsEstimated: false, endIsEstimated: false),
                    CohereTranscribeChunk(startTime: 9, endTime: 15, text: "자막을 만듭니다", startIsEstimated: false, endIsEstimated: false)
                ],
                diagnostics: CohereTranscribeRunDiagnostics()
            ),
            localeIdentifier: "ko-KR",
            mediaDurationSeconds: 20,
            elapsed: 1.5
        )
        #expect(output.chunks.count == 2)
        #expect(output.chunks.allSatisfy { $0.backend == .cohereTranscribe && $0.isFinal && $0.confidence == nil })
        #expect(output.chunks.map(\.startTime) == [1, 9])
        #expect(output.chunks.map(\.endTime) == [4, 15])
        #expect(output.resolvedLocaleIdentifier == "ko-KR")
        #expect(!output.confidenceAttributeRequested)
        #expect(AppleSpeechAutoCaptionBackend.cohereTranscribe.sourceLabel == "Cohere Transcribe")
    }

    // MARK: - Copy

    @Test func theChoiceScreenStatesTheEngineLimit() throws {
        let english = AppUIStrings.cohereSettingsSectionDetail
        #expect(english.contains("word-level timing"))
        #expect(english.contains("not available"))
        #expect(AppUIStrings.cohereSettingsSectionTitle.contains("Beta"))
        #expect(AppUIStrings.cohereUnavailableMemory.contains("{memory}"))
    }
}
