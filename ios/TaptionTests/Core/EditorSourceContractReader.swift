import Foundation

/// Reads logical editor owners for source-contract tests after large SwiftUI
/// surfaces are split into focused files. Tests can keep asserting one owner
/// contract without depending on the physical fragment that holds each symbol.
nonisolated enum EditorSourceContractReader {
    private static let timelineHostEntry =
        "Taption/UI/Release/TimelineTrackHostView.swift"
    private static let subtitleFrameTrackEntry =
        "Taption/UI/Release/SubtitleFrameTrackView.swift"

    private static let timelineHostFiles = [
        "Taption/UI/Release/TimelinePinchSurfaceCoordinator.swift",
        "Taption/UI/Release/TimelineRetainedContentHost.swift",
        "Taption/UI/Release/TimelineRetainedLaneFrameSyncLedger.swift",
        "Taption/UI/Release/TimelineRetainedLaneResidencyProbe.swift",
        "Taption/UI/Release/TimelineClipSurfaceHostView.swift",
        "Taption/UI/Release/TimelineSegmentSurfaceHostView.swift",
        "Taption/UI/Release/TimelineSegmentSurfaceHostUIView+SegmentNode.swift",
        "Taption/UI/Release/TimelineSegmentSurfaceHostUIView+DensityStripNode.swift",
        "Taption/UI/Release/TimelineTrackHostAccessibility.swift",
        "Taption/UI/Release/TimelineTrackHostDisplayProjection.swift",
        "Taption/UI/Release/TimelineTrackHostInputRouting.swift",
        "Taption/UI/Release/TimelineTrackHostLayout.swift",
        timelineHostEntry,
    ]

    private static let subtitleFrameTrackFiles = [
        subtitleFrameTrackEntry,
        "Taption/UI/Release/SubtitleFrameTrackSupport.swift",
        "Taption/UI/Release/SubtitleFrameTrackView+Interaction.swift",
    ]

    static func read(_ relativePath: String) throws -> String {
        let paths: [String]
        switch relativePath {
        case timelineHostEntry:
            paths = timelineHostFiles
        case subtitleFrameTrackEntry:
            paths = subtitleFrameTrackFiles
        default:
            paths = [relativePath]
        }
        return try paths.map(readSingleFile).joined(separator: "\n")
    }

    static func timelineHostSources() throws -> String {
        try read(timelineHostEntry)
    }

    static func subtitleFrameTrackSources() throws -> String {
        try read(subtitleFrameTrackEntry)
    }

    private static func readSingleFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
