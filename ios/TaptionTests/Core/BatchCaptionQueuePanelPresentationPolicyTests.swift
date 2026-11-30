import Foundation
import Testing
@testable import Taption

/// QUEPRJ1129 (owner, 2026-11-29): the group queue panel and the Auto Caption
/// commands it takes over show only for the queue's own work, not while
/// another project is open in the editor.
struct BatchCaptionQueuePanelPresentationPolicyTests {
    private func presents(visible: Bool = true, home: Bool = false,
                          presentation: BatchCaptionQueueForegroundPresentation = .none,
                          opening: Bool = false, prompt: Bool = false,
                          executing: Bool = false) -> Bool {
        BatchCaptionQueuePanelPresentationPolicy.presentsInEditor(
            isPanelVisible: visible, isHomeScreen: home, presentation: presentation,
            isForegroundOpening: opening, hasPendingPrompt: prompt, isExecuting: executing)
    }

    @Test func anotherProjectInTheEditorHidesAnIdleQueue() {
        // The reported case: a new project is open, the group queue has items.
        #expect(!presents())
    }

    @Test func homeScreenAndTheQueuesOwnItemsShowIt() {
        #expect(presents(home: true))
        #expect(presents(presentation: .item(UUID())))
        #expect(presents(presentation: .processingPreview(UUID())))
    }

    @Test func openingAnItemOrAPendingPromptShowsIt() {
        #expect(presents(opening: true))
        #expect(presents(prompt: true))
    }

    @Test func anExecutingQueueStaysPresentedOverAnotherProject() {
        #expect(presents(executing: true))
    }

    @Test func aDismissedOrEmptyQueueNeverShows() {
        #expect(!presents(visible: false, home: true))
        #expect(!presents(visible: false, presentation: .item(UUID()), executing: true))
    }
}
