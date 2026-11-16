import Foundation
import Testing
@testable import Taption

/// QUA015A F1 fixes (see ios/Reports/QUA015A/findings.md). Behavioral where the
/// owner exposes a pure seam; source guards only where the change is the
/// removal of dead UI.
struct QUA015AFixesTests {
    // MARK: QA-012 eraser target persistence

    @Test func eraserTargetDefaultsToClipAndPersistsWithoutTouchingSliceAction() throws {
        let defaults = EditorInterfaceSettings()
        #expect(defaults.playheadEraserTarget == .clip)

        let subtitleTarget = defaults.updatingPlayheadEraserTarget(.subtitle)
        #expect(subtitleTarget.playheadEraserTarget == .subtitle)
        // The scissors target is an independent setting.
        #expect(subtitleTarget.playheadSliceAction == defaults.playheadSliceAction)

        let data = try JSONEncoder().encode(subtitleTarget)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        #expect(decoded.playheadEraserTarget == .subtitle)

        // A settings file written before this field existed decodes to clip.
        var legacy = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        #expect(legacy.removeValue(forKey: "playheadEraserTarget") != nil)
        let legacyData = try JSONSerialization.data(withJSONObject: legacy)
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: legacyData
        )
        #expect(legacyDecoded.playheadEraserTarget == .clip)
    }

    @Test func eraserTargetSurvivesTheUserSettingsStoreRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QUA015A-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directory)

        try store.save(EditorInterfaceSettings().updatingPlayheadEraserTarget(.subtitle))
        #expect(store.load().playheadEraserTarget == .subtitle)

        try store.save(store.load().updatingPlayheadEraserTarget(.clip))
        #expect(store.load().playheadEraserTarget == .clip)
    }

    @Test func factoryDefaultEraserTargetIsClip() {
        #expect(EditorInterfaceSettings.factoryDefault.playheadEraserTarget == .clip)
    }

    @Test func transportEraserReadsAndWritesThePersistedTarget() throws {
        let transport = try sourceText("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        #expect(transport.contains("editorInterfaceSettings.playheadEraserTarget"))
        let canvas = try sourceText("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        let landscape = try sourceText(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        #expect(canvas.contains("updatingPlayheadEraserTarget(target)"))
        #expect(landscape.contains("updatingPlayheadEraserTarget(target)"))
    }

    // MARK: QA-002 shortcuts help

    @Test func assignedShortcutsSectionShowsOnlyWhenBindingsExist() {
        let empty = EditorInterfaceSettings()
        #expect(empty.specialButtonKeyBindings.isEmpty)
        #expect(!KeyboardShortcutsHelpView.showsCustomShortcutSection(for: empty))

        let assigned = empty.updatingSpecialButtonKeyBinding(
            .undo,
            chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])
        )
        #expect(!assigned.specialButtonKeyBindings.isEmpty)
        #expect(KeyboardShortcutsHelpView.showsCustomShortcutSection(for: assigned))
    }

    // MARK: QA-010 Voice help is not beta-only

    @Test func voiceHelpIsAvailableWithoutTheBetaSurface() throws {
        let mainMenu = try #require(HelpContent.topics.first { $0.id == "help-main-menu" })
        #expect(mainMenu.slides.contains { $0.id == "help-main-menu-voice" })

        let help = try sourceText("Taption/UI/Release/Components/Help/HelpScreenView.swift")
        #expect(!help.contains("isBetaMode"))
        let content = try sourceText("Taption/ContentView.swift")
        #expect(!content.contains("isBetaMode: model.surfaceMode"))
    }

    // MARK: QA-011 playhead knob popup

    @Test func playheadKnobPopupHasNoPermanentlyDisabledRows() throws {
        let popup = try sourceText("Taption/UI/Release/PlayheadKnobActionPopupView.swift")
        #expect(!popup.contains("disabledActionRow"))
        #expect(!popup.contains("ReRecognize"))
        #expect(!popup.contains("playheadKnobReRecognizeUnavailableHint"))
    }

    @Test func playbackWidgetMoveHelpSlideIsRemovedFromEverySource() throws {
        let removedSlide = "help-touch-widget-slide-19"
        // The slide left the Help topic and its topic copy. The gesture spec
        // returned later only as the tour preview for moving the control column.
        #expect(HelpGestureSpecCatalog.spec(for: removedSlide)?.scene == .moveMenu)
        #expect(
            HelpTourCatalog.all.filter { $0.previewSpecID == removedSlide }.map(\.id) == ["controlColumnMove"]
        )
        let touchWidget = try #require(
            HelpContent.topics.first { $0.id == "help-touch-widget" }
        )
        #expect(!touchWidget.slides.contains { $0.id == removedSlide })
        #expect(
            AppLanguageCatalog.authoredText(variable: "helpTouchWidgetSlide19", language: .english) == nil
        )
    }

    private func sourceText(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
