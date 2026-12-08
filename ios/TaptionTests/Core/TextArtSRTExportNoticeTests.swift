import AVFoundation
import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Testing
@testable import Taption

/// `ARTSRT1208`: the Final Cut Pro bundle, the translation SRT export and the
/// queue's SRT output warn in their completion notice that text art can lose
/// its shape in SRT, and only when the exported captions hold text art.
@MainActor
struct TextArtSRTExportNoticeTests {
    private static let warning = "Text art can lose its shape in SRT. Burned-in video keeps it."

    private static func artText() throws -> String {
        let library = try #require(FeaturePhoneArtLibrary.bundled)
        let art = try #require(library.categories.first?.items.first)
        try #require(FeaturePhoneArtPolicy.isArt(art.text))
        return art.text
    }

    private static func segments(_ texts: [String]) -> [SubtitleSegment] {
        texts.enumerated().map { index, text in
            SubtitleSegment(index: index + 1, start: Double(index), end: Double(index) + 1, text: text)
        }
    }

    @Test func textArtIsFoundAmongOrdinaryCaptionsOnly() throws {
        let art = try Self.artText()
        #expect(TextArtSRTExportNotice.containsTextArt(["안녕하세요", art, "두 줄\n자막"]))
        #expect(!TextArtSRTExportNotice.containsTextArt(["안녕하세요", "두 줄\n자막", "(^o^)", "a\nb\nc"]))
        #expect(!TextArtSRTExportNotice.containsTextArt([String]()))
    }

    // MARK: Final Cut Pro bundle

