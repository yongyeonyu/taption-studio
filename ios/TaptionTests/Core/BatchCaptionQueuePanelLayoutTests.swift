import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct BatchCaptionQueuePanelLayoutTests {
    private let container = CGRect(x: 100, y: 700, width: 900, height: 300)
    private func resolve(_ bars: [CGRect] = [], trailing: Bool = false, collapsed: Bool = false,
                         in bounds: CGRect? = nil, column: CGFloat = 80) -> BatchCaptionQueuePanelLayout {
        BatchCaptionQueuePanelLayout.resolve(container: bounds ?? container, transportFrames: bars,
            controlColumnWidth: column, prefersTrailing: trailing, isCollapsed: collapsed,
            gap: 8, minimumTouchHeight: 44)
    }

    @Test func measuredTransportHeightAndBothSidesStayClear() {
        let bar = CGRect(x: 450, y: 700, width: 260, height: 58)
        for trailing in [false, true] {
            let result = resolve([bar], trailing: trailing, collapsed: true)
            #expect(!result.frame.isEmpty)
            #expect(result.frame.height == 58)
            #expect(container.contains(result.frame))
            #expect(!result.frame.intersects(bar.insetBy(dx: -8, dy: -8)))
            #expect(trailing ? result.frame.minX > bar.maxX : result.frame.maxX < bar.minX)
            let freeMinX = trailing ? bar.maxX + 8 : container.minX
            let freeMaxX = trailing ? container.maxX : bar.minX - 8
            #expect(result.frame.minX - freeMinX == freeMaxX - result.frame.maxX)
        }
    }

    @Test func queueCardHasEqualHorizontalMarginsInsideAvailableRegion() {
        let bounds = CGRect(x: 100, y: 700, width: 900, height: 600)
        let bar = CGRect(x: 450, y: 700, width: 260, height: 58)
        for portrait in [false, true] {
            for collapsed in [false, true] {
                let layout = BatchCaptionQueuePanelLayout.resolve(
                    container: bounds,
                    transportFrames: portrait ? [bar] : [],
                    controlColumnWidth: 0,
                    prefersTrailing: false,
                    isCollapsed: collapsed,
                    prefersWideRows: portrait,
                    gap: 8,
                    minimumTouchHeight: 44
                )
                #expect(!layout.frame.isEmpty)
                #expect(layout.frame.minX - bounds.minX == bounds.maxX - layout.frame.maxX)
                #expect(layout.frame.minX - bounds.minX >= 8)
                if portrait { #expect(!layout.frame.intersects(bar.insetBy(dx: -8, dy: -8))) }
            }
        }
    }

    @Test func narrowRegionKeepsBalancedMarginsAndTouchWidth() {
        let bounds = CGRect(x: 100, y: 700, width: 250, height: 80)
        let layout = resolve(collapsed: true, in: bounds, column: 0)
        #expect(!layout.frame.isEmpty)
        #expect(layout.frame.minX - bounds.minX == bounds.maxX - layout.frame.maxX)
        #expect(layout.frame.minX - bounds.minX >= 8)
        #expect(layout.frame.width >= 44)
    }

    @Test func duplicateAndReorderedBarsHaveDeterministicPlacement() {
        let bars = [CGRect(x: 450, y: 700, width: 260, height: 58),
                    CGRect(x: 120, y: 880, width: 120, height: 50)]
        let expected = resolve(bars).frame
        #expect(expected == resolve(Array(bars.reversed())).frame)
        #expect(expected == resolve(Array(repeating: bars, count: 100).flatMap { $0 }).frame)
        #expect(!expected.isEmpty)
        for bar in bars { #expect(!expected.intersects(bar.insetBy(dx: -8, dy: -8))) }
    }

    @Test func invalidAndDistantFramesDoNotChangeCollapsedHeight() {
        let bars = [CGRect(x: 0, y: 0, width: 800, height: 90), .null, .infinite,
                    CGRect(x: CGFloat.nan, y: 700, width: 40, height: 40)]
        #expect(resolve(bars, collapsed: true).frame == resolve(collapsed: true).frame)
        #expect(resolve(bars, collapsed: true).collapsedHeight == 44)
    }

    @Test func tinyFullyCoveredAndInvalidContainersFailSafely() {
        #expect(resolve([container]).frame.isEmpty)
        #expect(resolve(in: CGRect(x: 0, y: 0, width: 80, height: 20)).frame.isEmpty)
        for bounds in [CGRect.zero, .null, .infinite] {
            let result = resolve(in: bounds)
            #expect(result.frame == .zero)
            #expect(result.collapsedHeight == 0)
        }
    }

    @Test func repeatedResolutionDoesNotAccumulatePosition() {
        let bars = [CGRect(x: 450, y: 700, width: 260, height: 58)]
        let original = resolve(bars).frame
        for _ in 0..<100 { #expect(resolve(bars).frame == original) }
        let moved = container.offsetBy(dx: 50, dy: 100)
        #expect(resolve(bars.map { $0.offsetBy(dx: 50, dy: 100) }, in: moved).frame
            == original.offsetBy(dx: 50, dy: 100))
    }

    @Test func portraitChoosesWideRegionBelowTransportRatherThanTallSide() {
        let bounds = CGRect(x: 100, y: 700, width: 900, height: 600)
        let bar = CGRect(x: 300, y: 700, width: 300, height: 58)
        let side = resolve([bar], in: bounds)
        let wide = BatchCaptionQueuePanelLayout.resolve(
            container: bounds, transportFrames: [bar], controlColumnWidth: 80,
            prefersTrailing: false, isCollapsed: false, prefersWideRows: true,
            gap: 8, minimumTouchHeight: 44,
            controlColumnFrame: CGRect(x: 920, y: 700, width: 80, height: 200)
        )
        #expect(side.frame.width < wide.frame.width)
        #expect(wide.frame == CGRect(x: 180, y: 922, width: 740, height: 370))
        #expect(wide.frame.height >= BatchCaptionQueuePanelMetrics.minimumExpandedHeight)
        #expect(!wide.frame.intersects(bar.insetBy(dx: -8, dy: -8)))
        #expect(bounds.contains(wide.frame))
    }

    @Test func portraitShortRegionClampsToFreeAreaAndKeepsBottomAnchor() {
        let bounds = CGRect(x: 100, y: 700, width: 900, height: 360)
        let transport = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: 58)
        let layout = BatchCaptionQueuePanelLayout.resolve(
            container: bounds, transportFrames: [transport], controlColumnWidth: 0,
            prefersTrailing: false, isCollapsed: false, prefersWideRows: true,
            gap: 8, minimumTouchHeight: 44
        )

        #expect(layout.frame == CGRect(x: 180, y: 766, width: 740, height: 286))
        #expect(layout.frame.maxY == bounds.maxY - 8)
        #expect(bounds.contains(layout.frame))
        #expect(!layout.frame.intersects(transport.insetBy(dx: -8, dy: -8)))
        #expect(layout.frame.height < BatchCaptionQueuePanelMetrics.minimumExpandedHeight)
    }

    @Test func portraitCollapsedKeepsMeasuredHeightAndReservedControlSide() {
        let bounds = CGRect(x: 100, y: 700, width: 900, height: 600)
        let bar = CGRect(x: 300, y: 700, width: 300, height: 58)
        for trailing in [false, true] {
            let column = CGRect(x: trailing ? 100 : 920, y: 700, width: 80, height: 323)
            let layout = BatchCaptionQueuePanelLayout.resolve(
                container: bounds, transportFrames: [bar], controlColumnWidth: 80,
                prefersTrailing: trailing, isCollapsed: true, prefersWideRows: true,
                gap: 8, minimumTouchHeight: 44, controlColumnFrame: column
            )
            #expect(layout.frame.height == 58)
            #expect(layout.frame.width == 740)
            #expect(layout.frame.maxY == bounds.maxY - 8)
            #expect(bounds.contains(layout.frame))
            #expect(!layout.frame.intersects(bar.insetBy(dx: -8, dy: -8)))
            #expect(!layout.frame.intersects(column.insetBy(dx: -8, dy: -8)))
            #expect(layout.frame.minX == bounds.minX + (bounds.width - 740) / 2)
            #expect(layout.frame.minX - bounds.minX == bounds.maxX - layout.frame.maxX)
        }
    }
}
