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
        #expect(timelineStack.frame.isAlmostEqual(to: CGRect(x: 0, y: 180, width: 620, height: 200)))
        #expect(subtitleEditor.frame.isAlmostEqual(to: CGRect(x: 0, y: 100, width: 720, height: 80)))
        #expect(mainPlayback.frame.isAlmostEqual(to: CGRect(x: 380, y: 428, width: 240, height: 72)))
        #expect(videoPlayer.frame.isAlmostEqual(to: CGRect(x: 720, y: 100, width: 280, height: 400)))
        #expect(specialButtons.frame.isAlmostEqual(to: CGRect(x: 620, y: 220, width: 100, height: 280)))
        #expect(zoomWidget.frame.isAlmostEqual(to: CGRect(x: 620, y: 180, width: 100, height: 40)))
    }

    @Test func landscapeEditingKeepsPercentContractsAndFrameOrderStable() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        #expect(layout.slots.map(\.kind) == EditorFrameLayout.landscapeEditingOrder)
        #expect(layout.slot(for: .touchpad)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 12, minY: 0, maxY: 30))
        #expect(layout.slot(for: .timelineStack)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 12, minY: 30, maxY: 80))
        #expect(layout.slot(for: .subtitleEditor)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 22, minY: 80, maxY: 100))
        #expect(layout.slot(for: .mainPlayback)?.percentRect == EditorFramePercentRect(minX: -12, maxX: 12, minY: 0, maxY: 18))
        #expect(layout.slot(for: .videoPlayer)?.percentRect == EditorFramePercentRect(minX: 22, maxX: 50, minY: 0, maxY: 100))
        #expect(layout.slot(for: .specialButtons)?.percentRect == EditorFramePercentRect(minX: 12, maxX: 22, minY: 0, maxY: 70))
        #expect(layout.slot(for: .zoomWidget)?.percentRect == EditorFramePercentRect(minX: 12, maxX: 22, minY: 70, maxY: 80))
    }

    @Test func landscapeEditingVideoStartXShrinksVideoWhileKeepingControlRailWidthFixed() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 34
        ))

        #expect(layout.slot(for: .timelineStack)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 24, minY: 30, maxY: 80))
        #expect(layout.slot(for: .subtitleEditor)?.percentRect == EditorFramePercentRect(minX: -50, maxX: 34, minY: 80, maxY: 100))
        #expect(layout.slot(for: .mainPlayback)?.percentRect == EditorFramePercentRect(minX: -12, maxX: 12, minY: 0, maxY: 18))
        #expect(layout.slot(for: .videoPlayer)?.percentRect == EditorFramePercentRect(minX: 34, maxX: 50, minY: 0, maxY: 100))
        #expect(layout.slot(for: .specialButtons)?.percentRect == EditorFramePercentRect(minX: 24, maxX: 34, minY: 0, maxY: 70))
        #expect(layout.slot(for: .zoomWidget)?.percentRect == EditorFramePercentRect(minX: 24, maxX: 34, minY: 70, maxY: 80))

        #expect(layout.slot(for: .timelineStack)?.frame.isAlmostEqual(to: CGRect(x: 0, y: 180, width: 740, height: 200)) == true)
        #expect(layout.slot(for: .mainPlayback)?.frame.isAlmostEqual(to: CGRect(x: 380, y: 428, width: 240, height: 72)) == true)
        #expect(layout.slot(for: .videoPlayer)?.frame.isAlmostEqual(to: CGRect(x: 840, y: 100, width: 160, height: 400)) == true)
        #expect(layout.slot(for: .subtitleEditor)?.frame.isAlmostEqual(to: CGRect(x: 0, y: 100, width: 840, height: 80)) == true)
        #expect(layout.slot(for: .specialButtons)?.frame.isAlmostEqual(to: CGRect(x: 740, y: 220, width: 100, height: 280)) == true)
    }

    @Test func landscapeEditingVideoStartXShiftsPlaybackLeftBeforeRailOverlap() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1000, height: 800),
            topReservedHeight: 100,
            keyboardHeight: 300,
            videoStartX: 10
        ))
        let mainPlayback = try #require(layout.slot(for: .mainPlayback))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))

        #expect(mainPlayback.percentRect == EditorFramePercentRect(minX: -24, maxX: 0, minY: 0, maxY: 18))
        #expect(mainPlayback.frame.isAlmostEqual(to: CGRect(x: 260, y: 428, width: 240, height: 72)))
        #expect(mainPlayback.frame.maxX <= specialButtons.frame.minX)
        #expect(mainPlayback.frame.maxX <= videoPlayer.frame.minX)
    }

    @Test func landscapeEditingVideoStartXClampsToUsableControlRail() {
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(2) == 10)
        #expect(EditorFrameLayout.clampedLandscapeEditingVideoStartX(18) == 18)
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

    @Test func landscapeEditingFramesOnlyAllowPlaybackToOverlapCenter() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        #expect(!layout.validatesNoOverlaps())
        #expect(layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback]))
    }

    @Test func landscapeEditingSmallerAndLargerIPadsKeepKeyboardEdgeContracts() throws {
        let air11Layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1180, height: 820),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))
        let proLayout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1366, height: 1024),
            topReservedHeight: 102,
            keyboardHeight: 383
        ))

        let airMainPlayback = try #require(air11Layout.slot(for: .mainPlayback))
        let airSpecialButtons = try #require(air11Layout.slot(for: .specialButtons))
        let proMainPlayback = try #require(proLayout.slot(for: .mainPlayback))
        let proSpecialButtons = try #require(proLayout.slot(for: .specialButtons))

        #expect(airMainPlayback.frame.maxY == air11Layout.keyboardTopY)
        #expect(airSpecialButtons.frame.maxY == air11Layout.keyboardTopY)
        #expect(proMainPlayback.frame.maxY == proLayout.keyboardTopY)
        #expect(proSpecialButtons.frame.maxY == proLayout.keyboardTopY)

        #expect(airMainPlayback.frame.height < proMainPlayback.frame.height)
        #expect(airSpecialButtons.frame.height < proSpecialButtons.frame.height)
        #expect(air11Layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback]))
        #expect(proLayout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback]))
    }

    @Test func landscapeEditingFullKeyboardFrameKeepsOriginAboveSimulatorKeyboardChrome() throws {
        let layout = try #require(EditorFrameLayout.landscapeEditing(
            containerSize: CGSize(width: 1180, height: 820),
            topReservedHeight: 102,
            keyboardHeight: EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(from: 463)
        ))
        let mainPlayback = try #require(layout.slot(for: .mainPlayback))
        let specialButtons = try #require(layout.slot(for: .specialButtons))
        let videoPlayer = try #require(layout.slot(for: .videoPlayer))

        #expect(layout.keyboardTopY == 357)
        #expect(mainPlayback.frame.maxY == layout.keyboardTopY)
        #expect(specialButtons.frame.maxY == layout.keyboardTopY)
        #expect(videoPlayer.frame.maxY == layout.keyboardTopY)
        #expect(mainPlayback.frame.midX == layout.frameWidth / 2)
        #expect(layout.validatesNoOverlaps(allowingOverlapFor: [.mainPlayback]))
    }

    @Test func landscapeEditingVisibleKeyboardHeightKeepsFullKeyboardFrame() {
        #expect(EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(from: 383) == 383)
        #expect(EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(from: 463) == 463)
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
