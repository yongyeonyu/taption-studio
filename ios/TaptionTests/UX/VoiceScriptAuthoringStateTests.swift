import Foundation
import Testing
@testable import Taption

struct VoiceScriptAuthoringStateTests {
    @Test func recordingStatePrefersActiveRecordingOverRecordedFlag() {
        let id = UUID()
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: id,
            recordingSegmentID: id,
            recordedSegmentIDs: [id]
        )

        #expect(state.recordingState(for: id) == .recording)
    }

    @Test func recordingStateFallsBackToRecordedAndIdle() {
        let recordedID = UUID()
        let idleID = UUID()
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: recordedID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [recordedID]
        )

        #expect(state.recordingState(for: recordedID) == .recorded)
        #expect(state.recordingState(for: idleID) == .idle)
    }

    @Test func recordingArtifactAlsoMarksRecordedState() {
        let id = UUID()
        let artifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: URL(fileURLWithPath: "/tmp/script-segment-1.m4a"),
            transcript: "Line",
            recordedDuration: 2.4,
            formatRawValue: "m4a",
            recordedAt: Date(timeIntervalSince1970: 0)
        )
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: id,
            recordingSegmentID: nil,
            recordedSegmentIDs: [],
            recordingArtifactsBySegmentID: [id: artifact]
        )

        #expect(state.recordingState(for: id) == .recorded)
    }

    @Test func archiveAndClearCurrentRecordingMovesArtifactToArchive() {
        let id = UUID()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let sourceURL = directory.appendingPathComponent("script-segment-2.m4a")
        try? Data("audio".utf8).write(to: sourceURL)
        let artifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: sourceURL,
            transcript: "Line",
            recordedDuration: 1.8,
            formatRawValue: "m4a",
            recordedAt: Date(timeIntervalSince1970: 0)
        )
        var state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: id,
            recordingSegmentID: id,
            recordedSegmentIDs: [id],
            recordingArtifactsBySegmentID: [id: artifact]
        )

        state.archiveAndClearCurrentRecording(for: id)

        #expect(state.recordingSegmentID == nil)
        #expect(state.recordedSegmentIDs.contains(id) == false)
        #expect(state.recordingArtifactsBySegmentID[id] == nil)
        #expect(state.archivedRecordingArtifactsBySegmentID[id]?.count == 1)
        let archivedURL = state.archivedRecordingArtifactsBySegmentID[id]?.first?.temporaryFileURL
        #expect(archivedURL != nil)
        #expect(archivedURL?.lastPathComponent.contains("archive-19700101-000000") == true)
        #expect(FileManager.default.fileExists(atPath: sourceURL.path) == false)
    }

    @Test func movingRecordingArchivesSourceWhenTargetAlreadyHasArtifact() {
        let sourceID = UUID()
        let targetID = UUID()
        let sourceArtifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: URL(fileURLWithPath: "/tmp/source.m4a"),
            transcript: "Source",
            recordedDuration: 1.0,
            formatRawValue: "m4a",
            recordedAt: Date(timeIntervalSince1970: 0)
        )
        let targetArtifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: URL(fileURLWithPath: "/tmp/target.m4a"),
            transcript: "Target",
            recordedDuration: 2.0,
            formatRawValue: "m4a",
            recordedAt: Date(timeIntervalSince1970: 1)
        )
        var state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: sourceID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [sourceID, targetID],
            recordingArtifactsBySegmentID: [
                sourceID: sourceArtifact,
                targetID: targetArtifact
            ]
        )

        state.moveRecording(from: sourceID, to: targetID)

        #expect(state.recordingArtifactsBySegmentID[sourceID] == nil)
        #expect(state.recordingArtifactsBySegmentID[targetID] == targetArtifact)
        #expect(state.archivedRecordingArtifactsBySegmentID[targetID] == [sourceArtifact])
        #expect(state.recordedSegmentIDs.contains(sourceID) == false)
        #expect(state.recordedSegmentIDs.contains(targetID))
    }

    @Test func recordingExportItemsFollowSubtitleOrderAndSequentialFileNames() {
        let firstID = UUID()
        let secondID = UUID()
        let gapID = UUID()
        let firstURL = URL(fileURLWithPath: "/tmp/segment-first.m4a")
        let secondURL = URL(fileURLWithPath: "/tmp/segment-second.wav")
        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(id: secondID, index: 2, start: 4, end: 6, text: "Second"),
            SubtitleSegment(id: gapID, index: 3, start: 6, end: 8, text: "", isGap: true),
            SubtitleSegment(id: firstID, index: 1, start: 1, end: 3, text: "First")
        ]
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: firstID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [firstID, secondID],
            recordingArtifactsBySegmentID: [
                firstID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: firstURL,
                    transcript: "First",
                    recordedDuration: 2.0,
                    formatRawValue: "m4a",
                    recordedAt: Date(timeIntervalSince1970: 0)
                ),
                secondID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: secondURL,
                    transcript: "Second",
                    recordedDuration: 2.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 1)
                )
            ]
        )

        let items = state.recordingExportItems(for: subtitles, baseName: "video")

        #expect(items.count == 2)
        #expect(items[0].segmentID == firstID)
        #expect(items[0].outputFileName == "video_00.m4a")
        #expect(items[1].segmentID == secondID)
        #expect(items[1].outputFileName == "video_01.wav")
    }

    @Test func recordingExportItemsSkipMissingArtifactsAndFallbackToSourceExtension() {
        let firstID = UUID()
        let missingID = UUID()
        let firstURL = URL(fileURLWithPath: "/tmp/segment-first.wav")
        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 2, text: "First"),
            SubtitleSegment(id: missingID, index: 2, start: 2, end: 4, text: "Missing")
        ]
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: firstID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [firstID, missingID],
            recordingArtifactsBySegmentID: [
                firstID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: firstURL,
                    transcript: "First",
                    recordedDuration: 2.0,
                    formatRawValue: "",
                    recordedAt: Date(timeIntervalSince1970: 0)
                ),
                missingID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: nil,
                    transcript: "Missing",
                    recordedDuration: 2.0,
                    formatRawValue: "m4a",
                    recordedAt: Date(timeIntervalSince1970: 0)
                )
            ]
        )

        let items = state.recordingExportItems(for: subtitles, baseName: "  ")

        #expect(items.count == 1)
        #expect(items[0].segmentID == firstID)
        #expect(items[0].outputFileName == "voice_00.wav")
        #expect(items[0].formatRawValue == "wav")
    }

    @Test func exportRecordingsCopiesFilesIntoUniqueDirectory() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let sourceFirst = rootDirectory.appendingPathComponent("source-first.m4a")
        let sourceSecond = rootDirectory.appendingPathComponent("source-second.wav")
        try Data("first".utf8).write(to: sourceFirst)
        try Data("second".utf8).write(to: sourceSecond)

        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1, text: "First"),
            SubtitleSegment(id: secondID, index: 2, start: 1, end: 2, text: "Second")
        ]
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: firstID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [firstID, secondID],
            recordingArtifactsBySegmentID: [
                firstID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceFirst,
                    transcript: "First",
                    recordedDuration: 1.0,
                    formatRawValue: "m4a",
                    recordedAt: Date(timeIntervalSince1970: 0)
                ),
                secondID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceSecond,
                    transcript: "Second",
                    recordedDuration: 1.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 0)
                )
            ]
        )

        let result = try await state.exportRecordings(
            for: subtitles,
            baseName: "video",
            to: rootDirectory
        )

        #expect(result.outputDirectoryURL.lastPathComponent == "video")
        #expect(result.files.count == 2)
        #expect(result.files[0].outputURL.lastPathComponent == "video_00.m4a")
        #expect(result.files[1].outputURL.lastPathComponent == "video_01.wav")
        #expect(FileManager.default.fileExists(atPath: result.files[0].outputURL.path))
        #expect(FileManager.default.fileExists(atPath: result.files[1].outputURL.path))
        let copiedFirst = try Data(contentsOf: result.files[0].outputURL)
        let copiedSecond = try Data(contentsOf: result.files[1].outputURL)
        #expect(copiedFirst == Data("first".utf8))
        #expect(copiedSecond == Data("second".utf8))
        #expect(result.skippedMissingFileCount == 0)
    }

    @Test func exportRecordingsThrowsNoRecordingsWhenNoArtifactsExist() async throws {
        let segmentID = UUID()
        let subtitles = [SubtitleSegment(id: segmentID, index: 1, start: 0, end: 1, text: "Only")]
        let state = VoiceScriptAuthoringState()
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        do {
            _ = try await state.exportRecordings(
                for: subtitles,
                baseName: "video",
                to: rootDirectory
            )
            Issue.record("Expected noRecordings export error.")
        } catch VoiceScriptRecordingExportError.noRecordings { } catch {
            Issue.record("Expected noRecordings but got: \(error)")
        }
    }

    @Test func exportRecordingsAlsoCreatesMixdownForValidWavSegments() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let sourceFirst = rootDirectory.appendingPathComponent("source-first.wav")
        let sourceSecond = rootDirectory.appendingPathComponent("source-second.wav")
        try writeSilentWavFile(at: sourceFirst)
        try writeSilentWavFile(at: sourceSecond)

        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1, text: "First"),
            SubtitleSegment(id: secondID, index: 2, start: 1, end: 2, text: "Second")
        ]
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: firstID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [firstID, secondID],
            recordingArtifactsBySegmentID: [
                firstID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceFirst,
                    transcript: "First",
                    recordedDuration: 1.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 0)
                ),
                secondID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceSecond,
                    transcript: "Second",
                    recordedDuration: 1.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 1)
                )
            ]
        )

        let result = try await state.exportRecordings(
            for: subtitles,
            baseName: "voice",
            to: rootDirectory
        )

        #expect(result.files.count == 2)
        #expect(result.mixdownOutputURL != nil)
        #expect(result.mixdownOutputURL?.lastPathComponent == "voice_mixdown.wav")
        #expect(result.skippedMissingFileCount == 0)
        #expect(FileManager.default.fileExists(atPath: result.outputDirectoryURL.path))
        if let mixdown = result.mixdownOutputURL {
            #expect(FileManager.default.fileExists(atPath: mixdown.path))
        }
    }

    @Test func exportRecordingsWritesScriptTextAssetInTimelineOrder() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let sourceFirst = rootDirectory.appendingPathComponent("source-first.wav")
        let sourceSecond = rootDirectory.appendingPathComponent("source-second.wav")
        try writeSilentWavFile(at: sourceFirst)
        try writeSilentWavFile(at: sourceSecond)

        // Supplied out of timeline order; the saved script must be start-sorted,
        // and there is a 0→5s gap so the mixdown must span silence (L7).
        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(id: secondID, index: 2, start: 5, end: 6, text: "Second"),
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1, text: "First")
        ]
        let state = VoiceScriptAuthoringState(
            isActive: true,
            selectedSegmentID: firstID,
            recordingSegmentID: nil,
            recordedSegmentIDs: [firstID, secondID],
            recordingArtifactsBySegmentID: [
                firstID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceFirst,
                    transcript: "First",
                    recordedDuration: 1.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 0)
                ),
                secondID: VoiceScriptRecordingArtifact(
                    temporaryFileURL: sourceSecond,
                    transcript: "Second",
                    recordedDuration: 1.0,
                    formatRawValue: "wav",
                    recordedAt: Date(timeIntervalSince1970: 1)
                )
            ]
        )

        let result = try await state.exportRecordings(
            for: subtitles,
            baseName: "voice",
            to: rootDirectory
        )

        let scriptURL = try #require(result.scriptTextURL)
        #expect(scriptURL.lastPathComponent == "voice_script.txt")
        #expect(FileManager.default.fileExists(atPath: scriptURL.path))
        let contents = try String(contentsOf: scriptURL, encoding: .utf8)
        #expect(contents == "First\nSecond")
        #expect(result.mixdownOutputURL != nil)
    }
}

