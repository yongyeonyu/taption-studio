import Foundation
import Testing
@testable import Taption

/// `REVPKG1104`: the coordinator saves before it builds, exports nothing when
/// the save is refused, really produces the file it announces, removes it when
/// the share sheet closes, and imports only into the matching project.
@MainActor
struct ReviewPackageCoordinatorTests {
    private static let fps = 30_000.0 / 1_001.0

    private final class Counter { var value = 0 }

    private func makeCoordinator(saveReturns: URL?, savedCount: Counter = Counter())
        -> (ReviewPackageCoordinator, URL, URL, [SubtitleSegment]) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("review-coord-\(UUID().uuidString)", isDirectory: true)
        let packageURL = root.appendingPathComponent("Demo.finalier")
        let segments = [
            SubtitleSegment(index: 1, start: FrameClockSync.time(for: 10, fps: Self.fps), end: FrameClockSync.time(for: 50, fps: Self.fps), text: "Hello reviewer"),
            SubtitleSegment(index: 2, start: FrameClockSync.time(for: 60, fps: Self.fps), end: FrameClockSync.time(for: 90, fps: Self.fps), text: "Second")
        ]
        let coordinator = ReviewPackageCoordinator(dependencies: .init(
            saveBeforeExport: { _ in savedCount.value += 1; return saveReturns },
            snapshot: { ReviewPackageCoordinator.Snapshot(projectName: "Demo", fps: Self.fps, segments: segments, findings: [:]) },
            store: ReviewCommentStore(baseDirectoryURL: root.appendingPathComponent("store")),
            exportDirectoryURL: root.appendingPathComponent("exports")
        ))
        return (coordinator, root, packageURL, segments)
    }

    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 10) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return condition()
    }

    @Test func refusedSaveExportsNothing() async throws {
        let saves = Counter()
        let (coordinator, root, packageURL, _) = makeCoordinator(saveReturns: nil, savedCount: saves)
        defer { try? FileManager.default.removeItem(at: root) }
        coordinator.present(packageURL: packageURL, projectID: UUID())
        coordinator.export(copy: ReviewPackageCopy())
        #expect(await waitUntil { coordinator.state?.isWorking == false && coordinator.state?.message != nil })
        #expect(saves.value == 1)
        #expect(coordinator.state?.message == AppUIStrings.reviewPackageSaveFailedMessage)
        #expect(coordinator.state?.shareItem == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("exports").path))
    }

    @Test func exportBuildsTheFileThenShareCleanupRemovesIt() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let packageURL = directory.appendingPathComponent("Demo.finalier")
        try FinalierTestSupport.publishProject(at: packageURL, text: "Hello reviewer")
        let projectID = FinalierProjectPaths.projectID(for: packageURL)
        let saves = Counter()
        let (coordinator, root, _, _) = makeCoordinator(saveReturns: packageURL, savedCount: saves)
        defer { try? FileManager.default.removeItem(at: root) }
        coordinator.present(packageURL: packageURL, projectID: projectID)
        #expect(coordinator.state?.options == ReviewPackageOptions(), "both choices start off")
        coordinator.setIncludesCaptions(true)
        coordinator.export(copy: ReviewPackageCopy())
        #expect(await waitUntil { coordinator.state?.shareItem != nil || (coordinator.state?.isWorking == false && coordinator.state?.message != AppUIStrings.reviewPackageSavingMessage && coordinator.state?.message != nil) })
        #expect(saves.value == 1, "export saves exactly once before building")
        let item = try #require(coordinator.state?.shareItem)
        #expect(item.fileURL.lastPathComponent == "Demo-review.html")
        let html = try String(contentsOf: item.fileURL, encoding: .utf8)
        #expect(html.contains("Hello reviewer"))
        #expect(html.contains(projectID.uuidString))
        #expect(coordinator.state?.projectID == projectID)
        coordinator.shareFinished()
        #expect(coordinator.state?.shareItem == nil)
        #expect(await waitUntil { !FileManager.default.fileExists(atPath: item.fileURL.path) }, "temporary file removed after sharing")
    }

    @Test func importStoresMatchingFileAndRefusesAnotherProject() async throws {
        let (coordinator, root, packageURL, segments) = makeCoordinator(saveReturns: nil)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectID = UUID()
        coordinator.present(packageURL: packageURL, projectID: projectID)
        #expect(coordinator.state?.comments.isEmpty == true)

        func write(_ project: UUID, text: String) throws -> URL {
            let range = ReviewPackageIdentity.frameRange(for: segments[0], fps: Self.fps)
            let body: [String: Any] = [
                "schema": ReviewCommentCodec.schema, "version": 1, "project_id": project.uuidString, "reviewer": "Dana",
                "comments": [[
                    "id": UUID().uuidString, "segment_id": segments[0].id.uuidString,
                    "start_frame": range.start, "end_frame": range.end,
                    "text_hash": ReviewPackageIdentity.textHash(projectID: project, segmentID: segments[0].id, text: segments[0].text),
                    "text": text
                ], ["id": "broken"]]
            ]
            let url = root.appendingPathComponent("\(UUID().uuidString).json")
            try JSONSerialization.data(withJSONObject: body).write(to: url)
            return url
        }
        coordinator.importComments(from: try write(projectID, text: "Tighten"))
        #expect(await waitUntil { coordinator.state?.comments.count == 1 })
        #expect(coordinator.state?.comments.first?.status == .current)
        #expect(coordinator.state?.comments.first?.comment.text == "Tighten")
        #expect(coordinator.state?.messageReplacements == ["{accepted}": "1", "{rejected}": "1"])

        coordinator.importComments(from: try write(UUID(), text: "Wrong"))
        #expect(await waitUntil { coordinator.state?.isWorking == false && coordinator.state?.message == AppUIStrings.reviewPackageImportWrongProject })
        #expect(coordinator.state?.comments.count == 1, "a refused file adds nothing")

        // Persisted: a fresh presentation of the same project reloads the comment.
        coordinator.dismiss()
        coordinator.present(packageURL: packageURL, projectID: projectID)
        #expect(coordinator.state?.comments.count == 1)
        coordinator.removeAllComments()
        #expect(coordinator.state?.comments.isEmpty == true)
    }
}
