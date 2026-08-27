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

    @Test func targetedMetadataInvalidationRejectsALateInFlightCompletion() {
        let entry = RecentProjectEntry(
            id: "late-metadata",
            displayName: "Deleted",
            path: "/taption-test-root/project/Deleted/Deleted.fcpxml",
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 5),
            sourceKind: .fcpxmlProject
        )
        HomeRecentProjectMetadataResolver.invalidateCachedMetadata(for: entry)
        let admittedGeneration = HomeRecentProjectMetadataResolver.cacheGeneration(for: entry)

        _ = HomeRecentProjectMetadataResolver.resolveMetadata(
            for: entry,
            cacheGeneration: admittedGeneration
        )
        #expect(HomeRecentProjectMetadataResolver.cachedMetadata(for: entry) != nil)

        HomeRecentProjectMetadataResolver.invalidateCachedMetadata(for: entry)
        #expect(HomeRecentProjectMetadataResolver.cachedMetadata(for: entry) == nil)
        _ = HomeRecentProjectMetadataResolver.resolveMetadata(
            for: entry,
            cacheGeneration: admittedGeneration
        )
        #expect(HomeRecentProjectMetadataResolver.cachedMetadata(for: entry) == nil)
    }

    @Test func projectDeleteUsesTargetedMetadataAndPosterInvalidation() throws {
        let modelSource = try sourceText("Taption/UI/Release/ContentViewModel.swift")
        let providerSource = try sourceText("Taption/UI/Common/ProjectThumbnailProvider.swift")
        let deleteFlow = try sourceSlice(
            in: modelSource,
            from: "func deleteProjectBrowserEntry(_ entry: RecentProjectEntry) {",
            to: "/// Owner V1: renames a managed project"
        )

        #expect(deleteFlow.contains("matchingManagedProjectEntryIDs(for: entry)"))
        #expect(deleteFlow.contains("purgeDeletedProjectFromHome("))
        #expect(deleteFlow.contains("invalidateCachedMetadata(for: recentEntry)"))
        #expect(deleteFlow.contains("invalidatePosterImage(at: posterImagePath)"))
        #expect(providerSource.contains("posterFileGenerations[cacheKey, default: 0] &+= 1"))
        #expect(providerSource.contains("inFlight.removeValue(forKey: cacheKey)?.cancel()"))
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

    // MARK: - Card width (owner 2026-08-05: 최근 프로젝트 카드 너비 확대)

    /// The cap moved 390 -> 520 (+33%); the 46% container guard did not. Those
    /// two facts together are the whole change, so both are measured.
    @Test func homeRecentsCardCapWidensWhileTheContainerGuardIsUnchanged() {
        #expect(HomeRecentProjectsCardMetrics.maximumWidth == 520)
        #expect(HomeRecentProjectsCardMetrics.containerWidthFraction == 0.46)
        #expect(HomeRecentProjectsCardMetrics.leadingInset == 18)

        // iPad landscape: the old rule was cap-bound at 390, the new one is
        // cap-bound at 520 — a 33% wider card on the layout the owner sees.
        for containerWidth in [1_194.0, 1_366.0] as [CGFloat] {
            #expect(
                HomeRecentProjectsCardMetrics.width(forContainerWidth: containerWidth) == 520
            )
        }
        #expect(520.0 / 390.0 > 1.33)

        // Widths where the old rule was ALREADY fraction-bound render exactly
        // the same card: nothing on a phone or an 11-inch portrait moved.
        for containerWidth in [430.0, 834.0] as [CGFloat] {
            let width = HomeRecentProjectsCardMetrics.width(forContainerWidth: containerWidth)
            #expect(width == containerWidth * 0.46)
            #expect(width < 390)
        }

        // The right-hand pane keeps its clearance at every width: the card is
        // never allowed past 46% of the canvas.
        for containerWidth in stride(from: 320.0, through: 1_600.0, by: 40.0) {
            let width = HomeRecentProjectsCardMetrics.width(
                forContainerWidth: CGFloat(containerWidth)
            )
            #expect(width <= CGFloat(containerWidth) * 0.46 + 0.001)
            #expect(width <= HomeRecentProjectsCardMetrics.maximumWidth)
        }
        #expect(HomeRecentProjectsCardMetrics.width(forContainerWidth: -10) == 0)
    }

    /// The mount has to read the metric rather than keep its own literal, or the
    /// pinned numbers above would prove nothing about what is on screen.
    @Test func homeRecentsCardMountReadsTheWidthMetric() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let mount = try sourceSlice(
            in: source,
            from: "if isHomeRecentProjectListVisible {",
            to: ".overlay {"
        )
        #expect(mount.contains("HomeRecentProjectsCardMetrics.width("))
        #expect(mount.contains("forContainerWidth: proxy.size.width"))
        #expect(mount.contains("HomeRecentProjectsCardMetrics.leadingInset"))
        #expect(!mount.contains("min(390"))
        // The row layout inside the card is unchanged.
        let rowSource = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        #expect(rowSource.contains("static let thumbnailSize = CGSize(width: 66, height: 38)"))
        #expect(rowSource.contains("static let height: CGFloat = 62"))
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
