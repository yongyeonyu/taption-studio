import CoreGraphics
import Testing
@testable import Taption

struct PopupMenuLayoutTests {
    @Test func footerMenuFitsAboveItsSourceWithoutCoveringTheOutputButton() {
        let viewport = CGRect(x: 0, y: 24, width: 1366, height: 972)
        let source = CGRect(x: 20, y: 918, width: 86, height: 44)
        let frame = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: source, preferredWidth: 300, contentHeight: 96
        )
        #expect(viewport.contains(frame))
        #expect(frame.maxY < source.minY)
        #expect(frame.minX == source.minX)
        #expect(frame.width == 300)
    }

    @Test func upperRightMenuOpensBelowAndKeepsTheCloseButtonInsideTheViewport() {
        let viewport = CGRect(x: 0, y: 24, width: 393, height: 800)
        let source = CGRect(x: 349, y: 70, width: 44, height: 44)
        let frame = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: source, preferredWidth: 300, contentHeight: 96
        )
        #expect(viewport.contains(frame))
        #expect(frame.minY > source.maxY)
        #expect(frame.maxX < viewport.maxX)
        #expect(frame.height == TaptionPopupMenuLayout.headerHeight + 96)
    }

    @Test func longChoiceListGetsABoundedScrollableBodyOnALandscapePhone() {
        let viewport = CGRect(x: 59, y: 0, width: 734, height: 372)
        let source = CGRect(x: 360, y: 290, width: 140, height: 44)
        let short = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: source, preferredWidth: 300, contentHeight: 48
        )
        let long = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: source, preferredWidth: 300, contentHeight: 3000
        )
        #expect(viewport.contains(long))
        #expect(long.maxY < source.minY)
        #expect(long.height > short.height)
        #expect(long.height < TaptionPopupMenuLayout.headerHeight + 3000)
        #expect(long.height > TaptionPopupMenuLayout.headerHeight)
    }

    @Test func wideAvatarMenuShrinksToThePortraitPhoneWidth() {
        let viewport = CGRect(x: 0, y: 62, width: 320, height: 620)
        let frame = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: nil, preferredWidth: 496, contentHeight: 424
        )
        #expect(viewport.contains(frame))
        #expect(frame.width < 320)
        #expect(frame.minX > 0)
        #expect(frame.maxX < 320)
    }

    @Test func staleOffscreenSourceFallsBackToTheBottomCard() {
        let viewport = CGRect(x: 0, y: 24, width: 768, height: 970)
        let stale = CGRect(x: 2000, y: 2000, width: 44, height: 44)
        let expected = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: nil, preferredWidth: 300, contentHeight: 96
        )
        let actual = TaptionPopupMenuLayout.frame(
            viewport: viewport, source: stale, preferredWidth: 300, contentHeight: 96
        )
        #expect(actual == expected)
        #expect(viewport.contains(actual))
    }
}
