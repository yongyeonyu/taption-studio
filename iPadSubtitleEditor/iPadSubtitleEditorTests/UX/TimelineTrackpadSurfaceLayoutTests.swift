import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct TimelineTrackpadSurfaceLayoutTests {
    @Test func specialAreaSitsUnderZoomToolbarInRightControlColumn() {
        let layout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 360, height: 140))

        #expect(layout.zoomToolbarFrame.width == TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.specialAreaFrame.width == layout.zoomToolbarFrame.width)
        #expect(layout.specialAreaFrame.minY >= layout.zoomToolbarFrame.maxY)
        #expect(layout.mainTrackpadSize.width == 360 - TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.dividerFrame == .zero)
        #expect(layout.specialAreaFrame.height >= TimelineTrackpadSurfaceLayout.minimumSpecialAreaHeight)
        #expect(
            layout.specialAreaFrame.height / CGFloat(TimelineTrackpadSurfaceLayout.specialAreaRowCount) >= 20
        )
    }

    @Test func controlColumnStillLeavesMainTrackpadOnSmallerWidths() {
        let layout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 240, height: 84))

        #expect(layout.controlColumnFrame.width <= TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.specialAreaFrame.width == layout.controlColumnFrame.width)
        #expect(layout.mainTrackpadSize.width >= TimelineTrackpadSurfaceLayout.minimumMainTrackpadWidth)
    }
}
