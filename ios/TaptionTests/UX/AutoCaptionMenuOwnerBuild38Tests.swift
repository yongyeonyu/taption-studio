import Foundation
import Testing
@testable import Taption

/// Owner batch 2026-08-05 for the merged 자동 자막 menu:
///
/// 1. "스몰모델이 없는데 처음엔 선택이 되어 있음. 선택 안되게. 아무 모델도 없으면
///    애플 모델만 에스티티 1로 설정" — an undownloaded Whisper model is never
///    pre-selected and never selectable; with nothing installed the Apple engine
///    owns STT1 alone.
/// 2. "적용 버튼을 하단 왼쪽으로 이동하고 누르면 모든 자동자막 설정이 적용되게" —
///    적용 moved to the pinned bar's bottom-left and commits the whole menu.
/// 3. "화자인식에 아래 설명이 적힌 부분 테두리 삭제" — that description box loses
///    its outline.
///
/// Policy assertions are paired with source assertions on the owning views: a
/// correct policy the body ignores would still ship the defect.
@MainActor
struct AutoCaptionMenuOwnerBuild38Tests {
    private static let menuPath = "Taption/UI/Release/WaveformVADRunPopupView.swift"
    private static let modelPath = "Taption/UI/Release/ContentViewModel.swift"
    private static let menuRecognitionPath =
        "Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift"

    // MARK: - 1. Installed-model-aware default resolution

    /// The owner's truth table, on the pure policy so no device is required.
    @Test func defaultResolutionFollowsTheInstalledModelTruthTable() {
        // No model at all -> Apple alone owns STT1. Small is NOT pre-selected.
        let noModels = SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
            installedModelIDs: [],
            appleSpeechEnabled: true
        )
        #expect(noModels == [.appleSpeechTranscriber])
        #expect(!noModels.contains(.smallMultilingual))

