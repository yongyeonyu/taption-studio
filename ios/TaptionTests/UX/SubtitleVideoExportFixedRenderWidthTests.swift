import Foundation
import Testing
@testable import Taption

/// Owner (07-30, build 668 sweep): "자막 -> 렌더 너비는 항상 영상 크기에 맞추고
/// 해당 메뉴는 삭제하자" — the Render Width picker (Auto / HD / FHD / UHD) and
/// the "Current Video" info block are gone from the export tab, and every
/// subtitle-video export renders at the loaded video's own width.
///
/// The dangerous regression this suite guards against: deleting only the UI
/// while the export engine keeps honoring some stale width value. The width
/// here was per-open `@State` (never persisted), so the popup's fixed request
/// members plus the renderer plan are the complete width path.
struct SubtitleVideoExportFixedRenderWidthTests {
    /// The popup's export request is hard-wired to `.matchLoadedVideo` with no
    /// custom width — there is no remaining state that could select another
    /// width.
    @MainActor
    @Test func popupAlwaysRequestsTheLoadedVideoWidth() {
        let popup = SubtitleStylePopupView(
            settings: .desktopDefault,
            onCancel: {},
            onApply: { _ in }
        )
        #expect(popup.subtitleVideoExportFixedWidthMode == .matchLoadedVideo)
        #expect(popup.subtitleVideoExportFixedCustomWidth == nil)
    }

    /// End of the width path: a `.matchLoadedVideo` plan renders exactly at the
    /// loaded video width — including above FHD, since the paid app has no
    /// premium downscale on this path.
    @Test func matchLoadedVideoPlanRendersAtTheVideoWidth() throws {
        for videoWidth in [640, 1280, 1920, 3840] {
            let plan = try SubtitleVideoExportRenderer.makePlan(
                subtitles: [
                    SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Hello")
                ],
                settings: .desktopDefault,
                outputFormat: .mov,
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: videoWidth,
                sourceDisplayName: "clip.mp4",
                fallbackBaseName: "clip",
                fps: 30
            )
            #expect(plan.widthMode == .matchLoadedVideo)
            #expect(plan.renderWidth == videoWidth)
        }
    }

    /// Source-level pin: the export tab carries neither the width picker nor
    /// the "Current Video" block, and its one export request goes through the
    /// fixed members.
    @Test func exportTabSourceHasNoWidthPickerAndNoCurrentVideoBlock() throws {
        let source = try sourceFile(
            "Taption/UI/Release/SubtitleStylePanelView+Export.swift"
        )
        #expect(!source.contains("subtitleVideoExportWidthSelection"))
        #expect(!source.contains("exportWidthSelectionButton"))
        #expect(!source.contains("subtitleVideoExportRenderWidthTitle"))
        #expect(!source.contains("subtitleVideoExportCurrentVideoTitle"))
        #expect(!source.contains("currentVideoDisplayName"))
        #expect(!source.contains("currentVideoDetailText"))
        #expect(source.contains("subtitleVideoExportFixedWidthMode"))
        #expect(source.contains(".matchLoadedVideo"))
    }

    /// The old per-open selection enum is fully deleted, not orphaned.
    @Test func widthSelectionEnumIsDeleted() throws {
        let source = try sourceFile(
            "Taption/UI/Release/SubtitleStylePanelView.swift"
        )
        #expect(!source.contains("SubtitleVideoExportWidthSelection"))
    }

    // MARK: - Helpers

    private func repositoryIOSRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryIOSRoot().appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
