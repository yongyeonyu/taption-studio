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

    @Test func hardwareKeyboardEntryAlwaysUsesTheSubtitleSegmentSurface() {
        for scene in [EditorInputScene.externalPlayback, .externalEditing] {
            for requestedSurface in [EditorEditingSurface.subtitleEditor, .timeline] {
                #expect(EditorEditingEntryPresentationPolicy.entrySurface(
                    requestedSurface: requestedSurface,
                    inputScene: scene
                ) == .timeline)
            }
        }
    }

    @Test func softwareKeyboardEntryPreservesTheRequestedSurface() {
        for scene in [EditorInputScene.internalPlayback, .internalEditing] {
            #expect(EditorEditingEntryPresentationPolicy.entrySurface(
                requestedSurface: .subtitleEditor,
                inputScene: scene
            ) == .subtitleEditor)
            #expect(EditorEditingEntryPresentationPolicy.entrySurface(
                requestedSurface: .timeline,
                inputScene: scene
            ) == .timeline)
        }
    }

    /// Contract 2 (owner 2026-07-29): "소프트키보드 → 외장키보드 연결시
    /// 키보드 사라지고 일반모드에서 편집이 되야함". Connecting a hardware
    /// keyboard mid-session flips only the keyboard axis: the editing session
    /// survives (`isEditing` stays true) while every software-keyboard
    /// permission — including the edit-exit retention hold — turns off.
    @Test func hardwareKeyboardConnectDropsTheSoftKeyboardWithoutEndingEditing() {
        let beforeConnect = EditorInputScene.resolve(
            hardwareKeyboardConnected: false,
            hasActiveEditingSession: true
        )
        let afterConnect = EditorInputScene.resolve(
            hardwareKeyboardConnected: true,
            hasActiveEditingSession: true
        )
        #expect(beforeConnect == .internalEditing)
        #expect(afterConnect == .externalEditing)
        // Editing continues across the connect.
        #expect(beforeConnect.isEditing)
        #expect(afterConnect.isEditing)
        // The software keyboard is gone on the presentation axis.
        #expect(beforeConnect.allowsSoftwareKeyboard)
        #expect(!afterConnect.allowsSoftwareKeyboard)
        // The persistent-keyboard session mode collapses to `.unavailable`, so
        // `keepsKeyboardLockedDuringTextEditing` can no longer hold it up.
        #expect(
            EditorSoftwareKeyboardSessionMode.resolve(
                hardwareKeyboardConnected: false,
                hasPersistentSubtitleEditingSession: true
            ) == .persistentEditing
        )
        let connected = EditorSoftwareKeyboardSessionMode.resolve(
            hardwareKeyboardConnected: true,
            hasPersistentSubtitleEditingSession: true
        )
        #expect(connected == .unavailable)
        #expect(!connected.locksVisibilityUntilExplicitDismissal)
    }
}
