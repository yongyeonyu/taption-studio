import Foundation
import Testing
@testable import Taption

@Suite(.serialized)
struct BatchCaptionQueueOutputDestinationsTests {
    @Test func filesUseProjectSRTAndOriginalMovieFolder() throws {
        let root = try fixtureRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appendingPathComponent("project", isDirectory: true)
        let original = root.appendingPathComponent("MISC/clip.mp4")
        let item = BatchCaptionQueueItem(source: .file(.init(url: original)), displayName: "clip.mp4")
        let result = try BatchCaptionQueueOutputDestinations.directories(job: .init(), item: item, projectDirectory: project)
        #expect(result.subtitles == project)
        #expect(result.movie == original.deletingLastPathComponent())
        #expect(result.subtitles != result.movie)
    }

    @Test func photosUseProjectSRTAndKeepMovieInLibrary() throws {
        let project = URL(fileURLWithPath: "/expected/app/project", isDirectory: true)
        let item = BatchCaptionQueueItem(source: .photos("photo"), displayName: "photo.mov")
        let job = BatchCaptionQueueJob()
        let result = try BatchCaptionQueueOutputDestinations.directories(job: job, item: item, projectDirectory: project)
        #expect(result.subtitles == project && result.movie == nil)
        #expect(BatchCaptionQueueOutputDestinations.requiresProjectDirectory(items: [item], job: job))
    }

    @Test func explicitPhotosSRTOverrideIsPreserved() throws {
        let root = try fixtureRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appendingPathComponent("project", isDirectory: true)
        let selected = root.appendingPathComponent("chosen", isDirectory: true)
        var job = BatchCaptionQueueJob()
        job.photosOutputFolder = .init(url: selected)
        let photo = BatchCaptionQueueItem(source: .photos("photo"), displayName: "photo.mov")
        let file = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent("MISC/file.mp4"))), displayName: "file.mp4")
        #expect(try BatchCaptionQueueOutputDestinations.directories(job: job, item: photo, projectDirectory: project).subtitles == selected)
        #expect(try BatchCaptionQueueOutputDestinations.directories(job: job, item: file, projectDirectory: project).subtitles == project)
        #expect(!BatchCaptionQueueOutputDestinations.requiresProjectDirectory(items: [photo], job: job))
        #expect(BatchCaptionQueueOutputDestinations.requiresProjectDirectory(items: [file], job: job))
    }

    @Test func collisionsInBothDirectoriesReserveOneSharedOrdinal() throws {
        let root = try fixtureRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appendingPathComponent("project", isDirectory: true)
        let source = root.appendingPathComponent("MISC", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("foreign SRT".utf8).write(to: project.appendingPathComponent("clip.srt"))
        try Data("foreign MOV".utf8).write(to: source.appendingPathComponent("clip_자막 (2).mov"))
        let item = BatchCaptionQueueItem(source: .file(.init(url: source.appendingPathComponent("clip.mp4"))), displayName: "clip.mp4")
        let unavailable = try BatchCaptionQueueOutputDestinations.unavailableNames(job: .init(), item: item, projectDirectory: project)
        let names = BatchCaptionQueueOutputNamePlanner.reserve(stem: "clip", unavailable: unavailable)
        #expect(names.srtFilename == "clip (3).srt")
        #expect(names.movieFilename == "clip_자막 (3).mov")
        // Removing the independent MOV collision must change the measured ordinal.
        try FileManager.default.removeItem(at: source.appendingPathComponent("clip_자막 (2).mov"))
        let control = try BatchCaptionQueueOutputDestinations.unavailableNames(job: .init(), item: item, projectDirectory: project)
        #expect(BatchCaptionQueueOutputNamePlanner.reserve(stem: "clip", unavailable: control).srtFilename == "clip (2).srt")
        #expect(try Data(contentsOf: project.appendingPathComponent("clip.srt")) == Data("foreign SRT".utf8))
    }

    @Test func reservationsFollowActualDestinationReceipts() throws {
        let root = try fixtureRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appendingPathComponent("project", isDirectory: true)
        let source = root.appendingPathComponent("MISC", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        var prior = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent("old/clip.mp4"))), displayName: "clip.mp4")
        prior.outputNames = .init(srtFilename: "clip.srt", movieFilename: "clip_자막.mov")
        prior.srtDeliveryURL = root.appendingPathComponent("old/clip.srt")
        let current = BatchCaptionQueueItem(source: .file(.init(url: source.appendingPathComponent("clip.mp4"))), displayName: "clip.mp4")
        var job = BatchCaptionQueueJob()
        job.items = [current, prior]
        let otherFolder = try BatchCaptionQueueOutputDestinations.unavailableNames(job: job, item: current, projectDirectory: project)
        #expect(!otherFolder.contains("clip.srt") && !otherFolder.contains("clip_자막.mov"))
        job.items[1].srtDeliveryURL = project.appendingPathComponent("clip.srt")
        let sameFolder = try BatchCaptionQueueOutputDestinations.unavailableNames(job: job, item: current, projectDirectory: project)
        #expect(sameFolder.contains("clip.srt") && !sameFolder.contains("clip_자막.mov"))
    }

    @Test func optionalSRTReceiptKeepsLegacyQueuesReadable() throws {
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("photo"), displayName: "photo.mov")
        item.srtDelivered = true
        job.items = [item]
        let legacy = try JSONEncoder().encode(job)
        let restored = try JSONDecoder().decode(BatchCaptionQueueJob.self, from: legacy)
        #expect(restored.items[0].srtDeliveryURL == nil && restored.items[0].srtDelivered)
        job.items[0].srtDeliveryURL = URL(fileURLWithPath: "/expected/app/project/photo.srt")
        let current = try JSONDecoder().decode(BatchCaptionQueueJob.self, from: JSONEncoder().encode(job))
        #expect(current.items[0].srtDeliveryURL == job.items[0].srtDeliveryURL)
    }

    private func fixtureRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("queue-output-paths-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
