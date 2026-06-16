import Testing
import UIKit
@testable import Taption

@MainActor
struct GlobalKeyboardShortcutResponderTests {
    @Test func teardownClearsShortcutCallbacks() {
        let responder = GlobalKeyboardShortcutResponder()

        responder.onPlayPause = {}
        responder.onDeleteSelected = {}
        responder.onEditSelected = {}
        responder.onAdjustStart = { _ in }
        responder.onAdjustEnd = { _ in }
        responder.onStepFrame = { _ in }
        responder.onMoveUp = {}
        responder.onMoveDown = {}
        responder.onTabPressed = {}

        responder.tearDownForDismantle()

        #expect(responder.onPlayPause == nil)
        #expect(responder.onDeleteSelected == nil)
        #expect(responder.onEditSelected == nil)
        #expect(responder.onAdjustStart == nil)
        #expect(responder.onAdjustEnd == nil)
        #expect(responder.onStepFrame == nil)
        #expect(responder.onMoveUp == nil)
        #expect(responder.onMoveDown == nil)
        #expect(responder.onTabPressed == nil)
    }
}
