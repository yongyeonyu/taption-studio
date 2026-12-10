import Testing
import UIKit
@testable import Taption

/// `HWSHK1209`: writing on the handwriting canvas must not drag the sheet that
/// holds it.
@MainActor
struct DecorHandwritingCanvasTests {
    @Test func aStrokeDoesNotStartAContainerPan() {
        let canvas = DecorHandwritingCanvasUIView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        #expect(!canvas.gestureRecognizerShouldBegin(UIPanGestureRecognizer()))
        #expect(canvas.gestureRecognizerShouldBegin(UITapGestureRecognizer()))
    }
}
