import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// `REVPKG1104`: the whole reimport design rests on `SubtitleSegment.id`
/// surviving save and reopen. Proved at the store level (publish → open) and
/// through the model's own open and save paths.
struct ReviewPackageIdentityTests {
    static let fps = 30_000.0 / 1_001.0

    @Test func segmentIDsSurvivePublishAndOpenAtTheStoreLevel() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let packageURL = directory.appendingPathComponent("Identity.finalier")
        let ids = [UUID(), UUID()]
        let subtitles = [
            SubtitleSegment(id: ids[0], index: 1, start: FrameClockSync.time(for: 10, fps: Self.fps),
                            end: FrameClockSync.time(for: 50, fps: Self.fps), text: "One"),
            SubtitleSegment(id: ids[1], index: 2, start: FrameClockSync.time(for: 60, fps: Self.fps),
                            end: FrameClockSync.time(for: 90, fps: Self.fps), text: "Two")
        ]
        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: packageURL, subtitles: subtitles, clips: [], fps: Self.fps, totalFrames: 120,
            environment: .empty, styleSettings: .desktopDefault
        )
        let outcome = try FinalierProjectStore.publish(snapshot: snapshot)
        let opened = try FinalierProjectStore.open(url: packageURL)
        #expect(opened.projectID == outcome.projectID)
        #expect(opened.decoded.subtitles.records.map(\.id) == ids.map(\.uuidString))
        let restored = TimelineFrameSidecarIndexBuilder.subtitleSegments(from: opened.decoded.subtitles.records, fps: Self.fps)
        #expect(restored.map(\.id) == ids)
        #expect(restored.map { let r = ReviewPackageIdentity.frameRange(for: $0, fps: Self.fps); return [r.start, r.end] } == [[10, 50], [60, 90]])
        // Project identity is the manifest id and is stable across a second open.
        #expect(FinalierProjectPaths.projectID(for: packageURL) == outcome.projectID)
        #expect(try FinalierProjectStore.open(url: packageURL).projectID == outcome.projectID)

        // A second generation with one text edit keeps both ids and changes one hash.
        let edited = [subtitles[0], subtitles[1].updatingText("Two, edited")]
        _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
            destinationURL: packageURL, subtitles: edited, clips: [], fps: Self.fps, totalFrames: 120,
            environment: .empty, styleSettings: .desktopDefault
        ))
        let reopened = try FinalierProjectStore.open(url: packageURL)
        #expect(reopened.decoded.subtitles.records.map(\.id) == ids.map(\.uuidString))
        let hashesBefore = subtitles.map { ReviewPackageIdentity.textHash(projectID: outcome.projectID, segmentID: $0.id, text: $0.text) }
        let hashesAfter = TimelineFrameSidecarIndexBuilder.subtitleSegments(from: reopened.decoded.subtitles.records, fps: Self.fps)
            .map { ReviewPackageIdentity.textHash(projectID: outcome.projectID, segmentID: $0.id, text: $0.text) }
        #expect(hashesBefore[0] == hashesAfter[0])
        #expect(hashesBefore[1] != hashesAfter[1])
    }

    @MainActor
    @Test func segmentIDsSurviveTheModelsOpenSaveAndReopen() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("ReviewIdentity-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL, displayName: videoURL.lastPathComponent, duration: atFrame(60), fps: 30, width: 160, height: 90
        )
        let clips = [FinalCutProjectExportClip(fileURL: videoURL, displayName: "A", timelineStart: 0, sourceStart: 0, duration: atFrame(60) - 0.5 / 30.0)]
        let ids = [UUID(), UUID()]
        let saved = [
            SubtitleSegment(id: ids[0], index: 1, start: atFrame(5), end: atFrame(20), text: "Alpha"),
            SubtitleSegment(id: ids[1], index: 2, start: atFrame(25), end: atFrame(40), text: "Beta")
        ]
        let projectURL = dir.appendingPathComponent("Identity.finalier")
        _ = try FinalierTestSupport.write(
            to: projectURL, video: video, subtitles: saved, clips: clips, environment: .empty, styleSettings: SubtitleStyleSettings()
        )
        defer { FinalierProjectPaths.removeState(for: projectURL) }

        let model = ContentViewModel(previewMode: false)
        #expect(model.loadFinalierProject(from: projectURL))
        #expect(model.subtitles.map(\.id) == ids, "open restores the persisted ids verbatim")
        let snapshotBefore = try #require(model.reviewPackageSnapshot())
        #expect(snapshotBefore.segments.map(\.id) == ids)

        // Edit one caption, save through the model's own save action, reopen in a fresh model.
        model.subtitles = [model.subtitles[0], model.subtitles[1].updatingText("Beta, edited")]
        #expect(await model.saveProjectAsFCPXML(to: projectURL, reason: "review_identity_test"))
        let reopened = ContentViewModel(previewMode: false)
        #expect(reopened.loadFinalierProject(from: projectURL))
        #expect(reopened.subtitles.map(\.id) == ids, "save and reopen keep the ids")
        #expect(reopened.subtitles.map(\.text) == ["Alpha", "Beta, edited"])
        // A comment written on the old "Beta" now reads as changed, "Alpha" as current.
        let projectID = FinalierProjectPaths.projectID(for: projectURL)
        let comments = saved.map { segment in
            let range = ReviewPackageIdentity.frameRange(for: segment, fps: 30)
            return ReviewComment(
                id: UUID(), segmentID: segment.id, startFrame: range.start, endFrame: range.end,
                textHash: ReviewPackageIdentity.textHash(projectID: projectID, segmentID: segment.id, text: segment.text), text: "note"
            )
        }
        let records = ReviewCommentReconciler.records(
            comments: comments, reviewer: "", importedAt: Date(), projectID: projectID,
            segments: reopened.correctedSubtitlesForCurrentFPS(), fps: reopened.videoState.normalizedFPS
        )
        #expect(records.map(\.status) == [.current, .changed])
    }
}
