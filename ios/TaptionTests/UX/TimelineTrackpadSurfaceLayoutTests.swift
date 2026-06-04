import CoreGraphics
import Testing
@testable import Taption

struct TimelineTrackpadSurfaceLayoutTests {
    @Test func specialAreaSitsUnderZoomToolbarInRightControlColumn() {
        let layout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 360, height: 140))
        let availableSpecialAreaHeight = 140
            - TimelineTrackpadSurfaceLayout.controlColumnTopInset
            - TimelineTrackpadSurfaceLayout.toolButtonSize
            - TimelineTrackpadSurfaceLayout.controlColumnSpacing
            - TimelineTrackpadSurfaceLayout.specialAreaBottomInset

        #expect(layout.zoomToolbarFrame.width == TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.specialAreaFrame.width == layout.zoomToolbarFrame.width)
        #expect(layout.specialAreaFrame.minY >= layout.zoomToolbarFrame.maxY)
        #expect(layout.mainTrackpadSize.width == 360 - TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.dividerFrame == .zero)
        #expect(layout.specialAreaFrame.height == availableSpecialAreaHeight)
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

    @Test func onlyOneFrameScaleTriangleUsesFluorescentRedGlyph() {
        #expect(
            TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .oneFrameScale)
                == TrackpadZoomToolGlyphColorPolicy.fluorescentRed
        )
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .zoomIn) == nil)
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .zoomOut) == nil)
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .fitTimeline) == nil)
    }

    @Test func speechPanelWidthStaysBetweenSpecialAreaBaselineAndMainTrackpadCap() {
        #expect(
            TimelineTrackpadControlColumnPolicy.speechPanelWidth(
                specialAreaWidth: 88,
                mainTrackpadWidth: 420
            ) == 170
        )
        #expect(
            TimelineTrackpadControlColumnPolicy.speechPanelWidth(
                specialAreaWidth: 220,
                mainTrackpadWidth: 180
            ) == 170
        )
    }

    @Test func trackpadSpecialModeUsesPlaybackUnlessVoiceScriptSurfaceIsActive() {
        #expect(
            TimelineTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: false,
                isVoiceSessionRecording: false
            ) == .playback
        )
        #expect(
            TimelineTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: true,
                isVoiceSessionRecording: true
            ) == .script(isRecording: true)
        )
    }

    @Test func trackpadControlColumnSidePolicyMirrorsStoredPreference() {
        #expect(
            TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .left
            )
        )
        #expect(
            !TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .right
            )
        )
    }
}