        // No model AND no Apple engine -> nothing is selected. Fail closed
        // rather than pre-select something that cannot run.
        #expect(
            SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                installedModelIDs: [],
                appleSpeechEnabled: false
            ) == []
        )

        // Small installed -> Small is allowed to own the lane again.
        #expect(
            SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                installedModelIDs: [.smallMultilingual],
                appleSpeechEnabled: true
            ) == [.smallMultilingual]
        )
        // Only a larger model installed -> that one, never an absent Small.
        #expect(
            SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                installedModelIDs: [.mediumMultilingual],
                appleSpeechEnabled: true
            ) == [.mediumMultilingual]
        )
        #expect(
            SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                installedModelIDs: [
                    .smallMultilingual,
                    .mediumMultilingual,
                    .largeMultilingual
                ],
                appleSpeechEnabled: true
            ) == [.largeMultilingual]
        )

        // Selected Small that was deleted -> Apple, with the bounded reason.
        let deleted = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.smallMultilingual],
            installedModelIDs: [],
            appleSpeechEnabled: true
        )
        #expect(deleted.orderedModelIDs == [.appleSpeechTranscriber])
        #expect(deleted.removedModelIDs == [.smallMultilingual])
        #expect(deleted.downgradeReason == .modelMissing)
        #expect(deleted.downgradeReason?.rawValue == "model_missing")
        #expect(deleted.didChange)

        // An installed pick is left exactly as the user set it.
        let intact = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.smallMultilingual, .mediumMultilingual],
            installedModelIDs: [.smallMultilingual, .mediumMultilingual],
            appleSpeechEnabled: true
        )
        #expect(intact.orderedModelIDs == [.smallMultilingual, .mediumMultilingual])
        #expect(!intact.didChange)
        #expect(intact.downgradeReason == nil)

        // Scope: only STT1. STT2 is a queued candidate lane whose own prepare
        // stage handles a model that is not installed yet, so an installed STT1
        // keeps the whole selection exactly as the user left it.
        let stt2NotInstalled = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.smallMultilingual, .largeV3TurboSTT2],
            installedModelIDs: [.smallMultilingual],
            appleSpeechEnabled: true
        )
        #expect(stt2NotInstalled.orderedModelIDs == [.smallMultilingual, .largeV3TurboSTT2])
        #expect(!stt2NotInstalled.didChange)

        // A missing STT1 in front of an STT2 pick: Apple takes the lane and the
        // STT2 pick stays where it is.
        let stt1MissingWithSTT2 = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.largeMultilingual, .largeV3TurboSTT2],
            installedModelIDs: [],
            appleSpeechEnabled: true
        )
        #expect(
            stt1MissingWithSTT2.orderedModelIDs
                == [.appleSpeechTranscriber, .largeV3TurboSTT2]
        )
        #expect(stt1MissingWithSTT2.removedModelIDs == [.largeMultilingual])
        #expect(stt1MissingWithSTT2.downgradeReason == .modelMissing)

        // Without the Apple engine the STT2 pick is promoted into STT1, exactly
        // as releasing a slot already does.
        #expect(
            SpeechRecognitionInstalledModelResolution.resolving(
                order: [.largeMultilingual, .smallMultilingual],
                installedModelIDs: [.smallMultilingual],
                appleSpeechEnabled: false
            ).orderedModelIDs == [.smallMultilingual]
        )

        // The Apple engine is availability-gated, never install-gated.
        #expect(
            SpeechRecognitionInstalledModelResolution.isReady(
                .appleSpeechTranscriber,
                installedModelIDs: [],
                appleSpeechEnabled: true
            )
        )
        #expect(
            !SpeechRecognitionInstalledModelResolution.isReady(
                .appleSpeechTranscriber,
                installedModelIDs: [],
                appleSpeechEnabled: false
            )
        )
        // With no Apple engine either, a missing pick resolves to nothing at all.
        #expect(
            SpeechRecognitionInstalledModelResolution.resolving(
                order: [.smallMultilingual],
                installedModelIDs: [],
                appleSpeechEnabled: false
            ).orderedModelIDs == []
        )
    }

    /// A model that finishes downloading later must not take a lane the user
    /// already owns: resolution only ever removes what cannot run.
    @Test func aLaterDownloadNeverStealsTheSelection() {
        let userPick = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.appleSpeechTranscriber],
            installedModelIDs: [.smallMultilingual, .mediumMultilingual],
            appleSpeechEnabled: true
        )
        #expect(userPick.orderedModelIDs == [.appleSpeechTranscriber])
        #expect(!userPick.didChange)
    }

    /// The launch state itself is resolved, so a fresh install can never open
    /// the menu with Small ticked.
    @Test func launchStateIsResolvedInsteadOfPinnedToSmall() throws {
        let model = ContentViewModel(previewMode: false)
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(model.whisperRecognitionMenuState.slot(for: .smallMultilingual) == nil)
        #expect(
            model.whisperRecognitionMenuState.modelSelectionOrder
                == SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                    installedModelIDs: [],
                    appleSpeechEnabled: AppleSpeechTranscriberModelAvailability
                        .isEnabledOnCurrentDevice
                )
        )

        // Source pin: the launch value goes through the policy, not through a
        // compiled-in favourite model.
        let source = try sourceFile(Self.modelPath)
        #expect(source.contains(
            "SpeechRecognitionInstalledModelResolution.launchDefaultOrder("
        ))
        #expect(source.contains("var whisperMenuUserChoseModelExplicitly = false"))
    }

    /// Every gate that can start a pass resolves first, and the downgrade is
    /// logged so the field log explains the switch.
    @Test func resolutionRunsAtMenuOpenRunStartDeleteAndApply() throws {
        let menuRecognition = try sourceFile(Self.menuRecognitionPath)
        #expect(menuRecognition.contains(
            "func resolveWhisperRecognitionSelectionForInstalledModels(reason: String) -> Bool"
        ))
        #expect(menuRecognition.contains("\"whisper_menu_model_selection_resolved\""))
        #expect(menuRecognition.contains(
            "resolveWhisperRecognitionSelectionForInstalledModels(reason: \"menu_opened\")"
        ))
        #expect(menuRecognition.contains(
            "resolveWhisperRecognitionSelectionForInstalledModels(reason: \"model_deleted\")"
        ))
        // Launch hydration completes the default only while the user has not
        // picked; a user pick sets the flag that keeps hydration off it.
        #expect(menuRecognition.contains("guard !whisperMenuUserChoseModelExplicitly else"))
        #expect(menuRecognition.contains("whisperMenuUserChoseModelExplicitly = true"))
        #expect(menuRecognition.contains(
            "adoptWhisperRecognitionLaunchDefaultForInstalledModels(reason: reason)"
        ))

        let execution = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        #expect(execution.contains(
            "resolveWhisperRecognitionSelectionForInstalledModels(reason: \"recognition_start\")"
        ))
    }

    /// Tapping an undownloaded row offers its download; it cannot become the
    /// active engine while the model is absent, and the start gate agrees.
    @Test func anUndownloadedRowOffersDownloadInsteadOfBecomingTheEngine() {
        let noModels = WhisperRecognitionMenuState(modelSelectionOrder: [])
        #expect(
            !WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                .smallMultilingual,
                state: noModels
            )
        )
        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.smallMultilingual))
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: noModels)
                == .promptModelSelection
        )

        // Apple owns STT1 with nothing installed: the start gate is live and
        // names the resolved engine.
        let resolved = WhisperRecognitionMenuState(selectedModelID: .appleSpeechTranscriber)
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: resolved,
                appleSpeechStatus: .available
            ) == .startRecognition
        )
        #expect(
            WhisperRecognitionMenuPresentation.canStartRecognition(
                resolved,
                appleSpeechStatus: .available
            )
        )
        // A selected-but-absent Whisper model still refuses to run.
        let absent = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: absent)
                == .promptSTT1Download
        )
    }

    // MARK: - 2. Run controls left, project Save right

    @Test func pinnedBarPlacesRunControlsLeftAndSaveRight() throws {
        let menu = try sourceFile(Self.menuPath)
        let runBar = try sourceSlice(
            menu,
            from: "private var runControlBar: some View {",
            to: "private func requestAuthorizedCombinedRunStart()"
        )
        let startIndex = try #require(
            runBar.range(of: "button.auto_caption_menu.start")?.lowerBound
        )
        let stopIndex = try #require(
            runBar.range(of: "button.auto_caption_menu.stop")?.lowerBound
        )
        let spacerIndex = try #require(runBar.range(of: "Spacer(minLength: 0)")?.lowerBound)
        let saveIndex = try #require(
            runBar.range(of: "button.auto_caption_menu.save")?.lowerBound
        )
        #expect(startIndex < stopIndex)
        #expect(stopIndex < spacerIndex)
        #expect(spacerIndex < saveIndex)
        #expect(runBar.contains("uiText(AppUIStrings.settingsSaveTitle)"))
        #expect(runBar.contains("onApply("))
        #expect(runBar.contains("appliedSettings"))

        // It left the VAD tab's own footer, which keeps only its own start.
        let vadFooter = try sourceSlice(
            menu,
            from: "private var vadFooter: some View {",
            to: "// MARK: - Cut analysis tab"
        )
        #expect(!vadFooter.contains("button.waveform_vad_run.apply"))
        #expect(vadFooter.contains("button.waveform_vad_run.start"))
        #expect(!menu.contains("button.waveform_vad_run.apply"))

        // Save commits the project settings only. It cannot reset clip state;
        // fresh-timeline behavior belongs to Start.
        let popups = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let applyClosure = try sourceSlice(
            popups,
            from: "// Save commits only this project's menu settings and keeps",
            to: "onSaveUserDefault: { settings, precisionStep, subtitleAutoSnapEnabled in"
        )
        #expect(applyClosure.contains("onApplyEditorInterfaceSettings(settings)"))
        #expect(!applyClosure.contains("onResetNLETimelineForFreshVAD()"))
        #expect(applyClosure.contains("onApplyAutoCaptionMenuSettings()"))

        #expect(!menu.contains("startFresh"))
        #expect(!popups.contains("startFresh"))
        #expect(
            popups.components(
                separatedBy: "onResetNLETimelineForFreshVAD()"
            ).count - 1 == 3
        )

        let sttStart = try sourceSlice(
            popups,
            from: "onStartRecognition: { authorization in",
            to: "whisperRecognitionMenuState: whisperRecognitionMenuState"
        )
        let vadStart = try sourceSlice(
            popups,
            from: "onStart: { settings in",
            to: "onStartCombinedRun: { settings, authorization in"
        )
        let combinedStart = try sourceSlice(
            popups,
            from: "onStartCombinedRun: { settings, authorization in",
            to: "onStopRun: onStopCombinedAutoCaptionRun"
        )
        #expect(sttStart.contains("onResetNLETimelineForFreshVAD()"))
        #expect(vadStart.contains("onResetNLETimelineForFreshVAD()"))
        #expect(combinedStart.contains("onResetNLETimelineForFreshVAD()"))

        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")
        #expect(run.contains(
            "func applyAutoCaptionMenuSettings()"
        ))
        #expect(run.contains("\"auto_caption_settings_applied\""))
        #expect(run.contains(
            "resolveWhisperRecognitionSelectionForInstalledModels(reason: \"settings_applied\")"
        ))
        // The bounded summary names every tab, so no tab can silently drop out.
        for field in [
            "auto_caption_enabled",
            "stt1_model_id",
            "stt2_model_id",
            "stt2_cross_validation",
            "aligns_cuts_and_gaps",
            "vad_preset_level",
            "vad_noise_suppression",
            "cut_analysis_enabled",
            "cut_precision_step",
            "subtitle_auto_snap",
            "speaker_recognition",
            "speaker_learning",
            "speaker_engine"
        ] {
            #expect(run.contains("\"\(field)\""), "Applied summary is missing \(field)")
        }

        let contentView = try sourceFile("Taption/ContentView.swift")
        #expect(contentView.contains("model.applyAutoCaptionMenuSettings()"))
    }

    /// Save commits pending state; it never becomes a second run control.
    @Test func saveDoesNotStartOrStopAnything() throws {
        let menu = try sourceFile(Self.menuPath)
        let runBar = try sourceSlice(
            menu,
            from: "private var runControlBar: some View {",
            to: "private func requestAuthorizedCombinedRunStart()"
        )
        let saveIndex = try #require(
            runBar.range(of: "button.auto_caption_menu.save")?.lowerBound
        )
        let saveAction = String(runBar[saveIndex...])
        #expect(!saveAction.contains("onStartCombinedRun("))
        #expect(!saveAction.contains("onStopRun()"))
        #expect(!saveAction.contains("onDismiss()"))
        // A live run owns the configuration, so the commit is gated on it.
        #expect(saveAction.contains("isEnabled: !isAnyRunActive"))
    }

    // MARK: - 3. Every tab describes itself in the 컷 분석 plain style

    @Test func everyTabCarriesAPlainDescriptionInTheCutAnalysisStyle() throws {
        let menu = try sourceFile(Self.menuPath)

        // One shared description presentation, and it is the plain 컷 분석
        // style: title + detail, no card, no border.
        let helper = try sourceSlice(
            menu,
            from: "private func tabDescription(",
            to: "private func settingToggleRow("
        )
        #expect(helper.contains("TaptionTypographyMetrics.panelTitleFontSize"))
        #expect(helper.contains("TaptionTypographyMetrics.metadataFontSize"))
        #expect(helper.contains("editorInterfaceSettings.palette.secondaryText"))
        #expect(!helper.contains(".stroke("))
        #expect(!helper.contains(".background("))
        #expect(!helper.contains("RoundedRectangle("))

        // VAD, 컷 분석 and 화자 인식 all route through it.
        for (tab, title, detail) in [
            ("vadTab", "AppUIStrings.vadSectionTitle", "AppUIStrings.vadSectionDetail"),
            (
                "cutTab",
                "AppUIStrings.cutAnalysisSectionTitle",
                "AppUIStrings.cutAnalysisSectionDetail"
            ),
            (
                "speakerTab",
                "AppUIStrings.speakerRecognitionSectionTitle",
                "AppUIStrings.speakerRecognitionSectionDetail"
            )
        ] {
            let body = try sourceSlice(
                menu,
                from: "private var \(tab): some View {",
                to: "\n    private "
            )
            #expect(body.contains("tabDescription("), "\(tab) has no description")
            #expect(body.contains(title), "\(tab) description title is wrong")
            #expect(body.contains(detail), "\(tab) description detail is wrong")
        }
        #expect(menu.contains("text.auto_caption_menu.description.vad"))
        #expect(menu.contains("text.auto_caption_menu.description.cut"))
        #expect(menu.contains("text.auto_caption_menu.description.speaker"))

        // 자동 자막 keeps its title/toggle row but intentionally omits the
        // explanatory line below the title.
        let panel = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let header = try sourceSlice(
            panel,
            from: "private var header: some View {",
            to: "private var modelRows: some View {"
        )
        #expect(!header.contains("AppUIStrings.autoCaptionSectionDetail"))
        #expect(!header.contains("text.auto_caption_menu.description.auto_caption"))
        #expect(!header.contains(".stroke("))
        #expect(!header.contains("RoundedRectangle("))

        // The 화자 인식 descriptions are no longer boxed at all.
        let speakerTab = try sourceSlice(
            menu,
            from: "private var speakerTab: some View {",
            to: "/// STT-style engine picker."
        )
        let privacyIndex = try #require(
            speakerTab.range(
                of: "uiText(AppUIStrings.speakerRecognitionPrivacyDetail)"
            )?.lowerBound
        )
        let footerIndex = try #require(
            speakerTab.range(of: "button.video_analysis.speaker_recognition")?.lowerBound
        )
        let closingDescription = String(speakerTab[privacyIndex..<footerIndex])
        #expect(!closingDescription.contains(".stroke("))
        #expect(!closingDescription.contains("panelBackgroundAlt"))
        #expect(!closingDescription.contains("RoundedRectangle("))
        // The engine list reuses the exact Auto Caption model-row UI.
        #expect(speakerTab.contains("speakerEngineSection"))
        #expect(menu.contains("STTManagedModelRow("))
    }

    /// Every description string ships through the localization catalog.
    @Test func tabDescriptionCopyIsLocalized() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalog = try String(
            contentsOf: root.appendingPathComponent(
                "Language/screens/video_analysis.json"
            ),
            encoding: .utf8
        )
        for variable in [
            "autoCaptionSectionDetail",
            "vadSectionTitle",
            "vadSectionDetail",
            "cutAnalysisSectionTitle",
            "cutAnalysisSectionDetail",
            "speakerRecognitionSectionTitle",
            "speakerRecognitionSectionDetail"
        ] {
            #expect(
                catalog.contains("\"variable\": \"\(variable)\""),
                "Description copy \(variable) is not in the language catalog"
            )
        }
        #expect(!AppUIStrings.autoCaptionSectionDetail.isEmpty)
        #expect(!AppUIStrings.vadSectionTitle.isEmpty)
        #expect(!AppUIStrings.vadSectionDetail.isEmpty)
    }

    // MARK: - Helpers

    private func sourceSlice(
        _ source: String,
        from start: String,
        to end: String
    ) throws -> String {
        let startRange = try #require(
            source.range(of: start),
            "Anchor not found: \(start)"
        )
        let endRange = try #require(
            source.range(of: end, range: startRange.upperBound..<source.endIndex),
            "Anchor not found: \(end)"
        )
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    private func sourceFile(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
