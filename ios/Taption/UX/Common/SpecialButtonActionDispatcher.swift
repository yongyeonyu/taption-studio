import Foundation

/// Direction for `.directional` special buttons (skip boundary / step frame).
nonisolated enum SpecialButtonDirection: String, Sendable, Equatable {
    case forward
    case backward
}

/// The closures that perform each catalog action. Supplied once by the editor
/// (`EditorCanvasView`) from its already-wired methods; the rail and the
/// keyboard responder both dispatch through the same handler set so a tap and a
/// shortcut invoke identical behavior. Every closure defaults to a no-op so a
/// partially-wired host still compiles and renders. Modeled as a plain closure
/// bag (like `GlobalKeyboardShortcutView`'s action props) so it composes with the
/// editor's existing `() -> Void` wiring without isolation friction.
struct SpecialButtonActionHandlers {
    var onSkipBoundary: (SpecialButtonDirection) -> Void = { _ in }
    var onStepFrame: (SpecialButtonDirection) -> Void = { _ in }
    var onTogglePlayback: () -> Void = {}
    var onToggleLoopPlayback: () -> Void = {}
    var onAlignTiming: () -> Void = {}
    var onCutSubtitle: () -> Void = {}
    var onCutClip: () -> Void = {}
    var onEraseSelection: () -> Void = {}
    var onLassoSelection: () -> Void = {}
    var onSpellCorrection: () -> Void = {}
    var onTranslateEnglish: () -> Void = {}
    var onEditMode: () -> Void = {}
    var onSaveProject: () -> Void = {}
    var onMicrophone: () -> Void = {}
    var onUndo: () -> Void = {}
    var onRedo: () -> Void = {}

    init() {}
}

/// Pure routing from a catalog case (plus a direction, for directional buttons)
/// to the matching handler closure. One switch, exhaustive over the catalog, so
/// adding a case is a compile error until it is routed.
enum SpecialButtonActionDispatcher {
    static func dispatch(
        _ button: SpecialButtonCatalog,
        direction: SpecialButtonDirection = .forward,
        using handlers: SpecialButtonActionHandlers
    ) {
        switch button {
        case .skipBoundaries:
            handlers.onSkipBoundary(direction)
        case .stepFrames:
            handlers.onStepFrame(direction)
        case .playPause:
            handlers.onTogglePlayback()
        case .loopPlayback:
            handlers.onToggleLoopPlayback()
        case .alignTiming:
            handlers.onAlignTiming()
        case .cutSubtitle:
            handlers.onCutSubtitle()
        case .cutClip:
            handlers.onCutClip()
        case .eraseSelection:
            handlers.onEraseSelection()
        case .lassoSelection:
            handlers.onLassoSelection()
        case .spellCorrection:
            handlers.onSpellCorrection()
        case .translateEnglish:
            handlers.onTranslateEnglish()
        case .editMode:
            handlers.onEditMode()
        case .saveProject:
            handlers.onSaveProject()
        case .microphone:
            handlers.onMicrophone()
        case .undo:
            handlers.onUndo()
        case .redo:
            handlers.onRedo()
        }
    }
}
