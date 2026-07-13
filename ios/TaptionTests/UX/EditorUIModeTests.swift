import Foundation
import Testing
@testable import Taption

struct EditorUIModeTests {
    @Test func resolvesLandscapeNormalAndEditingModes() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .editingTimeline(segmentID: segmentID),
                keyboardFocus: .none,
                routesTextNavigation: false
            ) == .landscapeEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .timeline,
                routesTextNavigation: false
            ) == .landscapeEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: true
            ) == .landscapeEditing
        )
    }

    @Test func resolvesPortraitNormalAndEditingModes() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false
            ) == .portraitNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .editingSubtitleEditor(segmentID: segmentID),
                keyboardFocus: .none,
                routesTextNavigation: false
            ) == .portraitEditing
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .subtitleEditor,
                routesTextNavigation: false
            ) == .portraitEditing
        )
    }

    @Test func leavesPhoneAndKeyboardFocusedFallbacksOnExistingLayoutPath() {
        #expect(
            EditorUIMode.resolve(
                baseMode: .phonePortrait,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .none,
                routesTextNavigation: false
            ) == nil
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .keyboardFocused,
                editorMode: .normal(selectedID: nil),
                keyboardFocus: .timeline,
                routesTextNavigation: true
            ) == nil
        )
    }

    @Test func hardwareKeyboardKeepsNormalLayoutWhileEditingRoutesStayActive() {
        let segmentID = UUID()

        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                editorMode: .editingTimeline(segmentID: segmentID),
                keyboardFocus: .timeline,
                routesTextNavigation: true,
                isHardwareKeyboardActive: true
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padPortraitIntegrated,
                editorMode: .editingSubtitleEditor(segmentID: segmentID),
                keyboardFocus: .subtitleEditor,
                routesTextNavigation: true,
                isHardwareKeyboardActive: true
            ) == .portraitNormal
        )
        #expect(
            EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
                measuredHeight: 420,
                isHardwareKeyboardActive: true
            ) == 0
        )
        #expect(
            EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
                measuredHeight: 420,
                isHardwareKeyboardActive: false
            ) == 420
        )
    }

    @Test func exposesModeFlagsAndLogValues() {
        #expect(EditorUIMode.landscapeNormal.isLandscape)
        #expect(EditorUIMode.landscapeNormal.isNormal)
        #expect(!EditorUIMode.landscapeNormal.isEditing)
        #expect(EditorUIMode.landscapeEditing.isLandscape)
        #expect(EditorUIMode.landscapeEditing.isEditing)
        #expect(EditorUIMode.portraitNormal.isPortrait)
        #expect(EditorUIMode.portraitNormal.isNormal)
        #expect(EditorUIMode.portraitEditing.isPortrait)
        #expect(EditorUIMode.portraitEditing.isEditing)

        #expect(EditorUIMode.landscapeNormal.logValue == "landscape_normal")
        #expect(EditorUIMode.landscapeEditing.logValue == "landscape_editing")
        #expect(EditorUIMode.portraitNormal.logValue == "portrait_normal")
        #expect(EditorUIMode.portraitEditing.logValue == "portrait_editing")
    }

    @Test func textEntryModeSeparatesNormalSoftwareAndHardwareOwnership() {
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: false,
            isHardwareKeyboardActive: false
        ) == .normal)
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: true,
            isHardwareKeyboardActive: false
        ) == .softwareKeyboardEditing)
        #expect(EditorTextEntryMode.resolve(
            isEditingOrRetaining: true,
            isHardwareKeyboardActive: true
        ) == .hardwareKeyboardEditing)

        #expect(EditorTextEntryMode.softwareKeyboardEditing.allowsTouchWidgetDoubleTapEditingEntry)
        #expect(!EditorTextEntryMode.hardwareKeyboardEditing.allowsTouchWidgetDoubleTapEditingEntry)
        #expect(EditorTextEntryMode.softwareKeyboardEditing.usesSoftwareKeyboardLayout)
        #expect(!EditorTextEntryMode.hardwareKeyboardEditing.usesSoftwareKeyboardLayout)
    }
}
