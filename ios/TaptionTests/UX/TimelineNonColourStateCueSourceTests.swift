import Foundation
import Testing

/// UXD015H cues 3 and 5: SwiftUI and retained renderers read one policy.
struct TimelineNonColourStateCueSourceTests {
    private static let releaseRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Taption/UI/Release")

    private static func source(_ name: String) throws -> String {
        try String(contentsOf: releaseRoot.appendingPathComponent(name), encoding: .utf8)
    }

    @Test func silencePlusRenderersReadTheSharedWeightPolicy() throws {
        let swiftUI = try Self.source("SegmentTimelineBlockView.swift")
        let retained = try Self.source("TimelineSegmentSurfaceHostView.swift")
            + Self.source("TimelineSegmentSurfaceHostUIView+SegmentNode.swift")
        #expect(swiftUI.components(separatedBy: "TimelineSilenceAddGlyphCuePolicy").count - 1 >= 4)
        #expect(!swiftUI.contains("size: 28,"))
        #expect(retained.contains(".weight(isActive: highlighted).uiFontWeight"))
    }

    @Test func markerSurfacesReadTheSharedKindCuePolicy() throws {
        #expect(try Self.source("TimelineClipSurfaceHostView.swift").contains("TimelineMarkerKindCuePolicy.pennantPath"))
        #expect(try Self.source("SubtitleGlobalCanvasView.swift").contains("TimelineMarkerKindCuePolicy.pennantPath"))
        #expect(try Self.source("WaveformPanelView.swift").contains("contentKind: marker.contentKind"))
        for file in ["TimelineRulerView.swift", "SubtitleEditorRowComponents.swift",
                     "TimelineMarkerMemoPopupView.swift", "PlayheadKnobActionPopupView.swift"] {
            #expect(try Self.source(file).contains("TimelineMarkerKindCueBadge("), "\(file)")
        }
    }
}
