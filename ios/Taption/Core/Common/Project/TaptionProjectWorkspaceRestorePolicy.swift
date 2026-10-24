import Foundation
import FinalierProjectFormatKit

nonisolated enum TaptionProjectWorkspaceRestorePolicy {
    nonisolated static func selectedSubtitleID(
        workspace: TaptionEditEnvironment.WorkspaceState?,
        subtitles: [SubtitleSegment],
        fps: Double,
        fallbackPlayheadFrame: Int?
    ) -> UUID? {
        let realSubtitles = subtitles.filter { !$0.isGap }
        guard !realSubtitles.isEmpty else { return nil }

        if let rawID = workspace?.selectedSubtitleID ?? workspace?.subtitleListAnchorID,
           let id = UUID(uuidString: rawID),
           realSubtitles.contains(where: { $0.id == id }) {
            return id
        }

        let anchorFrame = workspace?.selectedSubtitleAnchorFrame
            ?? workspace?.subtitleListAnchorFrame
            ?? fallbackPlayheadFrame
        guard let anchorFrame else { return nil }

        let ranges = realSubtitles.map { subtitle in
            (
                subtitle: subtitle,
                range: FrameClockSync.segmentFrameRange(for: subtitle, fps: fps)
            )
        }
        if let containing = ranges.first(where: { $0.range.contains(anchorFrame) }) {
            return containing.subtitle.id
        }
        return ranges.min { lhs, rhs in
            abs(lhs.range.lowerBound - anchorFrame) < abs(rhs.range.lowerBound - anchorFrame)
        }?.subtitle.id
    }

    nonisolated static func zoomScale(
        workspace: TaptionEditEnvironment.WorkspaceState?
    ) -> Double {
        let value = workspace?.timelineZoomScale ?? 1
        guard value.isFinite else { return 1 }
        return min(4_800, max(1, value))
    }

    nonisolated static func viewportContentOffsetX(
        workspace: TaptionEditEnvironment.WorkspaceState?
    ) -> Double {
        guard let value = workspace?.timelineViewportContentOffsetX, value.isFinite else { return 0 }
        return value
    }

    nonisolated static func editTarget(
        workspace: TaptionEditEnvironment.WorkspaceState?
    ) -> TimelineSliceEditTarget {
        workspace?.lastEditingTarget
            .flatMap(TimelineSliceEditTarget.init(rawValue:))
            ?? .subtitle
    }
}
