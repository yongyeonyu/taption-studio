import CoreGraphics
import Testing
@testable import Taption

struct EditorFrameLayoutTests {
    @Test func landscapeEditingConvertsNormalizedFrameSpaceToScreenRects() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))

        #expect(layout.frameTopY == 100)
        #expect(layout.keyboardTopY == 500)
        #expect(layout.frameHeight == 400)
        #expect(layout.frameWidth == 1000)

        let touchpad = try #require(layout.slot(for: .touchpad))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let subtitleEditor = try #require(layout.slot(for: .subtitleEditor))
        let mainPlayback = try #require(layout.slot(for: .mainPlayback))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let zoomWidget = try #require(layout.slot(for: .zoomWidget))

        #expect(touchpad.frame.isAlmostEqual(to: CGRect(x: 0, y: 380, width: 620, height: 120)))
        #expect(timelineStack.frame.isAlmostEqual(to: CGRect(x: 0, y: 180, width: 720, height: 200)))
        #expect(subtitleEditor.frame.isAlmostEqual(to: CGRect(x: 0, y: 100, width: 720, height: 80)))
        #expect(mainPlayback.frame.isAlmostEqual(to: CGRect(x: 260, y: 428, width: 480, height: 72)))
        #expect(videoPlayer.frame.isAlmostEqual(to: CGRect(x: 720, y: 100, width: 280, height: 156)))
        #expect(specialButtons.frame.isAlmostEqual(to: CGRect(x: 620, y: 420, width: 100, height: 80)))
        #expect(zoomWidget.frame.isAlmostEqual(to: CGRect(x: 620, y: 380, width: 100, height: 40)))
    }

    @Test func landscapeEditingAnchorsVideoBottomToClampedWaveformBottomNotFlatPercent() throws {
        // A short timeline stack drives `landscapeEditingWaveformHeight` into its
        // point clamp (the 72pt global-segment floor), so the rendered waveform
        // bottom no longer equals the flat 0.38 percent line. ui357-C requires
        // the video-widget bottom, the zoom cap top and the control-column top to
        // follow the REAL rendered line, not the copied fraction.
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 500
        ))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))
        let zoomWidget = try #require(layout.slot(for: .zoomWidget))
        let specialButtons = try #require(layout.slot(for: .specialButtons))

        let waveformBottomY = timelineStack.frame.minY
            + EditorFrameLayout.landscapeEditingWaveformHeight(
                forTimelineStackHeight: timelineStack.frame.height)
        // The clamp is genuinely engaged: the real bottom differs from the flat
        // 0.38 percent approximation this test guards against a regression to.
        let flatPercentBottomY = layout.keyboardTopY
            - (EditorFrameLayout.landscapeEditingSegmentStripTopY / 100) * layout.frameHeight
        #expect(abs(waveformBottomY - flatPercentBottomY) > 1)

        #expect(abs(videoPlayer.frame.maxY - waveformBottomY) <= 0.001)
        #expect(videoPlayer.frame.minY == layout.frameTopY)
        #expect(abs(zoomWidget.frame.minY - timelineStack.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.minY - zoomWidget.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.maxY - layout.keyboardTopY) <= 0.001)
        #expect(layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback, .timelineStack]))
    }

    @Test func landscapeEditingKeepsPercentContractsAndFrameOrderStable() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        #expect(layout.slots.map(\.kind) == EditorFrameLayout.landscapeEditingOrder)
        #expect(layout.slot(for: .touchpad)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 12, minY: 0, maxY: 30))
        #expect(layout.slot(for: .timelineStack)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 22, minY: 30, maxY: 80))
        #expect(layout.slot(for: .subtitleEditor)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 22, minY: 80, maxY: 100))
        #expect(layout.slot(for: .mainPlayback)?.percentRect == EditorFramePercentRect(minX: -24, maxX: 24, minY: 0, maxY: 18))
        #expect(layout.slot(for: .videoPlayer)?.percentRect == EditorFramePercentRect(minX: 22, maxX: 50, minY: 61, maxY: 100))
        #expect(layout.slot(for: .specialButtons)?.percentRect == EditorFramePercentRect(minX: 12, maxX: 22, minY: 0, maxY: 20))
        #expect(layout.slot(for: .zoomWidget)?.percentRect == EditorFramePercentRect(minX: 12, maxX: 22, minY: 20, maxY: 30))
    }

    @Test func landscapeEditingVideoStartXShrinksVideoWhileKeepingControlRailWidthFixed() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 34
        ))

        #expect(layout.slot(for: .timelineStack)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 34, minY: 30, maxY: 80))
        #expect(layout.slot(for: .subtitleEditor)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 34, minY: 80, maxY: 100))
        #expect(layout.slot(for: .mainPlayback)?.percentRect == EditorFramePercentRect(minX: -24, maxX: 24, minY: 0, maxY: 18))
        #expect(layout.slot(for: .videoPlayer)?.percentRect == EditorFramePercentRect(minX: 34, maxX: 50, minY: 61, maxY: 100))
        #expect(layout.slot(for: .specialButtons)?.percentRect == EditorFramePercentRect(minX: 24, maxX: 34, minY: 0, maxY: 20))
        #expect(layout.slot(for: .zoomWidget)?.percentRect == EditorFramePercentRect(minX: 24, maxX: 34, minY: 20, maxY: 30))

        #expect(layout.slot(for: .timelineStack)?.frame.isAlmostEqual(to: CGRect(x: 0, y: 180, width: 840, height: 200)) == true)
        #expect(layout.slot(for: .mainPlayback)?.frame.isAlmostEqual(to: CGRect(x: 260, y: 428, width: 480, height: 72)) == true)
        #expect(layout.slot(for: .videoPlayer)?.frame.isAlmostEqual(to: CGRect(x: 840, y: 100, width: 160, height: 156)) == true)
        #expect(layout.slot(for: .subtitleEditor)?.frame.isAlmostEqual(to: CGRect(x: 0, y: 100, width: 840, height: 80)) == true)
        #expect(layout.slot(for: .specialButtons)?.frame.isAlmostEqual(to: CGRect(x: 740, y: 420, width: 100, height: 80)) == true)

        #expect(layout.slot(for: .timelineStack)?.frame.maxX == layout.slot(for: .videoPlayer)?.frame.minX)
    }

    @Test func landscapeEditingSubtitleEditorStaysInsideTimelineColumn() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 34
        ))

        let subtitleEditor = try #require(layout.slot(for: .subtitleEditor))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))

        #expect(subtitleEditor.frame.maxX == timelineStack.frame.maxX)
        #expect(subtitleEditor.frame.maxX == videoPlayer.frame.minX)
    }

    @Test func landscapeEditingMainPlaybackStaysAtScreenCenterWhenVideoResizes() throws {
        let narrowVideoLayout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 34
        ))
        let wideVideoLayout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 10
        ))

        let narrowPlayback = try #require(narrowVideoLayout.slot(for: .mainPlayback)?.frame)
        let widePlayback = try #require(wideVideoLayout.slot(for: .mainPlayback)?.frame)

        #expect(widePlayback == narrowPlayback)
        #expect(widePlayback.midX == 500)
        #expect(narrowPlayback.midX == 500)
        #expect(widePlayback.width == narrowPlayback.width)
        #expect(widePlayback.height == narrowPlayback.height)
    }

    @Test func landscapeEditingLoadedVideoWidthMatchesSourceAspectBelowMenuRail() throws {
        let sourceAspectRatio: CGFloat = 16.0 / 9.0
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            sourceAspectRatio: sourceAspectRatio
        ))
        let video = try #require(layout.slot(for: .videoPlayer)?.frame)
        let displayHeight = video.height - EditorTopChromePresentation.compactTopMenuBarHeight

        #expect(video.width < EditorFrameLayout.landscapeEditingVideoCompactWidthThreshold)
        #expect(abs(video.width / displayHeight - sourceAspectRatio) <= 0.001)
        #expect(abs(video.maxX - 1000) <= 0.001)
    }

    @Test func landscapeEditingVideoStartXClampsToUsableControlRail() {
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(2) == 22)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(18) == 22)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(22) == 22)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(48) == 44)
    }

    @Test func landscapeEditingVideoStartXRoundTripsPadLandscapePreference() throws {
        let preference = EditorWidgetLayoutPreference(
            subtitleWidthFraction: 0.68,
            topHeightFraction: 0.43
        )
        let layout = try #require(
            EditorWidgetLayoutBuilder.padLandscapeLayout(
                for: CGSize(width: 1366, height: 1024),
                layoutPreference: preference
            )
        )

        let videoStartX = EditorFrameLayout.landscapeEditingVideoStartX(from: layout)
        let mappedPreference = EditorFrameLayout.padLandscapePreference(
            forLandscapeEditingVideoStartX: videoStartX,
            layout: layout
        )

        #expect(abs(mappedPreference.subtitleWidthFraction - preference.subtitleWidthFraction) < 0.001)
        #expect(mappedPreference.topHeightFraction == preference.topHeightFraction)
    }

    @Test func landscapeEditingVideoHandleTouchTargetCoversVisibleLShape() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))
        let videoSlot = try #require(layout.slot(for: .videoPlayer))
        let videoFrame = videoSlot.frame
        let visibleCornerTarget = EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
            videoFrame: videoFrame
        )
        let touchFrame = EditorLayoutLHandleTouchTarget.landscapeEditingFrame(
            anchoredAt: visibleCornerTarget,
            containerSize: layout.containerSize
        )
        let visibleCorner = EditorLayoutLHandleTouchTarget.visibleCorner(
            inTouchTargetFrame: touchFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let verticalStrokePoint = EditorLayoutLHandleTouchTarget.verticalStrokeProbePoint(
            inTouchTargetFrame: touchFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let horizontalStrokePoint = EditorLayoutLHandleTouchTarget.horizontalStrokeProbePoint(
            inTouchTargetFrame: touchFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let outsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let outsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let targetVideoStartXUnclamped = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
            startVideoStartX: videoSlot.percentRect.minX,
            translationX: 48,
            frameWidth: layout.frameWidth
        )
        let targetVideoStartX = EditorFrameLayout.clampedLandscapeEditingVideoStartX(
            targetVideoStartXUnclamped
        )

        #expect(visibleCorner == visibleCornerTarget)
        #expect(visibleCorner.y == videoFrame.maxY)
        #expect(touchFrame.contains(visibleCorner))
        #expect(touchFrame.contains(verticalStrokePoint))
        #expect(touchFrame.contains(horizontalStrokePoint))
        #expect(!touchFrame.contains(outsideLeadingPoint))
        #expect(!touchFrame.contains(outsideTrailingPoint))
        #expect(targetVideoStartX > videoSlot.percentRect.minX)
        #expect(targetVideoStartX == targetVideoStartXUnclamped)
        #expect(touchFrame.minX < videoFrame.minX)
        #expect(touchFrame.minY < videoFrame.maxY)
        #expect(touchFrame.maxX > videoFrame.minX)
    }

    @Test func landscapeEditingFramesAllowPlaybackAndTrailingControlsToOverlayTimelineHost() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        #expect(!layout.validatesNoOverlaps())
        #expect(layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback, .timelineStack]))
    }

    @Test func landscapeEditingRequiresVisibleKeyboardFrameSpace() {
        #expect(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 80
        ) == nil)
        #expect(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 800,
            keyboardHeight: 300
        ) == nil)
    }
}

private extension CGRect {
    func isAlmostEqual(to other: CGRect, accuracy: CGFloat = 0.0001) -> Bool {
        abs(origin.x - other.origin.x) <= accuracy
            && abs(origin.y - other.origin.y) <= accuracy
            && abs(width - other.width) <= accuracy
            && abs(height - other.height) <= accuracy
    }
}
