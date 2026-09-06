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
        // Owner 668 ("편집모드에서 키보드 위 마진 없애라"): the frames end exactly
        // on the keyboard top — 800 - 300 — instead of six points above it.
        #expect(layout.keyboardTopY == 500)
        #expect(layout.frameHeight == 400)
        #expect(layout.frameWidth == 1000)

        let touchpad = try #require(layout.slot(for: .touchpad))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let mainPlayback = try #require(layout.slot(for: .mainPlayback))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let zoomWidget = try #require(layout.slot(for: .zoomWidget))

        // Owner 2026-07-29 spec 1/5: no subtitle editor slot, and the touch
        // widget owns the full width below the stack.
        #expect(layout.slot(for: .subtitleEditor) == nil)
        #expect(touchpad.frame.isAlmostEqual(to: CGRect(x: 0, y: 332, width: 1000, height: 168)))
        #expect(touchpad.frame.maxY == layout.keyboardTopY)
        #expect(timelineStack.frame.maxY == touchpad.frame.minY)
        #expect(mainPlayback.frame.midX == touchpad.frame.midX)
        #expect(videoPlayer.frame.isAlmostEqual(
            to: CGRect(x: 0, y: 100, width: videoPlayer.frame.width, height: 232)
        ))
        #expect(specialButtons.frame.isAlmostEqual(to: CGRect(x: 900, y: 372, width: 100, height: 128)))
        #expect(zoomWidget.frame.isAlmostEqual(to: CGRect(x: 900, y: 332, width: 100, height: 40)))
    }

    @Test func landscapeEditingDefaultVideoSpansTheCompleteTimelineStack() throws {
        // Owner 07-19: in software-keyboard edit mode the video content and the
        // complete timeline stack share both their top and bottom guide lines.
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))
        let timelineStack = try #require(layout.slot(for: .timelineStack))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))
        let zoomWidget = try #require(layout.slot(for: .zoomWidget))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let touchpad = try #require(layout.slot(for: .touchpad))

        #expect(abs(videoPlayer.frame.maxY - timelineStack.frame.maxY) <= 0.001)
        #expect(videoPlayer.frame.minY == layout.frameTopY)
        #expect(abs(touchpad.frame.minY - timelineStack.frame.maxY) <= 0.001)
        #expect(abs(zoomWidget.frame.minY - timelineStack.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.minY - zoomWidget.frame.maxY) <= 0.001)
        #expect(abs(specialButtons.frame.maxY - layout.keyboardTopY) <= 0.001)
        #expect(layout.validatesNoOverlaps(
            allowingOverlapFor: [.touchpad, .mainPlayback, .timelineStack]
        ))
    }

    /// Owner spec 7: with no explicit source aspect the stage still defaults to a
    /// letterbox-free 16:9 sized to the timeline-stack height.
    @Test func landscapeEditingDefaultVideoIsSixteenByNineWithoutLetterbox() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))
        let video = try #require(layout.slot(for: .videoPlayer)?.frame)
        #expect(abs(video.width / video.height - 16.0 / 9.0) <= 0.001)
        #expect(abs(video.minX) <= 0.001)
    }

    /// Owner spec 6 vertical: the "ㄴ" drag moves the WHOLE segment cluster and
    /// the video with it, handing the reclaimed height to the touch widget.
    @Test func landscapeEditingStackBottomDragMovesClusterVideoAndTouchWidgetTogether() throws {
        let baseline = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300
        ))
        let baselineStack = try #require(baseline.slot(for: .timelineStack)?.frame)
        let baselineTouchpad = try #require(baseline.slot(for: .touchpad)?.frame)
        let draggedBottomY = baselineStack.maxY - 60

        let resized = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            timelineStackBottomY: draggedBottomY
        ))
        let resizedStack = try #require(resized.slot(for: .timelineStack)?.frame)
        let resizedVideo = try #require(resized.slot(for: .videoPlayer)?.frame)
        let resizedTouchpad = try #require(resized.slot(for: .touchpad)?.frame)
        let resizedZoom = try #require(resized.slot(for: .zoomWidget)?.frame)

        #expect(abs(resizedStack.maxY - draggedBottomY) <= 0.001)
        #expect(abs(resizedStack.height - (baselineStack.height - 60)) <= 0.001)
        #expect(abs(resizedVideo.maxY - resizedStack.maxY) <= 0.001)
        #expect(abs(resizedTouchpad.minY - resizedStack.maxY) <= 0.001)
        #expect(abs(resizedTouchpad.height - (baselineTouchpad.height + 60)) <= 0.001)
        #expect(abs(resizedZoom.minY - resizedStack.maxY) <= 0.001)
    }

    @Test func landscapeEditingKeepsPercentContractsAndFrameOrderStable() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383,
            videoStartX: -26
        ))

        #expect(layout.slots.map(\.kind) == EditorFrameLayout.landscapeEditingOrder)
        #expect(!EditorFrameLayout.landscapeEditingOrder.contains(.subtitleEditor))
        #expect(layout.slot(for: .touchpad)?.percentRect
            == EditorFramePercentRect(minX: -50, maxX: 50, minY: 0, maxY: 42))
        #expect(layout.slot(for: .timelineStack)?.percentRect
            == EditorFramePercentRect(minX: -26, maxX: 50, minY: 42, maxY: 100))
        #expect(layout.slot(for: .mainPlayback)?.percentRect
            == EditorFramePercentRect(minX: -20, maxX: 20, minY: 0, maxY: 18))
        #expect(layout.slot(for: .videoPlayer)?.percentRect
            == EditorFramePercentRect(minX: -50, maxX: -26, minY: 42, maxY: 100))
        #expect(layout.slot(for: .specialButtons)?.percentRect
            == EditorFramePercentRect(minX: 40, maxX: 50, minY: 0, maxY: 32))
        #expect(layout.slot(for: .zoomWidget)?.percentRect
            == EditorFramePercentRect(minX: 40, maxX: 50, minY: 32, maxY: 42))
    }

    /// Owner spec 8: the zoom/special column follows the shared
    /// `trackpadToolColumnSide` flip so the view-only subtitle overlay can be
    /// pinned to the other side.
    @Test func landscapeEditingControlColumnHonoursTheToolColumnFlip() throws {
        let trailing = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            controlColumnOnLeading: false
        ))
        let leading = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            controlColumnOnLeading: true
        ))
        let trailingSpecial = try #require(trailing.slot(for: .specialButtons)?.frame)
        let leadingSpecial = try #require(leading.slot(for: .specialButtons)?.frame)
        let trailingZoom = try #require(trailing.slot(for: .zoomWidget)?.frame)
        let leadingZoom = try #require(leading.slot(for: .zoomWidget)?.frame)

        #expect(trailingSpecial.maxX == 1000)
        #expect(leadingSpecial.minX == 0)
        #expect(trailingZoom.minX == trailingSpecial.minX)
        #expect(leadingZoom.minX == leadingSpecial.minX)
        #expect(trailingSpecial.width == leadingSpecial.width)
    }

    @Test func landscapeEditingTrailingEdgeWidensVideoWhileKeepingTheControlRailFixed() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -22
        ))

        let timeline = try #require(layout.slot(for: .timelineStack))
        let video = try #require(layout.slot(for: .videoPlayer))
        let special = try #require(layout.slot(for: .specialButtons))
        let zoom = try #require(layout.slot(for: .zoomWidget))
        #expect(video.frame.maxX == 280)
        #expect(timeline.frame.minX == video.frame.maxX)
        #expect(special.frame.minX == 900)
        #expect(zoom.frame.minX == special.frame.minX)
        #expect(special.frame.width == 100)
        #expect(zoom.frame.width == special.frame.width)
    }

    /// Owner spec 6 horizontal: "비디오의 가로폭 이상 늘릴 수 없음" — a drag past
    /// the letterbox-free width is refused.
    @Test func landscapeEditingHorizontalDragCannotExceedTheLetterboxFreeWidth() throws {
        let containerSize = CGSize(width: 1000, height: 800)
        let overDragged = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: containerSize,
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 45
        ))
        let video = try #require(overDragged.slot(for: .videoPlayer)?.frame)
        #expect(abs(video.width / video.height - 16.0 / 9.0) <= 0.001)
        #expect(video.maxX < containerSize.width)
    }

    @Test func landscapeEditingSubtitleEditorSlotIsGone() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: -30
        ))
        #expect(layout.slot(for: .subtitleEditor) == nil)
        let touchpad = try #require(layout.slot(for: .touchpad)?.frame)
        let video = try #require(layout.slot(for: .videoPlayer)?.frame)
        // The rail the panel used to occupy is now touch-widget area.
        #expect(touchpad.minX <= video.minX)
        #expect(touchpad.maxX >= video.maxX)
        #expect(touchpad.minY >= video.maxY - 0.001)
    }

    @Test func landscapeEditingMainPlaybackStaysCenteredOnTheFullWidthTouchpad() throws {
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
        let narrowTouchpad = try #require(narrowVideoLayout.slot(for: .touchpad)?.frame)
        let wideTouchpad = try #require(wideVideoLayout.slot(for: .touchpad)?.frame)

        #expect(widePlayback.midX == wideTouchpad.midX)
        #expect(narrowPlayback.midX == narrowTouchpad.midX)
        #expect(widePlayback.midX == 500)
        #expect(narrowPlayback.midX == 500)
        #expect(widePlayback.width == narrowPlayback.width)
        #expect(widePlayback.height == narrowPlayback.height)
    }

    @Test func landscapeEditingLoadedVideoWidthMatchesSourceAspectWithoutHiddenMenuRail() throws {
        let sourceAspectRatio: CGFloat = 16.0 / 9.0
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            sourceAspectRatio: sourceAspectRatio
        ))
        let video = try #require(layout.slot(for: .videoPlayer)?.frame)
        #expect(abs(video.width / video.height - sourceAspectRatio) <= 0.001)
        #expect(abs(video.minX) <= 0.001)
    }

    @Test func landscapeEditingVideoStartXClampsToUsableControlRail() {
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-60) == -45)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-45) == -45)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(-26) == -26)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(48) == -20)
        // Explicit ceiling overload: an aspect-derived maximum wins over the
        // legacy constant, and the minimum still floors the value.
        #expect(
            EditorFrameLayout.clampedLandscapeEditingVideoStartX(48, maximumVideoStartX: -9) == -9
        )
        #expect(
            EditorFrameLayout.clampedLandscapeEditingVideoStartX(-99, maximumVideoStartX: -9) == -45
        )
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
            keyboardHeight: 300,
            videoStartX: -26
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
        #expect(layout.validatesNoOverlaps(
            allowingOverlapFor: [.touchpad, .mainPlayback, .timelineStack, .videoPlayer]
        ))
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

    @Test func landscapeEditingKeepsTheCompleteKeyboardOccupiedHeight() {
        #expect(EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(from: 383) == 383)
        #expect(EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(from: 512) == 512)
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