private func writeSilentWavFile(
    at url: URL,
    sampleRate: Int32 = 8_000,
    channels: Int16 = 1,
    durationSeconds: Double = 0.2
) throws {
    let frameCount = Int(Double(sampleRate) * durationSeconds)
    let bytesPerSample: Int16 = 2
    let blockAlign = channels * bytesPerSample
    let byteRate = Int32(sampleRate) * Int32(blockAlign)
    let dataSize = Int32(frameCount * Int(blockAlign))

    var header = Data()
    header.append(contentsOf: Array("RIFF".utf8))
    header.append(contentsOf: leBytes(of: 36 + dataSize))
    header.append(contentsOf: Array("WAVE".utf8))
    header.append(contentsOf: Array("fmt ".utf8))
    header.append(contentsOf: leBytes(of: Int32(16)))
    header.append(contentsOf: leBytes(of: Int16(1)))
    header.append(contentsOf: leBytes(of: channels))
    header.append(contentsOf: leBytes(of: sampleRate))
    header.append(contentsOf: leBytes(of: byteRate))
    header.append(contentsOf: leBytes(of: blockAlign))
    header.append(contentsOf: leBytes(of: Int16(16)))
    header.append(contentsOf: Array("data".utf8))
    header.append(contentsOf: leBytes(of: dataSize))

    let data = Data([UInt8](repeating: 0, count: Int(dataSize)))
    var payload = Data()
    payload.append(header)
    payload.append(data)

    let fileManager = FileManager.default
    try fileManager.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try payload.write(to: url)
}

private func leBytes<T: FixedWidthInteger>(of value: T) -> [UInt8] {
    withUnsafeBytes(of: value.littleEndian) { Array($0) }
}
