import Testing
@testable import Taption

@MainActor
struct SpecialButtonActionDispatcherTests {
    /// Records which catalog action fired (and, for directional buttons, the
    /// direction) so we can assert the dispatcher routes each case to exactly
    /// one handler.
    private final class Recorder {
        var fired: [SpecialButtonCatalog] = []
        var lastDirection: SpecialButtonDirection?
    }

    private func handlers(recording recorder: Recorder) -> SpecialButtonActionHandlers {
        var handlers = SpecialButtonActionHandlers()
        handlers.onSkipBoundary = { direction in
            recorder.fired.append(.skipBoundaries)
            recorder.lastDirection = direction
        }
        handlers.onStepFrame = { direction in
            recorder.fired.append(.stepFrames)
            recorder.lastDirection = direction
        }
        handlers.onTogglePlayback = { recorder.fired.append(.playPause) }
        handlers.onToggleLoopPlayback = { recorder.fired.append(.loopPlayback) }
        handlers.onAlignTiming = { recorder.fired.append(.alignTiming) }
        handlers.onCutSubtitle = { recorder.fired.append(.cutSubtitle) }
        handlers.onCutClip = { recorder.fired.append(.cutClip) }
        handlers.onEraseSelection = { recorder.fired.append(.eraseSelection) }
        handlers.onLassoSelection = { recorder.fired.append(.lassoSelection) }
        handlers.onSpellCorrection = { recorder.fired.append(.spellCorrection) }
        handlers.onTranslateEnglish = { recorder.fired.append(.translateEnglish) }
        handlers.onEditMode = { recorder.fired.append(.editMode) }
        handlers.onSaveProject = { recorder.fired.append(.saveProject) }
        handlers.onMicrophone = { recorder.fired.append(.microphone) }
        handlers.onUndo = { recorder.fired.append(.undo) }
        handlers.onRedo = { recorder.fired.append(.redo) }
        return handlers
    }

    @Test func everyCatalogCaseRoutesToExactlyItsOwnHandler() {
        for button in SpecialButtonCatalog.allCases {
            let recorder = Recorder()
            SpecialButtonActionDispatcher.dispatch(button, using: handlers(recording: recorder))
            #expect(recorder.fired == [button], "\(button.rawValue) routed to the wrong handler")
        }
    }

    @Test func directionalButtonsForwardTheirDirection() {
        let recorder = Recorder()
        let handlers = handlers(recording: recorder)

        SpecialButtonActionDispatcher.dispatch(.skipBoundaries, direction: .backward, using: handlers)
        #expect(recorder.fired == [.skipBoundaries])
        #expect(recorder.lastDirection == .backward)

        SpecialButtonActionDispatcher.dispatch(.stepFrames, direction: .forward, using: handlers)
        #expect(recorder.lastDirection == .forward)
    }

    @Test func defaultHandlersAreNoOpsAndDoNotCrash() {
        // A partially-wired host uses default no-op closures; dispatch must be safe.
        for button in SpecialButtonCatalog.allCases {
            SpecialButtonActionDispatcher.dispatch(button, using: SpecialButtonActionHandlers())
        }
    }
}
