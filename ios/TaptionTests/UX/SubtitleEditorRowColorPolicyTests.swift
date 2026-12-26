import Foundation
import Testing

@testable import Taption

struct SubtitleEditorRowColorPolicyTests {
    @Test func unsavedTimingUsesWarningYellowInSwiftUIAndScrubRows() throws {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let components = try String(
            contentsOf: sourceRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorRowComponents.swift"
            ),
            encoding: .utf8
        )
        let panel = try String(
            contentsOf: sourceRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorPanelView.swift"
            ),
            encoding: .utf8
        )

        #expect(
            components.contains(
                "var unsavedTimingAccent: Color {\n        editorInterfaceSettings.palette.accentWarning"
            )
        )
        #expect(
            panel.contains(
                "case .unsavedTiming:\n            return UIColor(editorInterfaceSettings.palette.accentWarning)"
            )
        )
    }

    @Test func rowWarningStaysCompactImmediatelyBeforeDeleteControl() {
        #expect(SubtitleEditorRowWarningPresentation.iconPointSize == 9)
        #expect(SubtitleEditorRowWarningPresentation.reservedWidth == 14)
        // Long diagnostics may wrap, but short messages keep their natural
        // text width rather than opening an empty fixed-size popover.
        #expect(SubtitleEditorRowWarningPresentation.maximumPopoverWidth == 340)
    }

    @Test func timingAdviceRequiresActualTimingOverlap() {
        typealias Warning = SubtitleEditorRowWarningPresentation
        #expect(Warning.advice(isTimingOverlapping: false, hasDuplicate: true) == .none)
        #expect(Warning.advice(isTimingOverlapping: false, hasDuplicate: false) == .general)
        #expect(Warning.advice(isTimingOverlapping: true, hasDuplicate: true) == .timing)
        #expect(Warning.advice(isTimingOverlapping: true, hasDuplicate: false) == .timing)
    }

    @Test func duplicateWarningIsCriticalWithoutTimingOverlap() {
        let duplicate = SubtitleLintFinding(kind: .adjacentDuplicate, observed: 0.5, limit: 0.5)
        let length = SubtitleLintFinding(kind: .tooLong, observed: 30, limit: 24)
        #expect(SubtitleEditorRowWarningPresentation.severity(
            isTimingOverlapping: false, details: [length.warningDetail, duplicate.warningDetail]
        ) == .critical)
        #expect(SubtitleEditorRowWarningPresentation.severity(
            isTimingOverlapping: false, details: [length.warningDetail]
        ) == .warning)
    }

    @Test func overlapWarningUsesCriticalPresentation() {
        #expect(
            SubtitleEditorRowWarningPresentation.severity(
                isTimingOverlapping: true
            ) == .critical
        )
        #expect(
            SubtitleEditorRowWarningPresentation.severity(
                isTimingOverlapping: false
            ) == .warning
        )
    }

    @Test func warningDetailsAreStructuredAndStatusMessageIncludesEveryReason() {
        let messages = [
            "Timing overlap\nSubtitle timing overlaps another caption.",
            "Wraps on the video\nCaption wraps to 2 lines on the Canvas."
        ]

        #expect(
            SubtitleEditorRowWarningPresentation.statusMessage(
                displayIndex: 7,
                warningMessages: messages
            ) ==
                "Subtitle 7 warning: Timing overlap\n"
                + "Subtitle timing overlaps another caption. • Wraps on the video\n"
                + "Caption wraps to 2 lines on the Canvas."
        )
        #expect(
            SubtitleEditorRowWarningPresentation.statusMessage(
                displayIndex: 7,
                warningMessages: []
            ) == nil
        )
    }

    @Test func warningControlUsesCompactPopoverAndForwardsEveryReason() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let sourceRoot = testFileURL
            .deletingLastPathComponent() // UX/
            .deletingLastPathComponent() // TaptionTests/
            .deletingLastPathComponent() // ios/
        let componentsSource = try String(
            contentsOf: sourceRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorRowComponents.swift"
            ),
            encoding: .utf8
        )
        let rowSource = try String(
            contentsOf: sourceRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorRowView.swift"
            ),
            encoding: .utf8
        )

        // Owner (07-29) 2: every reason still reaches the status line, but the
        // triangle now forwards English renderings of the detail templates and
        // the popup itself moved onto the row.
        #expect(componentsSource.contains("warningDetails.map(\\.englishText)"))
        #expect(componentsSource.contains("diagnostic.title"))
        #expect(componentsSource.contains("diagnostic.detail"))
        #expect(componentsSource.contains("palette.secondaryText"))
        let markerSource = try String(
            contentsOf: sourceRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorMarkerPreviewPopupView.swift"
            ),
            encoding: .utf8
        )
        #expect(markerSource.contains(".accessibilityHidden(true)"))
        #expect(markerSource.contains(".accessibilityElement(children: .combine)"))
        #expect(!rowSource.contains("numberedDetail"))
        #expect(!rowSource.contains("numberedDetails"))
        #expect(rowSource.contains(".popover("))
        #expect(rowSource.contains(".presentationCompactAdaptation(.popover)"))
        #expect(componentsSource.contains("popover.subtitle_warning"))
        #expect(!rowSource.contains(".alert(\"Subtitle Warning\""))
    }

    @Test
    func selectedRowKeepsPrimaryContentInBaseColor() {
        #expect(
            SubtitleEditorRowColorPolicy.primaryContentRole(
                isTimingOverlapping: false
            ) == .base
        )
    }

    @Test
    func selectedRowTimeTagsStayBaseWithoutUnsavedTimingChange() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: false,
                isGap: false
            ) == .base
        )
    }

    @Test
    func silenceRowTimeTagsUseDarkerSilenceRoleOnlyInNormalState() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: false,
                isGap: true
            ) == .silenceTimeTag
        )
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: true,
                isGap: true
            ) == .unsavedTiming
        )
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: true,
                hasUnsavedTimingChange: false,
                isGap: true
            ) == .overlap
        )
    }

    @Test
    func selectedRowSubtitleTextStaysBaseWithoutUnsavedTextChange() {
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: false
            ) == .base
        )
    }

    @Test
    func recognizedVoiceInputTextUsesRecognizedRoleInsteadOfUnsavedYellow() {
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: true,
                hasRecognizedVoiceInputText: true
            ) == .recognizedVoiceInputText
        )
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: true,
                hasRecognizedVoiceInputText: false
            ) == .unsavedText
        )
    }

    @Test
    func selectedRowKeepsSelectionChrome() {
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: true,
                isSelected: true,
                isTimingOverlapping: false
            ) == .selected
        )
    }

    @Test
    func overlapStillOverridesSelectionTextAndChrome() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: true,
                hasUnsavedTimingChange: true,
                isGap: false
            ) == .overlap
        )
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: true,
                hasUnsavedTextChange: true
            ) == .overlap
        )
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: true,
                isSelected: true,
                isTimingOverlapping: true
            ) == .overlapSelected
        )
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: false,
                isSelected: false,
                isTimingOverlapping: true
            ) == .overlapDimmed
        )
    }
}