    private func completeFinalCutExport(prepared name: String, captions: [String]) -> String {
        let model = ContentViewModel(previewMode: false)
        let prepared = FileManager.default.temporaryDirectory
            .appendingPathComponent("ARTSRT1208-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(name)
        model.subtitles = Self.segments(captions)
        model.fcpxmlExportPreparedURL = prepared
        model.fcpxmlExportPreparedExportURLs = [prepared]
        model.isFCPXMLExportPickerPresented = true
        model.handleFCPXMLExportPickerCompletion(
            .success([URL(fileURLWithPath: "/tmp/saved/\(name)")]), preparedURL: prepared
        )
        return model.statusMessage
    }

    @Test func savedBundleWithTextArtWarnsAboutItsSRT() throws {
        let art = try Self.artText()
        let message = completeFinalCutExport(prepared: "Trip.zip", captions: ["안녕하세요", art])
        #expect(message == "Final Cut Pro files exported: Trip.zip. \(Self.warning)")
        #expect(message == AppUIStrings.fcpxmlExportCompletedTextArtWarningMessage("Trip.zip"))
    }

    @Test func savedBundleWithoutTextArtKeepsThePlainNotice() {
        let message = completeFinalCutExport(prepared: "Trip.zip", captions: ["안녕하세요", "a\nb\nc"])
        #expect(message == AppUIStrings.fcpxmlExportCompletedMessage("Trip.zip"))
    }

    @Test func aPlainFCPXMLExportIsNotTheBundleNotice() throws {
        let art = try Self.artText()
        let message = completeFinalCutExport(prepared: "Trip.fcpxml", captions: [art])
        #expect(message == AppUIStrings.fcpxmlExportCompletedMessage("Trip.fcpxml"))
    }

    @Test func transitionSubstitutionNoticeKeepsItsWording() throws {
        let art = try Self.artText()
        let message = TextArtSRTExportNotice.finalCutExportCompleted(
            filename: "Trip.zip", substitutedTransitionCount: 2, isBundle: true, texts: [art]
        )
        #expect(message == AppUIStrings.fcpxmlExportCompletedWithTransitionSubstitutesMessage("Trip.zip", 2))
    }

    // MARK: Translation SRT export

    @Test func savedTranslationSRTWarnsOnlyWithTextArt() throws {
        let art = try Self.artText()
        let model = ContentViewModel(previewMode: false)
        model.subtitles = Self.segments(["안녕하세요", art])
        model.statusMessage = "before"
        model.noteSubtitleTranslationSRTExportSaved()
        #expect(model.statusMessage == Self.warning)

        model.subtitles = Self.segments(["안녕하세요", "두 줄\n자막"])
        model.statusMessage = "before"
        model.noteSubtitleTranslationSRTExportSaved()
        #expect(model.statusMessage == "before")
    }

    // MARK: Queue output

    private func queueMessageAfterOutput(
        kind: CollectionQueueOutputCoordinator.Kind, caption: String
    ) async throws -> String? {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ARTSRT1208-queue-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        job.items = ["scene1.mp4", "scene2.mp4"].map { name in
            var value = BatchCaptionQueueItem(
                id: UUID(), source: .file(.init(url: root.appendingPathComponent(name))), displayName: name)
            value.hasProjectSnapshot = true
            value.phase = .completed
            return value
        }
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .individual, kind: kind, destination: .files)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            let source = root.appendingPathComponent(item.displayName)
            let clip = makeNLESaveClip(id: item.displayName, order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 30)
            // Only the second video holds the caption under test.
            let text = item.displayName == "scene2.mp4" ? caption : "자막"
            return .init(id: item.id, name: item.displayName, clips: [clip],
                assets: [AVURLAsset(url: source)],
                cues: [SmartCutSubtitleCue(start: .zero, end: CMTime(value: 1, timescale: 30), text: text)],
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1.0 / 30, text: text, speaker: "")],
                fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }, protectEditor: {}, style: .init(), canvas: .default)
        for _ in 0..<500 where exporter.isRunning {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try #require(!exporter.isRunning)
        let files = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
        try #require(files.count == 2)
        return queue.message
    }

    @Test(.tags(.timingSensitive)) func queueSRTOutputWithTextArtWarnsWhenItCompletes() async throws {
        let art = try Self.artText()
        let message = try await queueMessageAfterOutput(kind: .srt, caption: art)
        #expect(message == "Completed. \(Self.warning)")
        #expect(message == BatchCaptionQueueStrings.completedTextArtSRTWarning)
    }

    @Test(.tags(.timingSensitive)) func queueSRTOutputWithoutTextArtJustCompletes() async throws {
        let message = try await queueMessageAfterOutput(kind: .srt, caption: "두 줄\n자막")
        #expect(message == BatchCaptionQueueStrings.completed)
    }

    @Test(.tags(.timingSensitive)) func queueWebVTTOutputIsNotAnSRTNotice() async throws {
        let art = try Self.artText()
        let message = try await queueMessageAfterOutput(kind: .webVTT, caption: art)
        #expect(message == BatchCaptionQueueStrings.completed)
    }

    @Test func skippedVideosNoticeWinsOverTheWarning() {
        #expect(TextArtSRTExportNotice.queueOutputCompleted(
            skippedWithoutSubtitles: true, wroteSRTWithTextArt: true
        ) == BatchCaptionQueueStrings.subtitleVideoSkippedNoSpeech)
    }

    // MARK: Copy

    @Test func everyWarningIsAuthoredInKoreanAndReusesTheSRTSaveWording() {
        let korean = AppUILocalization(language: .korean)
        let saved = korean.text(AppUIStrings.srtExportCompletedTextArtWarningMessage("a.srt"))
        let warning = korean.text(AppUIStrings.srtTextArtShapeWarningMessage)
        #expect(warning == "텍스트 아트는 SRT에서 모양이 달라질 수 있습니다. 영상에 입힌 자막은 모양을 유지합니다.")
        // The same sentence the main SRT save already shows.
        #expect(saved.hasSuffix(warning))
        #expect(korean.text(AppUIStrings.fcpxmlExportCompletedTextArtWarningMessage("Trip.zip"))
            == "Final Cut Pro 파일을 내보냈습니다: Trip.zip. \(warning)")
        #expect(korean.text(BatchCaptionQueueStrings.completedTextArtSRTWarning) == "완료. \(warning)")
        // English source strings all end with the one warning sentence.
        for message in [
            AppUIStrings.srtExportCompletedTextArtWarningMessage("a.srt"),
            AppUIStrings.fcpxmlExportCompletedTextArtWarningMessage("Trip.zip"),
            BatchCaptionQueueStrings.completedTextArtSRTWarning
        ] {
            #expect(message.hasSuffix(AppUIStrings.srtTextArtShapeWarningMessage))
        }
    }
}
