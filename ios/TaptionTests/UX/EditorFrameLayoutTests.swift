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
        #expect(layout.keyboardTopY == 494)
        #expect(layout.frameHeight == 394)
        #expect(layout.frameWidth == 1000)

        let touchpad = try #require(layout.slot(for: .touchpad))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let subtitleEditor = try #require(layout.slot(for: .subtitleEditor))
        let mainPlayback = try #require(layout.slot(for: .mainPlayback))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let zoomWidget = try #require(layout.slot(for: .zoomWidget))

        #expect(touchpad.frame.isAlmostEqual(to: CGRect(x: 240, y: 328.52, width: 660, height: 165.48)))
        #expect(timelineStack.frame.isAlmostEqual(to: CGRect(x: 240, y: 100, width: 760, height: 228.52)))
        #expect(subtitleEditor.frame.isAlmostEqual(to: CGRect(x: 0, y: 186.8376, width: 240, height: 307.1624)))
        #expect(mainPlayback.frame.isAlmostEqual(to: CGRect(x: 300, y: 423.08, width: 400, height: 70.92)))
        #expect(videoPlayer.frame.isAlmostEqual(to: CGRect(x: 0, y: 100, width: 240, height: 86.8376)))
        #expect(specialButtons.frame.isAlmostEqual(to: CGRect(x: 900, y: 367.92, width: 100, height: 126.08)))
        #expect(zoomWidget.frame.isAlmostEqual(to: CGRect(x: 900, y: 328.52, width: 100, height: 39.4)))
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
        #expect(abs(videoPlayer.frame.maxY - waveformBottomY) <= 0.001)
        #expect(videoPlayer.frame.minY == layout.frameTopY)
        #expect(abs(try #require(layout.slot(for: .subtitleEditor)).frame.minY - waveformBottomY) <= 0.001)
        #expect(abs(zoomWidget.frame.minY - timelineStack.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.minY - zoomWidget.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.maxY - layout.keyboardTopY) <= 0.001)
        #expect(layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback, .timelineStack]))
    }

    @Test func landscapeEditingVideoBottomDragGrowsVideoAndShrinksEditor() throws {
        let baseline = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))
        let baselineVideo = try #require(baseline.slot(for: .videoPlayer)?.frame)
        let baselineEditor = try #require(baseline.slot(for: .subtitleEditor)?.frame)
        let draggedBottomY = baselineVideo.maxY + 60
        let resized = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoBottomY: draggedBottomY
        ))
        let resizedVideo = try #require(resized.slot(for: .videoPlayer)?.frame)
        let resizedEditor = try #require(resized.slot(for: .subtitleEditor)?.frame)

        #expect(abs(resizedVideo.maxY - draggedBottomY) <= 0.001)
        #expect(resizedVideo.height == baselineVideo.height + 60)
        #expect(resizedEditor.minY == resizedVideo.maxY)
        #expect(resizedEditor.height == baselineEditor.height - 60)
        #expect(resizedEditor.maxY == baselineEditor.maxY)
    }

    @Test func landscapeEditingKeepsPercentContractsAndFrameOrderStable() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        #expect(layout.slots.map(\.kind) == EditorFrameLayout.landscapeEditingOrder)
        #expect(layout.slot(for: .touchpad)?.percentRect == EditorFramePercentRect(minX: -26, maxX: 40, minY: 0, maxY: 42))
        #expect(layout.slot(for: .timelineStack)?.percentRect == EditorFramePercentRect(minX: -26, maxX: 50, minY: 42, maxY: 100))
        let subtitleEditorPercent = try #require(layout.slot(for: .subtitleEditor)?.percentRect)
        #expect(subtitleEditorPercent.minX == -50)
        #expect(subtitleEditorPercent.maxX == -26)
        #expect(subtitleEditorPercent.minY == 0)
        #expect(abs(subtitleEditorPercent.maxY - 77.96) <= 0.0001)
        #expect(layout.slot(for: .mainPlayback)?.percentRect == EditorFramePercentRect(minX: -20, maxX: 20, minY: 0, maxY: 18))
        let videoPlayerPercent = try #require(layout.slot(for: .videoPlayer)?.percentRect)
        #expect(videoPlayerPercent.minX == -50)
        #expect(videoPlayerPercent.maxX == -26)
        #expect(abs(videoPlayerPercent.minY - 77.96) <= 0.0001)
        #expect(videoPlayerPercent.maxY == 100)
        #expect(layout.slot(for: .specialButtons)?.percentRect == EditorFramePercentRect(minX: 40, maxX: 50, minY: 0, maxY: 32))
        #expect(layout.slot(for: .zoomWidget)?.percentRect == EditorFramePercentRect(minX: 40, maxX: 50, minY: 32, maxY: 42))
    }

    @Test func landscapeEditingTrailingEdgeWidensVideoAndEditorWhileKeepingRightControlRailFixed() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -22
        ))

        let timeline = try #require(layout.slot(for: .timelineStack))
        let editor = try #require(layout.slot(for: .subtitleEditor))
        let video = try #require(layout.slot(for: .videoPlayer))
        let special = try #require(layout.slot(for: .specialButtons))
        let zoom = try #require(layout.slot(for: .zoomWidget))
        #expect(video.frame.maxX == 280)
        #expect(editor.frame.maxX == video.frame.maxX)
        #expect(timeline.frame.minX == video.frame.maxX)
        #expect(special.frame.minX == 900)
        #expect(zoom.frame.minX == special.frame.minX)
        #expect(special.frame.width == 100)
    }

    @Test func landscapeEditingSubtitleEditorStaysInsideTimelineColumn() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -30
        ))

        let subtitleEditor = try #require(layout.slot(for: .subtitleEditor))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))

        #expect(subtitleEditor.frame.maxX == timelineStack.frame.minX)
        #expect(subtitleEditor.frame.maxX == videoPlayer.frame.maxX)
        #expect(subtitleEditor.frame.minX == videoPlayer.frame.minX)
    }

    @Test func landscapeEditingMainPlaybackStaysAtScreenCenterWhenVideoResizes() throws {
        let narrowVideoLayout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -40
        ))
        let wideVideoLayout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -20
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
        #expect(abs(video.minX) <= 0.001)
    }

    @Test func landscapeEditingVideoStartXClampsToUsableControlRail() {
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-60) == -45)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-45) == -45)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-26) == -26)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(48) == -20)
    }

    @Test func landscapeEditingDefaultTrailingEdgeDoesNotInheritNormalModeSplit() throws {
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
        #expect(videoStartX == EditorFrameLayout.landscapeEditingDefaultVideoStartX)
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
        let visibleCorner = CGPoint(
            x: touchFrame.minX + EditorLayoutLHandleTouchTarget.landscapeEditingCornerPoint.x,
            y: touchFrame.minY + EditorLayoutLHandleTouchTarget.landscapeEditingCornerPoint.y
        )
        let verticalStrokePoint = CGPoint(
            x: visibleCorner.x,
            y: visibleCorner.y - 16
        )
        let horizontalStrokePoint = CGPoint(
            x: visibleCorner.x - 16,
            y: visibleCorner.y
        )
        let outsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let outsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let targetVideoStartXUnclamped = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
            startVideoStartX: videoSlot.percentRect.maxX,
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
        #expect(targetVideoStartX > videoSlot.percentRect.maxX)
        #expect(targetVideoStartX < targetVideoStartXUnclamped)
        #expect(targetVideoStartX == EditorFrameLayout.landscapeEditingMaximumVideoStartX)
        #expect(touchFrame.minX < videoFrame.maxX)
        #expect(touchFrame.minY < videoFrame.maxY)
        #expect(touchFrame.maxX > videoFrame.maxX)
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
