import CoreGraphics
import Foundation
import Testing
@testable import Taption

private let autoCaptionHostSourceCheckoutAvailable = FileManager.default.fileExists(
    atPath: #filePath
)

/// Owner batch 2026-08-04 for the 자동 자막 (Auto Caption) menu:
///
/// 1. An undownloaded model exposes only its Download action; its selection
///    checkbox is disabled and dimmed.
/// 2. The row's download/cancel/delete labels drop one point.
/// 3. "전체 STT2 비교" is renamed "STT2 교차 검증" (STT2 Cross-Validation).
/// 4. 컷·공백 정렬 becomes a persisted switch that a run reads at start.
/// 5. DEFECT: the black status window printed `STT1 off` for a selected model.
///
/// Policy and state assertions are paired with source assertions on the panel:
/// a correct policy that the view body ignores would still ship the defect.
@Suite(.serialized)
@MainActor
struct AutoCaptionMenuOwnerBatchTests {
    private static let panelPath = "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift"

    // MARK: - 1. Model checkbox gating

    /// The full downloaded x selected truth table. "Selected" stays tappable so
    /// a restored or deleted-while-selected pick can always be released; every
    /// other undownloaded row is select-disabled with Download still live.
    @Test func modelSelectionCheckboxFollowsTheDownloadedBySelectedTruthTable() {
        // Small holds STT1 but is NOT installed; Medium is installed and free.
        let mixed = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.mediumMultilingual]
        )

        // not downloaded x not selected -> disabled, download still offered.
        #expect(mixed.slot(for: .largeMultilingual) == nil)
        #expect(
            !WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .largeMultilingual,
                state: mixed
            )
        )
        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.largeMultilingual))

        // not downloaded x selected -> stays releasable, never a dead end.
        #expect(mixed.slot(for: .smallMultilingual) == .stt1)
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .smallMultilingual,
                state: mixed
            )
        )

        // downloaded x not selected -> enabled.
        #expect(mixed.slot(for: .mediumMultilingual) == nil)
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .mediumMultilingual,
                state: mixed
            )
        )

        // downloaded x selected -> enabled.
        let installedSelection = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .smallMultilingual,
                state: installedSelection
            )
        )

        // The platform gate still wins for the system-managed engine, and it
        // becomes selectable exactly when the runtime is available.
        #expect(
            !WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .appleSpeechTranscriber,
                state: mixed,
                appleSpeechStatus: .requiresIOS26
            )
        )
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .appleSpeechTranscriber,
                state: mixed,
                appleSpeechStatus: .available
            )
        )
    }

    /// The existing START guard, stated: a selected-but-undownloaded STT1 never
    /// starts a pass — the panel routes the tap to the download prompt. So the
    /// selection is kept visually as the user left it instead of being silently
    /// rewritten to another model.
    @Test func startPathRefusesAnUndownloadedSTT1SelectionInsteadOfRunningIt() {
        let undownloaded = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)

        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: undownloaded)
                == .promptSTT1Download
        )
        #expect(undownloaded.stt1ModelID == .smallMultilingual)

        let downloaded = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: downloaded)
                == .startRecognition
        )
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func modelRowWiresTheDownloadGateWithoutAnEmptyLeadingSelectionEllipse() throws {
        let popup = try popupBody()
        #expect(popup.contains("WhisperRecognitionMenuPresentation.isModelSelectionEnabled("))
        #expect(!popup.contains("isSelectionEnabled: WhisperRecognitionMenuPresentation.isModelSelectable("))

        let row = try managedModelRowBody()
        // Exactly one selection dim, and it sits on the select button's content
        // so the Download action of an undownloaded model stays legible.
        #expect(countOccurrences(of: ".opacity(isSelectionEnabled ? 1 : 0.58)", in: row) == 1)
        #expect(row.contains(".disabled(!isSelectionEnabled || (isBusy && !isDownloading))"))
        // Slot identity is the only selection marker. An unselected row has no
        // empty leading ellipse, while selected rows carry STT1/STT2 in a
        // compact capsule beside the model text.
        #expect(!row.contains("selectionCheckboxColor"))
        #expect(!row.contains("checkmark.circle.fill"))
        #expect(row.contains("if let slotBadge"))
        #expect(row.contains("Text(slotBadge)"))
        #expect(row.contains(".clipShape(Capsule())"))
        #expect(row.contains(".frame(minWidth: 48, minHeight: 27)"))
        #expect(row.contains(".frame(minHeight: 54)"))
    }

    // MARK: - 2. Row command label size

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func modelRowCommandLabelsSitOnePointUnderTheSharedMetadataToken() throws {
        #expect(
            WhisperRecognitionMenuPresentation.modelRowActionLabelFontSize
                == TaptionTypographyMetrics.metadataFontSize - 1
        )
        #expect(WhisperRecognitionMenuPresentation.modelRowActionLabelFontSize == 10)
        // The shared token itself is unchanged, so no other metadata label moved.
        #expect(TaptionTypographyMetrics.metadataFontSize == 11)

        let row = try managedModelRowBody()
        #expect(
            row.contains(
                "size: WhisperRecognitionMenuPresentation.modelRowActionLabelFontSize"
            )
        )
        // The row's other metadata text still uses the shared token.
        #expect(countOccurrences(of: "TaptionTypographyMetrics.metadataFontSize", in: row) >= 2)
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func managedModelRowAndActionsAreBorderlessWithoutLosingTheirStateChrome() throws {
        let row = try managedModelRowBody()

        // Only the STT1/STT2 capsule keeps a stroke. The managed row and its
        // Download/Update, Cancel and Delete actions retain their fills,
        // clipping, enabled state and hit geometry without separate borders.
        #expect(countOccurrences(of: ".stroke(", in: row) == 1)
        #expect(row.contains(".clipShape(Capsule())"))
        #expect(row.contains("isSelected ? editorInterfaceSettings.palette.accentPrimary.opacity(0.13)"))
        #expect(row.contains("progress.stt_model_row_fill"))
        #expect(row.contains(".frame(width: 54)"))
        #expect(row.contains(".disabled(!enabled)"))
        #expect(row.contains("destructive ? editorInterfaceSettings.palette.destructiveAccent"))
    }

    // MARK: - 3. STT2 Cross-Validation

    @Test func crossValidationSwitchShipsTheRenamedLocalizedTitle() {
        #expect(AppUIStrings.sttSTT2CrossValidationTitle == "STT2 Cross-Validation")
        #expect(
            AppUIStrings.sttSTT2CrossValidationUnavailableTitle
                == "STT2 Cross-Validation Unavailable"
        )
        #expect(
            AppUILocalization.english.text(AppUIStrings.sttSTT2CrossValidationTitle)
                == "STT2 Cross-Validation"
        )
        #expect(
            AppUILocalization(language: .korean)
                .text(AppUIStrings.sttSTT2CrossValidationTitle) == "STT2 교차 검증"
        )
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func crossValidationDoesNotRefuseNonHighPerformanceTier() throws {
        let unavailabilityPolicy = try sourceSlice(
            popupBody(),
            from: "private var fullSTT2UnavailableReason: String?",
            to: "private func modelRowTrailingText"
        )
        #expect(!unavailabilityPolicy.contains("profile.performanceTier"))
        #expect(!unavailabilityPolicy.contains("sttSTT2CrossValidationPerformanceTierReason"))
    }

    // MARK: - 4. Cut-gap alignment switch

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func cutGapAlignmentIsASwitchInThePanelAndAStartPathReadInTheModel() throws {
        let popup = try popupBody()
        #expect(popup.contains("toggle.stt_popup.align_cuts_and_gaps"))
        #expect(popup.contains("alignsCutsAndGapsOnStart"))
        #expect(popup.contains("onSetAlignCutsAndGapsOnStart"))
        // The one-shot command button is gone.
        #expect(!popup.contains("button.stt_popup.align_cuts_and_gaps"))
        #expect(!popup.contains("onAlignCutsAndGaps()"))

        let execution = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        #expect(
            execution.contains(
                "autoCaptionRunAlignsCutsAndGaps = autoCaptionAlignsCutsAndGapsOnStart"
            )
        )
        #expect(execution.contains("consumeAutoCaptionCutBoundaryMagnetArm()"))
        #expect(!execution.contains("applyAutoCaptionCutGapAlignmentIfArmedAtStart()"))

        let appleSpeech = try sourceFile(
            "Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift"
        )
        #expect(
            appleSpeech.contains(
                "autoCaptionRunAlignsCutsAndGaps = autoCaptionAlignsCutsAndGapsOnStart"
            )
        )
        #expect(appleSpeech.contains("consumeAutoCaptionCutBoundaryMagnetArm()"))
        #expect(!appleSpeech.contains("applyAutoCaptionCutGapAlignmentIfArmedAtStart()"))

        // Final snapshot publication owns the one cut-magnet pass. Completion
        // only consumes the captured switch and cannot mutate timing again.
        let correction = try sourceFile("Taption/UI/Release/ContentViewModel+ImportCorrection.swift")
        #expect(correction.contains("func consumeAutoCaptionCutBoundaryMagnetArm() -> Bool"))
        #expect(correction.contains("return wasArmed"))
    }

    /// Cut Analysis no longer exposes the redundant one-shot snap command.
    /// The persisted auto-snap toggle remains the single owner-facing control.
    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func cutTabDoesNotExposeSeparatePostAnalysisSubtitleSnapCommand() throws {
        let cutPopup = try sourceFile(
            "Taption/UI/Release/WaveformVADRunPopupView.swift"
        )
        #expect(!cutPopup.contains("button.clip_analysis.subtitle_auto_snap_now"))
        #expect(!cutPopup.contains("onRunSubtitleAutoSnap"))
        #expect(cutPopup.contains("settings.clipAnalysisEnabled"))
        #expect(cutPopup.contains("toggle.clip_analysis.subtitle_auto_snap"))
    }

    // MARK: - 5. Retired status window

    /// Root cause: the window printed the stored `ensembleIndicators` verbatim,
    /// and no write path moved STT1 off its launch `off` outside a running pass.
    @Test func statusWindowMirrorsTheLiveLaneConfigurationInsteadOfAStoredValue() {
        // Launch default already owns STT1.
        #expect(
            WhisperRecognitionMenuState().compactEnsembleStatusText
                == "STT1 on · STT2 off · VAD on"
        )
        // Nothing selected is the only state that reads `off`.
        #expect(
            WhisperRecognitionMenuState(modelSelectionOrder: [])
                .compactEnsembleStatusText == "STT1 off · STT2 off · VAD on"
        )
        // A stale configuration value cannot survive the selection it contradicts.
        let staleOff = WhisperRecognitionMenuState(
            modelSelectionOrder: [.mediumMultilingual, .largeMultilingual],
            ensembleIndicators: WhisperRecognitionMenuState.defaultEnsembleIndicators
        )
        #expect(staleOff.compactEnsembleStatusText == "STT1 on · STT2 queued · VAD on")
        // A runtime status written by an actual pass is preserved.
        let running = WhisperRecognitionMenuState(
            phase: .recognizing,
            ensembleIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .running),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .queued),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: .running)
            ]
        )
        #expect(running.compactEnsembleStatusText == "STT1 running · STT2 queued · VAD running")
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func autoCaptionTabNoLongerRendersTheStatusWindow() throws {
        let popup = try popupBody()
        #expect(!popup.contains("text.stt_popup.cut_gap_alignment_status"))
        #expect(!popup.contains("cutGapAlignmentStatusText"))
        #expect(!popup.contains("statusPanel"))
        #expect(!popup.contains("state.compactEnsembleStatusText"))
        #expect(popup.contains("toggle.stt_popup.align_cuts_and_gaps"))
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func individualStartUsesTheSharedFooterButtonWhileStartAllKeepsTheWaveformIcon() throws {
        let popup = try popupBody()
        let individualStart = try sourceSlice(
            popup,
            from: "private var recognitionControls: some View",
            to: "private var subtitleTimingControls: some View"
        )
        #expect(individualStart.contains("AppUIStrings.autoCaptionStartButtonTitle"))
        #expect(individualStart.contains("PrimaryEditorFooterActionButton("))
        #expect(!individualStart.contains("systemImage:"))

        let combinedMenu = try sourceFile(
            "Taption/UI/Release/WaveformVADRunPopupView.swift"
        )
        let footer = try sourceSlice(
            combinedMenu,
            from: "private var runControlBar: some View",
            to: "private var configuredRunStages"
        )
        #expect(footer.contains("AppUIStrings.autoCaptionStartAllButtonTitle"))
        #expect(footer.contains("systemImage: \"waveform.badge.mic\""))
        #expect(combinedMenu.contains("PrimaryEditorFooterActionButton("))
    }

    @Test(.disabled(
        if: !autoCaptionHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func bottomMenuIconsAreTenPercentSmallerThanThePriorSizes() throws {
        let source = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        #expect(source.contains("iconSize: compact ? 20.7 : 22.5"))
        #expect(!source.contains("iconSize: compact ? 23 : 25"))
    }

    // MARK: - Helpers

    private func popupBody() throws -> String {
        try sourceSlice(
            sourceFile(Self.panelPath),
            from: "struct STTRecognitionPopupView: View {",
            to: "private struct STTPopupGuidance"
        )
    }

    private func managedModelRowBody() throws -> String {
        try sourceSlice(
            sourceFile(Self.panelPath),
            from: "struct STTManagedModelRow: View {",
            to: "struct STTPopupCommandButton"
        )
    }

    private func countOccurrences(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<haystack.endIndex
        }
        return count
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }
}
