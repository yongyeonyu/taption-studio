import Foundation
import SwiftUI
import Testing
@testable import Taption

/// Owner 2026-08-05: "자막에디터의 무음구간 '+'도 활성화/비활성화 구분해서
/// 아이콘 적용."
///
/// Three things are pinned here, because the control failed on all three axes
/// before this batch: the enablement was a hard-coded `true`, the two states
/// were visually identical apart from a flat opacity fade, and a refused tap
/// left no trace at all.
struct SubtitleEditorSilenceAddEnablementTests {
    // MARK: - Truth table

    /// Every reachable combination, so the states are a table rather than a
    /// guess. `paintedGlyphIsOwnedByRetainedSurface` is the promoted-transcript
    /// topology: when the surface that PAINTS the glyph also answers for it,
    /// the panel's read-only gate never reaches the finger, which is exactly
    /// what owner defect #5 was fixed to guarantee.
    @Test func enablementTruthTable() {
        let cases: [(isGap: Bool, allowsEditing: Bool, surfaceOwns: Bool, expected: SubtitleEditorSilenceAddState)] = [
            (true, true, true, .enabled),
            (true, true, false, .enabled),
            (true, false, true, .enabled),
            (true, false, false, .rowReadOnly),
            (false, true, true, .notSilenceRow),
            (false, true, false, .notSilenceRow),
            (false, false, true, .notSilenceRow),
            (false, false, false, .notSilenceRow)
        ]

        for testCase in cases {
            let resolved = SubtitleEditorSilenceAddEnablementPolicy.state(
                isGap: testCase.isGap,
                allowsContentEditing: testCase.allowsEditing,
                paintedGlyphIsOwnedByRetainedSurface: testCase.surfaceOwns
            )
            #expect(
                resolved == testCase.expected,
                "isGap=\(testCase.isGap) allowsEditing=\(testCase.allowsEditing) surfaceOwns=\(testCase.surfaceOwns) resolved \(resolved.rawValue)"
            )
        }
    }

    /// The owner already rejected a selection-gated "+" once ("a
    /// disabled-until-selected '+' read as a dead button"), so selection is not
    /// an input to this policy at all. A regression that reintroduced it would
    /// have to add a parameter, which this pin makes visible.
    @Test func selectionIsNotAnInputToTheEnablement() {
        // Same answer for a selected and an unselected row: there is no
        // selection term to vary.
        let selectedRow = SubtitleEditorSilenceAddEnablementPolicy.state(
            isGap: true,
            allowsContentEditing: true,
            paintedGlyphIsOwnedByRetainedSurface: false
        )
        #expect(selectedRow == .enabled)

        let sourceUsesSelection = try? String(
            contentsOf: Self.iosRoot.appendingPathComponent(
                "Taption/UX/Release/SubtitleEditorSilenceAddEnablement.swift"
            ),
            encoding: .utf8
        )
        #expect(sourceUsesSelection?.contains("isSelected") != true)
    }

    @Test func refusalReasonsAreStableDiagnosticStrings() {
        #expect(SubtitleEditorSilenceAddState.enabled.refusalReason == nil)
        #expect(SubtitleEditorSilenceAddState.notSilenceRow.refusalReason == "not_silence_row")
        #expect(SubtitleEditorSilenceAddState.rowReadOnly.refusalReason == "row_read_only")
        #expect(SubtitleEditorSilenceAddState.enabled.isEnabled)
        #expect(!SubtitleEditorSilenceAddState.notSilenceRow.isEnabled)
        #expect(!SubtitleEditorSilenceAddState.rowReadOnly.isEnabled)
    }

    // MARK: - Distinct icon states

    /// "Disabled must read as untappable at a glance but keep layout stable."
    /// The ring disappears (the delete control's own convention), the glyph
    /// stroke lightens and the ink steps down — three independent signals — but
    /// the symbol and every frame are shared, so nothing in the row moves.
    @Test func disabledIconIsDistinctWhileLayoutStaysFixed() {
        #expect(SubtitleEditorSilenceAddIconStyle.drawsRing(presentation: .active))
        #expect(!SubtitleEditorSilenceAddIconStyle.drawsRing(presentation: .inactive))
        #expect(!SubtitleEditorSilenceAddIconStyle.drawsRing(presentation: .disabled))
        #expect(SubtitleEditorSilenceAddIconStyle.symbolWeight(presentation: .active) == .bold)
        #expect(SubtitleEditorSilenceAddIconStyle.symbolWeight(presentation: .inactive) == .regular)
        #expect(SubtitleEditorSilenceAddIconStyle.uiSymbolWeight(presentation: .active) == .bold)
        #expect(SubtitleEditorSilenceAddIconStyle.uiSymbolWeight(presentation: .disabled) == .regular)
        #expect(SubtitleEditorSilenceAddIconStyle.disabledOpacity < 1)
        #expect(SubtitleEditorSilenceAddIconStyle.symbolName == "plus")

        // Layout is state-independent by construction: the geometry comes from
        // the shared slot, which takes no enablement argument.
        let rowRect = CGRect(x: 0, y: 0, width: 420, height: 44)
        let slot = SubtitleEditorSilenceAddControlSlot.paintedGlyphAndHitTarget(
            inRow: rowRect
        )
        #expect(slot.glyph.width == SubtitleEditorSilenceAddControlSlot.visualDiameter)
        #expect(slot.hitTarget.width == SubtitleEditorSilenceAddControlSlot.hitTargetSize)
        #expect(slot.hitTarget.contains(slot.glyph))
    }

    @Test func selectedGapIsActiveWhileOtherGapsStayTappableAndDimmed() {
        let dimmed = SubtitleEditorSilenceAddIconStyle.disabledOpacity
        #expect(abs(dimmed - 0.38) < 0.001)
        let active = SubtitleEditorSilenceAddPresentation.resolve(
            actionState: .enabled,
            isVisuallyActive: true
        )
        let inactive = SubtitleEditorSilenceAddPresentation.resolve(
            actionState: .enabled,
            isVisuallyActive: false
        )
        let disabled = SubtitleEditorSilenceAddPresentation.resolve(
            actionState: .rowReadOnly,
            isVisuallyActive: true
        )
        #expect(active == .active)
        #expect(inactive == .inactive)
        #expect(disabled == .disabled)
        #expect(SubtitleEditorSilenceAddState.enabled.isEnabled)
        #expect(active.usesActivePalette)
        #expect(!inactive.usesActivePalette)
        #expect(
            SubtitleEditorSilenceAddIconStyle.visualOpacity(
                presentation: active
            ) == 1
        )
        #expect(
            SubtitleEditorSilenceAddIconStyle.visualOpacity(
                presentation: inactive
            ) == dimmed
        )
        #expect(
            SubtitleEditorSilenceAddIconStyle.visualOpacity(
                presentation: disabled
            ) == dimmed
        )
    }

    // MARK: - Bounded refusal diagnostics

    @Test func refusedTapsAreLoggedOncePerIntervalAndCapped() {
        let recorder = SubtitleEditorSilenceAddRefusalDiagnostics()
        let base: TimeInterval = 1_000

        #expect(recorder.recordRefusedTap(reason: "row_read_only", surface: "row", now: base))
        // A second poke inside the interval is dropped.
        #expect(!recorder.recordRefusedTap(reason: "row_read_only", surface: "row", now: base + 0.1))
        // Past the interval it records again.
        #expect(
            recorder.recordRefusedTap(
                reason: "row_read_only",
                surface: "row",
                now: base
                    + SubtitleEditorSilenceAddEnablementPolicy.refusedTapLogMinimumInterval
            )
        )
        #expect(recorder.loggedRecordCount == 2)

        // The session cap holds even if the interval bound were removed.
        var now = base + 100
        for _ in 0..<(SubtitleEditorSilenceAddRefusalDiagnostics.sessionRecordCap * 2) {
            now += 1
            _ = recorder.recordRefusedTap(reason: "not_silence_row", surface: "row", now: now)
        }
        #expect(
            recorder.loggedRecordCount
                == SubtitleEditorSilenceAddRefusalDiagnostics.sessionRecordCap
        )
    }

    @Test func diagnosticsFamilyExtendsTheExistingSilenceAddRecords() throws {
        #expect(
            SubtitleEditorSilenceAddEnablementPolicy.refusedTapEventName
                == "silence_add_tap_refused"
        )
        let surfaceSource = try source(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        // The pre-existing sibling record stays: one names a touch the painted
        // "+" did not claim, the new one names a touch it claimed and refused.
        #expect(surfaceSource.contains("silence_add_tap_missed"))
    }

    // MARK: - Routing (source pins)

    @Test func bothEditorSurfacesRouteThroughOneEnablementTruth() throws {
        let rowSource = try source("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        // The hard-coded `true` is gone.
        #expect(!rowSource.contains("SubtitleEditorCircularAddButton(\n                    isEnabled: true,"))
        #expect(rowSource.contains("SubtitleEditorSilenceAddEnablementPolicy.state("))
        #expect(rowSource.contains("SubtitleEditorSilenceAddPresentation"))
        #expect(rowSource.contains("presentation.usesActivePalette"))
        #expect(rowSource.contains("SubtitleEditorSilenceAddIconStyle.symbolWeight("))
        #expect(rowSource.contains("SubtitleEditorSilenceAddIconStyle.visualOpacity("))
        #expect(rowSource.contains("SubtitleEditorSilenceAddRefusalDiagnostics.shared.recordRefusedTap("))
        #expect(rowSource.contains("palette.subtitleEditorSilenceAddActive"))
        #expect(rowSource.contains("palette.subtitleEditorSilenceAddInactive"))

        let panelSource = try source("Taption/UI/Release/SubtitleEditorPanelView.swift")
        #expect(panelSource.contains("gapActionIsEnabled: SubtitleEditorSilenceAddEnablementPolicy.state("))
        #expect(panelSource.contains("gapActionDisabledColor:"))
        #expect(panelSource.contains("palette.subtitleEditorSilenceAddActive"))
        #expect(panelSource.contains("palette.subtitleEditorSilenceAddInactive"))

        let surfaceSource = try source(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        #expect(surfaceSource.contains("SubtitleEditorSilenceAddPresentation.resolve("))
        #expect(surfaceSource.contains("isSelectedOrFocused: showsFocusChrome"))
        #expect(surfaceSource.contains("addPresentation.usesActivePalette"))
        #expect(surfaceSource.contains("SubtitleEditorSilenceAddIconStyle.uiSymbolWeight("))
        #expect(surfaceSource.contains("SubtitleEditorSilenceAddIconStyle.visualOpacity("))
        #expect(surfaceSource.contains("var gapActionIsEnabled = true"))
    }

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(
            contentsOf: Self.iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
