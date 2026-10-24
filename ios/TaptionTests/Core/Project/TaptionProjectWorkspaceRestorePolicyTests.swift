import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

struct TaptionProjectWorkspaceRestorePolicyTests {
    private let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000011")!
    private let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000022")!

    @Test func workspaceRoundTripsWithStableSnakeCaseKeys() throws {
        let workspace = TaptionEditEnvironment.WorkspaceState(
            selectedSubtitleID: firstID.uuidString,
            selectedSubtitleAnchorFrame: 30,
            subtitleListAnchorID: secondID.uuidString,
            subtitleListAnchorFrame: 90,
            timelineZoomScale: 12.5,
            timelineViewportContentOffsetX: -640,
            lastEditingTarget: TimelineSliceEditTarget.clip.rawValue
        )
        let environment = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 45,
                selectedNLEClipID: nil,
                subtitleStorage: "external_srt",
                subtitleSRTPath: "Movie.srt",
                subtitleSegmentCount: 2,
                canvasDisplay: nil,
                workspace: workspace
            )
        )

        let data = try environment.encoded()
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("\"selected_subtitle_id\""))
        #expect(json.contains("\"timeline_viewport_content_offset_x\""))
        #expect(try TaptionEditEnvironment.decode(from: data).editor?.workspace == workspace)
    }

    @Test func exactSubtitleIdentityWinsOverAnchorFallback() {
        let subtitles = sampleSubtitles()
        let workspace = TaptionEditEnvironment.WorkspaceState(
            selectedSubtitleID: firstID.uuidString,
            selectedSubtitleAnchorFrame: 100,
            subtitleListAnchorID: nil,
            subtitleListAnchorFrame: nil,
            timelineZoomScale: nil,
            timelineViewportContentOffsetX: nil,
            lastEditingTarget: nil
        )

        #expect(TaptionProjectWorkspaceRestorePolicy.selectedSubtitleID(
            workspace: workspace,
            subtitles: subtitles,
            fps: 30,
            fallbackPlayheadFrame: nil
        ) == firstID)
    }

    @Test func missingIdentityFallsBackToSubtitleContainingSavedFrame() {
        let workspace = TaptionEditEnvironment.WorkspaceState(
            selectedSubtitleID: UUID().uuidString,
            selectedSubtitleAnchorFrame: 75,
            subtitleListAnchorID: nil,
            subtitleListAnchorFrame: nil,
            timelineZoomScale: nil,
            timelineViewportContentOffsetX: nil,
            lastEditingTarget: nil
        )

        #expect(TaptionProjectWorkspaceRestorePolicy.selectedSubtitleID(
            workspace: workspace,
            subtitles: sampleSubtitles(),
            fps: 30,
            fallbackPlayheadFrame: nil
        ) == secondID)
    }

    @Test func missingWorkspaceUsesSafeDefaults() {
        #expect(TaptionProjectWorkspaceRestorePolicy.zoomScale(workspace: nil) == TimelineZoomState.fitScale)
        #expect(TaptionProjectWorkspaceRestorePolicy.viewportContentOffsetX(workspace: nil) == 0)
        #expect(TaptionProjectWorkspaceRestorePolicy.editTarget(workspace: nil) == .subtitle)
    }

    @Test func workspaceClampsZoomAndFallsBackForUnknownTarget() {
        let workspace = TaptionEditEnvironment.WorkspaceState(
            selectedSubtitleID: nil,
            selectedSubtitleAnchorFrame: nil,
            subtitleListAnchorID: nil,
            subtitleListAnchorFrame: nil,
            timelineZoomScale: TimelineZoomState.maximumScale * 2,
            timelineViewportContentOffsetX: -888,
            lastEditingTarget: "unknown"
        )
        #expect(TaptionProjectWorkspaceRestorePolicy.zoomScale(workspace: workspace) == TimelineZoomState.maximumScale)
        #expect(TaptionProjectWorkspaceRestorePolicy.viewportContentOffsetX(workspace: workspace) == -888)
        #expect(TaptionProjectWorkspaceRestorePolicy.editTarget(workspace: workspace) == .subtitle)
    }

    private func sampleSubtitles() -> [SubtitleSegment] {
        [
            SubtitleSegment(
                id: firstID,
                index: 1,
                start: FrameClockSync.time(for: 0, fps: 30),
                end: FrameClockSync.time(for: 45, fps: 30),
                text: "First"
            ),
            SubtitleSegment(
                id: secondID,
                index: 2,
                start: FrameClockSync.time(for: 60, fps: 30),
                end: FrameClockSync.time(for: 120, fps: 30),
                text: "Second"
            )
        ]
    }
}
