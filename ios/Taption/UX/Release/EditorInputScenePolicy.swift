import Foundation

/// Owner (2026-07-18): the editor's keyboard behaviour is specified as exactly
/// four scenes — {external, internal keyboard} × {playback, editing} — plus
/// the home screen where none of this applies. Every keyboard-adjacent gate
/// (soft-keyboard permission, Space-plays-media, subtitle-list centering,
/// pencil-button meaning, exit style) answers through this one policy so the
/// scenes can never drift apart again. Single source of truth:
/// `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`.
nonisolated enum EditorInputScene: String, Equatable, Sendable {
    /// Hardware keyboard attached, no active editing session.
    case externalPlayback = "external_playback"
    /// Hardware keyboard attached, pencil/F2 editing session active.
    case externalEditing = "external_editing"
    /// No hardware keyboard, no active editing session.
    case internalPlayback = "internal_playback"
    /// No hardware keyboard, pencil editing session active.
    case internalEditing = "internal_editing"

    nonisolated static func resolve(
        hardwareKeyboardConnected: Bool,
        hasActiveEditingSession: Bool
    ) -> EditorInputScene {
        let _ = logKeyboardLifecycleFunction()
        switch (hardwareKeyboardConnected, hasActiveEditingSession) {
        case (true, false): return .externalPlayback
        case (true, true): return .externalEditing
        case (false, false): return .internalPlayback
        case (false, true): return .internalEditing
        }
    }

    nonisolated var isEditing: Bool {
        self == .externalEditing || self == .internalEditing
    }

    /// The on-screen keyboard may exist ONLY in the internal-keyboard editing
    /// scene. Hardware-keyboard scenes never show it (the text view swaps in
    /// an empty `inputView`), and internal playback merely tolerates a
    /// keyboard left up by the previous edit (its only summon path is pencil
    /// entry, its only dismissal the system hide key).
    nonisolated var allowsSoftwareKeyboard: Bool {
        let _ = logKeyboardLifecycleFunction()
        return self == .internalEditing
    }

    /// Space toggles playback only outside an editing session; inside one it
    /// must reach the text view as a typed space.
    nonisolated var spacePlaysMedia: Bool {
        !isEditing
    }

    /// The subtitle list auto-centers the active row only during an editing
    /// session; ordinary playback (either keyboard) never scrolls the list.
    nonisolated var allowsActiveSubtitleCentering: Bool {
        isEditing
    }

    /// What the pencil transport button (and hardware F2) does in this scene.
    nonisolated enum PencilAction: Equatable, Sendable {
        /// Pause if playing, then begin editing the playhead segment
        /// (creating a subtitle when the playhead sits in a gap).
        case enterEditing
        /// Commit and end the editing session.
        case exitEditing
    }

    nonisolated var pencilAction: PencilAction {
        isEditing ? .exitEditing : .enterEditing
    }

    /// How an edit-session exit treats the first responder. Internal scenes
    /// keep the soft keyboard up across exits (retention field takes over;
    /// only the system hide key dismisses it), external scenes release the
    /// responder chain entirely so global shortcuts (Space) rearm.
    nonisolated var exitKeepsSoftwareKeyboard: Bool {
        let _ = logKeyboardLifecycleFunction()
        return self == .internalEditing
    }
}

/// Entry-source presentation rules shared by the editor list and timeline.
///
/// Hardware F2 is a keyboard navigation command, so entering through it must
/// reveal the same subtitle on both editing surfaces immediately. Pencil/tap
/// entry retains its existing viewport behaviour.
nonisolated enum EditorEditingEntryPresentationPolicy {
    nonisolated static func recentersSynchronizedSurfaces(source: String) -> Bool {
        source == "keyboard_f2"
    }

    /// F2 edits the currently selected subtitle. The pencil remains rooted at
    /// the playhead, but a hardware-keyboard command must not silently switch
    /// the subtitle-editor row before requesting the caret.
    nonisolated static func prefersSelectedSubtitle(source: String) -> Bool {
        source == "keyboard_f2"
    }

    /// Hardware F2 has no software-keyboard animation to wait for. Request the
    /// subtitle-editor responder on the first layout turn instead of using the
    /// delayed software-keyboard retry cadence.
    nonisolated static func prefersImmediateSubtitleEditorFocus(source: String) -> Bool {
        source == "keyboard_f2"
    }
}
