import Foundation

/// Phase 3 (A4/A5/Q7): the fixed catalog of 16 configurable editor "special
/// buttons". Each case is a stable string identifier used as the single source
/// of truth for three surfaces:
///  - drag-and-drop placement in the special-button rail (persisted in
///    `EditorInterfaceSettings.specialButtonPlacements`),
///  - external-keyboard shortcut binding (`EditorInterfaceSettings.specialButtonKeyBindings`, Q7),
///  - the rendered rail / palette grid metadata (icon, glyph, label, a11y id).
///
/// Every case maps to an already-implemented editor action (see
/// `SpecialButtonActionHandlers`); this catalog only names and describes them,
/// it does not reimplement behavior.
nonisolated enum SpecialButtonCatalog: String, CaseIterable, Codable, Sendable, Identifiable {
    /// `<<` / `>>` — jump to the previous / next subtitle-or-clip boundary.
    case skipBoundaries
    /// `<` / `>` — step one frame backward / forward.
    case stepFrames
    /// Play / pause playback.
    case playPause
    /// Loop-play the selected subtitle range.
    case loopPlayback
    /// `I` — align the nearest subtitle boundary to the playhead (tab timing).
    case alignTiming
    /// Blue scissors — split the subtitle at the playhead.
    case cutSubtitle
    /// Yellow scissors — split the NLE clip at the playhead.
    case cutClip
    /// Eraser — delete the selected subtitle segment.
    case eraseSelection
    /// Lasso — enter the multi-segment selection interaction (cover / merge /
    /// delete popup, clip-boundary delete).
    case lassoSelection
    /// 가나다 — apply stored word / spelling corrections to the subtitles.
    case spellCorrection
    /// ABC — prepare the English bilingual translation track.
    case translateEnglish
    /// Pencil — begin text editing on the selected subtitle (edit mode).
    case editMode
    /// Disk — save / export the project SRT.
    case saveProject
    /// Microphone — begin direct voice input (already implemented).
    case microphone
    /// Undo the last subtitle edit.
    case undo
    /// Redo the last undone subtitle edit.
    case redo

    nonisolated var id: String { rawValue }

    /// Fixed catalog order used by the palette grid.
    nonisolated static var catalogOrder: [SpecialButtonCatalog] { allCases }

    /// The rail exposes a fixed 2×3 grid of six placement slots.
    nonisolated static let placementSlotCount = 6
    nonisolated static let placementColumnCount = 3
    nonisolated static let placementRowCount = 2

    /// A sensible default rail placement (six most-used actions) applied to new
    /// installs. Kept within `placementSlotCount`.
    nonisolated static let defaultPlacements: [SpecialButtonCatalog] = [
        .skipBoundaries,
        .playPause,
        .cutSubtitle,
        .cutClip,
        .lassoSelection,
        .undo,
    ]

    /// How the button activates. `.directional` buttons render a paired
    /// backward/forward control and dispatch with a direction; `.single`
    /// buttons fire one action.
    nonisolated enum Activation: String, Sendable, Equatable {
        case single
        case directional
    }

    nonisolated var activation: Activation {
        switch self {
        case .skipBoundaries, .stepFrames:
            return .directional
        default:
            return .single
        }
    }

    /// Tint role — the cut buttons follow the editor's subtitle=blue /
    /// clip=yellow convention (A5); everything else is neutral.
    nonisolated enum TintRole: String, Sendable, Equatable {
        case neutral
        case subtitleCut
        case clipCut
    }

    nonisolated var tintRole: TintRole {
        switch self {
        case .cutSubtitle:
            return .subtitleCut
        case .cutClip:
            return .clipCut
        default:
            return .neutral
        }
    }

    /// Primary SF Symbol name, or `nil` when the button renders a text glyph.
    nonisolated var primarySymbolName: String? {
        switch self {
        case .skipBoundaries:
            return "forward.fill"
        case .stepFrames:
            return "chevron.right"
        case .playPause:
            return "playpause.fill"
        case .loopPlayback:
            return "repeat"
        case .alignTiming:
            return nil
        case .cutSubtitle, .cutClip:
            return "scissors"
        case .eraseSelection:
            return "eraser"
        case .lassoSelection:
            return "lasso"
        case .spellCorrection:
            return nil
        case .translateEnglish:
            return nil
        case .editMode:
            return "pencil"
        case .saveProject:
            return "square.and.arrow.down"
        case .microphone:
            return "mic.fill"
        case .undo:
            return "arrow.uturn.backward"
        case .redo:
            return "arrow.uturn.forward"
        }
    }

    /// SF Symbol used for the reverse activation of a `.directional` button.
    nonisolated var reverseSymbolName: String? {
        switch self {
        case .skipBoundaries:
            return "backward.fill"
        case .stepFrames:
            return "chevron.left"
        default:
            return nil
        }
    }

    /// Text glyph used when the button has no SF Symbol (e.g. `I`, `가`, `ABC`).
    nonisolated var textGlyph: String? {
        switch self {
        case .alignTiming:
            return "I"
        case .spellCorrection:
            return "가"
        case .translateEnglish:
            return "ABC"
        default:
            return nil
        }
    }

    /// Accessibility identifier for the placed rail button.
    nonisolated var accessibilityIdentifier: String {
        "button.special.\(rawValue.snakeCasedFromLowerCamelCase())"
    }

    /// Localization key for the human-readable label; `fallbackLabel` is the
    /// built-in English string used when the key is missing.
    nonisolated var localizationKey: String {
        "special_button.\(rawValue.snakeCasedFromLowerCamelCase())"
    }

    nonisolated var fallbackLabel: String {
        switch self {
        case .skipBoundaries:
            return "Skip Boundary"
        case .stepFrames:
            return "Step Frame"
        case .playPause:
            return "Play / Pause"
        case .loopPlayback:
            return "Loop"
        case .alignTiming:
            return "Align Timing"
        case .cutSubtitle:
            return "Cut Subtitle"
        case .cutClip:
            return "Cut Clip"
        case .eraseSelection:
            return "Erase"
        case .lassoSelection:
            return "Lasso Select"
        case .spellCorrection:
            return "Spelling"
        case .translateEnglish:
            return "Translate"
        case .editMode:
            return "Edit Text"
        case .saveProject:
            return "Save"
        case .microphone:
            return "Microphone"
        case .undo:
            return "Undo"
        case .redo:
            return "Redo"
        }
    }

    /// Suggested default key chord surfaced in the palette when a user adds a
    /// keyboard binding for this action (Q7). This is only a starting suggestion —
    /// persisted bindings default to empty so existing keyboard behavior is
    /// unchanged until the user opts in.
    nonisolated var suggestedKeyChord: SpecialButtonKeyChord? {
        switch self {
        case .playPause:
            return SpecialButtonKeyChord(keyInput: " ", modifiers: [])
        case .saveProject:
            return SpecialButtonKeyChord(keyInput: "s", modifiers: [.command])
        case .undo:
            return SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])
        case .redo:
            return SpecialButtonKeyChord(keyInput: "z", modifiers: [.command, .shift])
        case .cutSubtitle:
            return SpecialButtonKeyChord(keyInput: "b", modifiers: [.command])
        case .cutClip:
            return SpecialButtonKeyChord(keyInput: "b", modifiers: [.command, .shift])
        case .eraseSelection:
            return SpecialButtonKeyChord(keyInput: "\u{8}", modifiers: [.command])
        case .microphone:
            return SpecialButtonKeyChord(keyInput: "r", modifiers: [.command])
        case .spellCorrection:
            return SpecialButtonKeyChord(keyInput: "g", modifiers: [.command])
        case .translateEnglish:
            return SpecialButtonKeyChord(keyInput: "t", modifiers: [.command, .shift])
        default:
            return nil
        }
    }
}

private extension String {
    /// Converts a lowerCamelCase identifier to snake_case (e.g.
    /// `skipBoundaries` → `skip_boundaries`). File-private, dependency-free
    /// helper used for accessibility / localization identifiers. (Mirrors the
    /// file-private `snakeCasedFromCamelCase` in `EditorFrameLayout.swift`.)
    nonisolated func snakeCasedFromLowerCamelCase() -> String {
        unicodeScalars.reduce(into: "") { result, scalar in
            let character = Character(scalar)
            if CharacterSet.uppercaseLetters.contains(scalar), !result.isEmpty {
                result.append("_")
                result.append(String(character).lowercased())
            } else {
                result.append(String(character).lowercased())
            }
        }
    }
}
