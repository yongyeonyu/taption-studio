import Foundation
import Testing
@testable import Taption

/// Owner (07-29) home instruction: the Home "Recent Projects" row must carry
/// exactly the edit-point thumbnail, the project name, the last save timestamp
/// and the save location — and nothing else (no clock glyph, no folder-stem
/// line, no temporary-save line, no trailing `chevron.right` disclosure).
@Suite struct HomeRecentProjectRowCompositionTests {

    // MARK: - Metadata resolution (data sources behind the row)

    @Test func homeRowMetadataResolvesEditPointFrameAndSaveTimeFromProjectOnDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let projectURL = root.appendingPathComponent("Edit Point Project.fcpxml")
        let videoURL = root.appendingPathComponent("linked-video.mp4")
        try Data().write(to: projectURL)
        try Data().write(to: videoURL)

        let sidecarURL = TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL)
        try FileManager.default.createDirectory(
            at: sidecarURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sidecar: [String: Any] = [
            "project_graph_clips": [["sourceURL": videoURL.absoluteString]],
            "edit_environment": ["editor": ["last_playhead_frame": 5_150]]
        ]
        try JSONSerialization.data(withJSONObject: sidecar).write(to: sidecarURL)

        // The project file's own modification date is the durable "saved at";
        // the recent entry's `lastOpenedAt` is only a fallback and is
        // deliberately set far away so a regression to it is visible.
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: savedAt],
            ofItemAtPath: projectURL.path
        )

        let entry = RecentProjectEntry(
            id: "\(projectURL.path)|opened:1",
            displayName: "Edit Point Project",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .fcpxmlProject
        )

        let metadata = HomeRecentProjectMetadataResolver.readMetadata(
            for: entry,
            documentsURL: root
        )

        #expect(metadata.posterFrame == 5_150)
        #expect(metadata.videoPath == videoURL.standardizedFileURL.path)
        #expect(metadata.photoLibraryIdentifier == nil)
        #expect(Int(metadata.savedAt.timeIntervalSince1970) == 1_700_000_000)
        #expect(metadata.savedAtDisplayText != RecentProjectEntry.lastEditedTimestamp(entry.lastOpenedAt))
    }

    @Test func homeRowMetadataFallsBackToEntryTimestampWhenProjectFileMissing() {
        let missingPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString)/Absent.fcpxml")
            .path
        let openedAt = Date(timeIntervalSince1970: 1_600_000_000)
        let entry = RecentProjectEntry(
            id: "\(missingPath)|opened:2",
            displayName: "Absent",
            path: missingPath,
            bookmarkData: nil,
            lastOpenedAt: openedAt,
            sourceKind: .fcpxmlProject
        )

        let metadata = HomeRecentProjectMetadataResolver.readMetadata(for: entry)

        // Silent placeholder: no media, no edit point, no crash.
        #expect(metadata.posterFrame == nil)
        #expect(metadata.videoPath == nil)
        #expect(metadata.photoLibraryIdentifier == nil)
        #expect(metadata.savedAt == openedAt)
    }

    @Test func homeRowPlaceholderIsDiskFreeAndKeepsEntryProvidedMedia() {
        let entry = RecentProjectEntry(
            id: "session|opened:3",
            displayName: "Media Session",
            path: "/taption-test-root/Documents/clip.srt",
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 42),
            sourceKind: .mediaSession,
            subtitlePath: "/taption-test-root/Documents/clip.srt",
            videoPath: "/taption-test-root/Documents/clip.mp4"
        )

        let placeholder = HomeRecentProjectMetadataResolver.placeholder(
            for: entry,
            documentsURL: URL(fileURLWithPath: "/taption-test-root/Documents")
        )

        #expect(placeholder.videoPath == "/taption-test-root/Documents/clip.mp4")
        #expect(placeholder.savedAt == entry.lastOpenedAt)
        #expect(placeholder.locationText == "Documents")
    }

    @Test func homeRowSaveLocationIsDocumentsRelativeInsideContainerAndAbsoluteOutside() {
        let documentsURL = URL(fileURLWithPath: "/taption-test-root/Containers/Data/Application/ABC/Documents")

        #expect(
            HomeRecentProjectMetadataResolver.locationDisplayText(
                forPath: documentsURL.appendingPathComponent("project/My Video/My Video.fcpxml").path,
                documentsURL: documentsURL
            ) == "project/My Video"
        )
        #expect(
            HomeRecentProjectMetadataResolver.locationDisplayText(
                forPath: documentsURL.appendingPathComponent("Loose.fcpxml").path,
                documentsURL: documentsURL
            ) == "Documents"
        )
        // Outside the app container (Files provider / external volume) the
        // absolute folder path is the only honest answer.
        #expect(
            HomeRecentProjectMetadataResolver.locationDisplayText(
                forPath: "/taption-test-root/Elsewhere/Shared/Outside.fcpxml",
                documentsURL: documentsURL
            ) == "/taption-test-root/Elsewhere/Shared"
        )
    }

    @Test func homeRowMetadataCacheKeyChangesWhenEntryIsRecordedAgain() {
        let first = RecentProjectEntry(
            id: "/p/A.fcpxml|opened:1000",
            displayName: "A",
            path: "/p/A.fcpxml",
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .fcpxmlProject
        )
        let resaved = RecentProjectEntry(
            id: "/p/A.fcpxml|opened:2000",
            displayName: "A",
            path: "/p/A.fcpxml",
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 2),
            sourceKind: .fcpxmlProject
        )
        #expect(
            HomeRecentProjectMetadataResolver.cacheKey(for: first)
                != HomeRecentProjectMetadataResolver.cacheKey(for: resaved)
        )
    }

    // MARK: - Row composition (owner's "그 외는 삭제")

    @Test func homeRecentProjectRowRendersOnlyThumbnailNameSavedAtAndLocation() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let row = try sourceSlice(
            in: source,
            from: "private struct HomeRecentProjectRow: View {",
            to: "struct ProjectBrowserView: View {"
        )

        // Present: the four owner-requested elements.
        #expect(row.contains("ProjectCardThumbnailView("))
        #expect(row.contains("posterFrame: resolved.posterFrame"))
        #expect(row.contains("Text(entry.displayName)"))
        #expect(row.contains("AppUIStrings.projectBrowserSavedAtTitle"))
        #expect(row.contains("resolved.savedAtDisplayText"))
        #expect(row.contains("AppUIStrings.projectBrowserProjectLocationTitle"))
        #expect(row.contains("resolved.locationText"))

        // Removed: the disclosure ">" and everything else the owner cut.
        #expect(row.contains("chevron.right") == false)
        #expect(row.contains("clock.arrow.circlepath") == false)
        #expect(row.contains("folderDisplayName") == false)
        #expect(row.contains("lastTemporarySaveDisplayText") == false)
        #expect(row.contains("recentProjectTemporarySaveDetail") == false)
    }

    @Test func homeRecentProjectsPanelKeepsAutomationIdentifiers() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let panel = try sourceSlice(
            in: source,
            from: "struct HomeRecentProjectsView: View {",
            to: "nonisolated enum HomeRecentProjectRowMetrics"
        )
        #expect(panel.contains("\"panel.recent_projects\""))
        #expect(panel.contains("\"button.recent_project.\\(index)\""))
    }

    @Test func homeRecentProjectRowKeepsFixedHeightAndOffMainThumbnailLoad() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let row = try sourceSlice(
            in: source,
            from: "private struct HomeRecentProjectRow: View {",
            to: "struct ProjectBrowserView: View {"
        )
        // Fixed box: the placeholder and the resolved row occupy identical space,
        // so a late thumbnail/metadata arrival never reflows the home list.
        #expect(row.contains(".frame(height: HomeRecentProjectRowMetrics.height)"))
        // Disk work is detached; the body only ever reads the synchronous cache.
        #expect(row.contains("Task.detached(priority: .utility)"))
        #expect(row.contains("HomeRecentProjectMetadataResolver.cachedMetadata(for: entry)"))
        // No synchronous resolve on the main actor.
        #expect(row.contains("HomeRecentProjectMetadataResolver.readMetadata") == false)
    }

    @Test func homeRowUsesPaletteTokensRatherThanColorLiterals() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let row = try sourceSlice(
            in: source,
            from: "private struct HomeRecentProjectRow: View {",
            to: "struct ProjectBrowserView: View {"
        )
        #expect(row.contains("placeholderFill: palette.surfaceRecessed"))
        #expect(row.contains("borderColor: palette.border"))
        #expect(row.contains("Color(red:") == false)
        #expect(row.contains("Color.white") == false)
    }

    @Test func iPadHomeReplacesRetainedEditorSessionSurfaces() throws {
        let source = try sourceText("Taption/ContentView.swift")
        let editorCanvas = try sourceSlice(
            in: source,
            from: "private var editorCanvasView: some View",
            to: "private struct CompanionFolderAccessPickerView"
        )

        #expect(editorCanvas.contains(".id(model.isHomeScreen)"))
    }

    // MARK: - Helpers

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }
}
