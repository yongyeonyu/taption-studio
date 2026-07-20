import Foundation
import Testing
@testable import Taption

/// The owner's 2-screen × 4-mode keyboard table, asserted verbatim so any
/// drift in a scene rule fails here first.
/// Spec: docs/product_behavior/KEYBOARD_INPUT_SCENES.md
struct EditorInputScenePolicyTests {
    @Test func resolvesTheFourScenes() {
        #expect(EditorInputScene.resolve(hardwareKeyboardConnected: true, hasActiveEditingSession: false) == .externalPlayback)
        #expect(EditorInputScene.resolve(hardwareKeyboardConnected: true, hasActiveEditingSession: true) == .externalEditing)
        #expect(EditorInputScene.resolve(hardwareKeyboardConnected: false, hasActiveEditingSession: false) == .internalPlayback)
        #expect(EditorInputScene.resolve(hardwareKeyboardConnected: false, hasActiveEditingSession: true) == .internalEditing)
    }

    @Test func softwareKeyboardExistsOnlyInInternalScenes() {
        #expect(!EditorInputScene.externalPlayback.allowsSoftwareKeyboard)
        #expect(!EditorInputScene.externalEditing.allowsSoftwareKeyboard)
        #expect(EditorInputScene.internalPlayback.allowsSoftwareKeyboard)
        #expect(EditorInputScene.internalEditing.allowsSoftwareKeyboard)
    }

    @Test func spaceShortcutWorksOnlyOutsideEditing() {
        // Owner (07-18 final): the play BUTTON suspends only the caret while
        // preserving the session and software keyboard; Space still types a
        // space while editing.
        for scene in [EditorInputScene.externalPlayback, .internalPlayback] {
            #expect(scene.spacePlaysMedia)
        }
        for scene in [EditorInputScene.externalEditing, .internalEditing] {
            #expect(!scene.spacePlaysMedia)
        }
    }

    @Test func centeringFollowsEditingOnly() {
        #expect(!EditorInputScene.externalPlayback.allowsActiveSubtitleCentering)
        #expect(!EditorInputScene.internalPlayback.allowsActiveSubtitleCentering)
        #expect(EditorInputScene.externalEditing.allowsActiveSubtitleCentering)
        #expect(EditorInputScene.internalEditing.allowsActiveSubtitleCentering)
    }

    @Test func pencilTogglesBetweenEnterAndExit() {
        #expect(EditorInputScene.externalPlayback.pencilAction == .enterEditing)
        #expect(EditorInputScene.internalPlayback.pencilAction == .enterEditing)
        #expect(EditorInputScene.externalEditing.pencilAction == .exitEditing)
        #expect(EditorInputScene.internalEditing.pencilAction == .exitEditing)
    }

    @Test func editingExitReleasesTheSoftKeyboardInEveryScene() {
        #expect(!EditorInputScene.internalEditing.exitKeepsSoftwareKeyboard)
        #expect(!EditorInputScene.externalEditing.exitKeepsSoftwareKeyboard)
        #expect(!EditorInputScene.externalPlayback.exitKeepsSoftwareKeyboard)
        #expect(!EditorInputScene.internalPlayback.exitKeepsSoftwareKeyboard)
    }
}
