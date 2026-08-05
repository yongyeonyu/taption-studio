import Foundation
import Testing
@testable import Taption

/// Owner menu merge: 자동 자막 and 영상 분석 became ONE menu named 자동 자막.
///
/// 1. Tabs are `자동 자막 | VAD | 컷 분석 | 화자 인식`, Auto Caption in front.
/// 2. 시작 / 정지 are pinned at the bottom and live on every tab.
/// 3. 시작 runs all four functions as one combined run.
/// 4. Each tab still starts only its own function.
/// 5. VAD, 화자 인식 and 화자 학습 left 설정 › 음성 for the tabs that run them.
/// 6. Exactly one bottom-menu entry point remains, named 자동 자막.
///
/// The structure lives in view bodies, so the policy assertions are paired with
/// source assertions: a correct policy that the body ignores still ships the
/// wrong menu.
@MainActor
struct AutoCaptionMergedMenuTests {
    private static let menuPath = "Taption/UI/Release/WaveformVADRunPopupView.swift"
    private static let panelPath = "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
    private static let canvasPopupsPath = "Taption/UI/Release/EditorCanvasView+Popups.swift"

    // MARK: - 1. Tab structure

    @Test func autoCaptionIsTheFirstTabAheadOfTheAdoptedVideoAnalysisTabs() {
        #expect(
            WaveformVADRunPopupView.Tab.allCases == [.autoCaption, .vad, .cut, .speaker]
        )
        // The adopted tabs keep their identifiers, so existing automation and
        // the beta-device tab request still resolve.
        #expect(WaveformVADRunPopupView.Tab.autoCaption.rawValue == "auto_caption")
        #expect(WaveformVADRunPopupView.Tab.vad.rawValue == "vad")
        #expect(WaveformVADRunPopupView.Tab.cut.rawValue == "cut")
        #expect(WaveformVADRunPopupView.Tab.speaker.rawValue == "speaker")
    }

    @Test func menuRendersOneTabBarAndNamesItselfAutoCaption() throws {
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("\"button.video_analysis.tab.\\($0.rawValue)\""))
        #expect(menu.contains("case .autoCaption:"))
        #expect(menu.contains("autoCaptionTab"))
        // Header names the merged menu, not the retired one.
        #expect(menu.contains("uiText(key: \"menu.stt\", source: AppUIStrings.sttMenuTitle)"))
        #expect(!menu.contains("AppUIStrings.videoAnalysisMenuTitle"))
        #expect(menu.contains("AppUIStrings.autoCaptionMenuPopupSubtitle"))
    }

    // MARK: - 2/3. Pinned run bar and the combined run

    @Test func startAndStopArePinnedOutsideTheTabSwitch() throws {
        let menu = try sourceFile(Self.menuPath)
        let body = try sourceSlice(menu, from: "var body: some View", to: "private var header")

        // The tab switch renders inside the scroll area; the run bar is a
        // sibling of it, so neither control depends on the selected tab.
        let switchIndex = try #require(body.range(of: "switch selectedTab {")?.lowerBound)
        let runBarIndex = try #require(body.range(of: "runControlBar")?.lowerBound)
        #expect(switchIndex < runBarIndex)
        #expect(!body.contains("case .vad:\n                                runControlBar"))

        let runBar = try sourceSlice(
            menu,
            from: "private var runControlBar: some View {",
            to: "private var activeRunSummary"
        )
        #expect(runBar.contains("button.auto_caption_menu.start"))
        #expect(runBar.contains("button.auto_caption_menu.stop"))
        #expect(runBar.contains("onStartCombinedRun(appliedSettings"))
        #expect(runBar.contains("onStopRun()"))
        #expect(runBar.contains("isEnabled: canStartCombinedRun"))
        #expect(runBar.contains("isEnabled: isAnyRunActive"))
        // One progress surface for the combined run.
        #expect(menu.contains("progress.auto_caption_menu.run"))
    }

    @Test func combinedRunReusesTheExistingEntryPointsInDependencyOrder() throws {
        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")

        // Head of the run: Auto Caption, which already drives VAD preflight and
        // concurrent cut analysis.
        #expect(run.contains("func startCombinedAutoCaptionMenuRun()"))
        #expect(run.contains("startWhisperRecognition()"))
        #expect(run.contains("autoCaptionRunStartsSpeakerRecognition = isSpeakerRecognitionEnabled"))
        // Tail of the run: speaker recognition, after captions exist.
        #expect(run.contains("func startSpeakerRecognitionIfArmedByCombinedRun()"))
        #expect(run.contains("startSpeakerDiarization()"))
        // 정지 cancels every lane the run can start.
        #expect(run.contains("stopWhisperRecognition()"))
        #expect(run.contains("cancelBackgroundCutBoundaryDetection(reason: \"auto_caption_menu_stop\")"))
        #expect(run.contains("cancelSpeakerDiarization(reason: \"auto_caption_menu_stop\")"))
        #expect(run.contains("stopCombinedAutoCaptionMenuRunSpeechRegionWork()"))
        // Review fix: the stop owns only the VAD lane. `cancelWaveformLoad`
        // would also kill the open project's waveform peaks load, which this run
        // never started, and would leave the lane on `.loading` when the stop
        // lands before a load task exists. Code only — the comment that explains
        // why the call is gone must not falsify the assertion.
        #expect(!Self.strippingComments(run).contains("cancelWaveformLoad("))
        #expect(run.contains("waveformSpeechRegionSession.cancel(resetRequestID: true)"))
        #expect(run.contains("waveformSpeechRegionLoadState = .cancelled(requestID: requestID)"))
        // No new analysis engine is introduced by the merge.
        #expect(!run.contains("Task {"))
        #expect(!run.contains("Detector"))

        // The existing recognition pipelines are what consume the armed flag,
        // right after the unchanged cut-gap alignment pass.
        for path in [
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift",
            "Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift"
        ] {
            let execution = try sourceFile(path)
            #expect(execution.contains("applyAutoCaptionCutGapAlignmentIfArmedAtStart()"))
            #expect(execution.contains("startSpeakerRecognitionIfArmedByCombinedRun()"))
            // Review fix: consume-or-clear. Only a COMPLETED pass consumes the
            // arm; every other exit of the recognition body — cancellation,
            // failure, a refused permission, abandonment — clears it at
            // teardown. A unit test cannot unwind a live recognition task, so
            // the `defer` placement is pinned here: it must sit in the teardown
            // region beside the task-clearing defer, not inside a success
            // branch that a failed run never reaches.
            let teardown = try sourceSlice(
                execution,
                from: "defer { whisperUserRecognitionTask = nil }",
                to: "do {"
            )
            #expect(teardown.contains("disarmCombinedAutoCaptionMenuRunSpeakerRecognition("))
            #expect(teardown.contains("reason: \"recognition_teardown\""))
        }

        // A stop is synchronous while task cancellation is not, so the stop
        // disarms directly instead of waiting for the teardown defer.
        let whisperStop = try sourceSlice(
            try sourceFile("Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"),
            from: "func stopWhisperRecognition() {",
            to: "sourceSubtitleRecognitionTask?.cancel()"
        )
        #expect(whisperStop.contains("disarmCombinedAutoCaptionMenuRunSpeakerRecognition("))

        // Closing the project or leaving the editor is terminal for the arm too.
        let playback = try sourceFile("Taption/UI/Release/ContentViewModel+Playback.swift")
        #expect(playback.contains(
            "disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: \"exit_editor_session\")"
        ))
        #expect(playback.contains(
            "disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: \"close_current_video\")"
        ))

        // Auto Caption already owned the VAD + cut lanes; the merge did not
        // re-implement them.
        let whisper = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        #expect(whisper.contains("components: [.autoCaption, .vad, .videoCutAnalysis]"))
        #expect(whisper.contains("startVideoClipAnalysisDetection("))
        #expect(whisper.contains("startWhisperRecognitionWaveformVADPreflightIfNeeded("))
    }

    /// The combined 시작 inherits Auto Caption's unchanged start guard: an
    /// unselected or undownloaded STT1 cannot start a run.
    @Test func combinedStartKeepsTheUndownloadedModelGuard() {
        let undownloaded = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: undownloaded)
                != .startRecognition
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: WhisperRecognitionMenuState(modelSelectionOrder: [])
            ) == .promptModelSelection
        )
        let ready = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: ready) == .startRecognition
        )
    }

    // MARK: - 4. Individual per-tab starts

    @Test func everyTabKeepsItsOwnStart() throws {
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("button.waveform_vad_run.start"))
        #expect(menu.contains("button.waveform_vad_run.clip_analysis"))
        #expect(menu.contains("button.video_analysis.speaker_recognition"))

        let panel = try sourceFile(Self.panelPath)
        #expect(panel.contains("button.stt_popup.start"))
        #expect(panel.contains("AppUIStrings.autoCaptionStartButtonTitle"))

        // Each individual start still calls exactly its own model entry point.
        let canvas = try sourceFile(Self.canvasPopupsPath)
        #expect(canvas.contains("onStartWhisperRecognition()"))
        #expect(canvas.contains("onStartWaveformVADDetection()"))
        #expect(canvas.contains("onStartVideoClipAnalysis()"))
        #expect(canvas.contains("onStartSpeakerDiarization()"))
        #expect(canvas.contains("onStartCombinedAutoCaptionRun()"))
        #expect(canvas.contains("onStopRun: onStopCombinedAutoCaptionRun"))
    }

    // MARK: - 5. Settings relocation

    @Test func vadAndSpeakerSettingsLeftSettingsForTheirTabs() throws {
        let settingsCategories = try sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
        )
        let speechCategory = try sourceSlice(
            settingsCategories,
            from: "var speechCategoryContent: some View {",
            to: "var systemCategoryContent: some View {"
        )
        #expect(!speechCategory.contains("vadSettingsSection"))
        #expect(!speechCategory.contains("speakerRecognitionToggle"))
        #expect(!speechCategory.contains("speakerLearningToggle"))

        let speakerSettings = try sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+SpeakerSettings.swift"
        )
        #expect(!speakerSettings.contains("var speakerRecognitionToggle"))
        #expect(!speakerSettings.contains("var speakerLearningToggle"))

        // The controls themselves moved verbatim, identifiers included, so a
        // persisted value keeps the same meaning and automation still finds it.
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("toggle.settings.speaker_recognition_enabled"))
        #expect(menu.contains("toggle.settings.speaker_learning_enabled"))
        #expect(menu.contains("button.settings.speaker_learning.reset"))
        #expect(menu.contains("AppUIStrings.settingsSpeakerRecognitionTitle"))
        #expect(menu.contains("AppUIStrings.settingsSpeakerLearningTitle"))
        // VAD sensitivity/noise controls already lived in the VAD tab.
        #expect(menu.contains("button.waveform_vad_run.preset.increase"))
        #expect(menu.contains("toggle.waveform_vad_run.noise_suppression"))

        // The persisted stores and keys are untouched by the relocation.
        #expect(EditorInterfaceSettings().speakerRecognitionEnabled
            == EditorInterfaceSettings.defaultSpeakerRecognitionEnabled)
        #expect(EditorInterfaceSettings().waveformVADPresetLevel
            == EditorInterfaceSettings.defaultWaveformVADPresetLevel)
    }

    // MARK: - 6. One entry point

    @Test func onlyOneBottomMenuEntryOpensTheMergedMenu() throws {
        #expect(!BottomMenuItemID.allCases.map(\.rawValue).contains("vad"))
        #expect(!PhoneTabBarActionID.allCases.map(\.rawValue).contains("video_analysis"))

        let mainMenu = try sourceFile("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        #expect(!mainMenu.contains("onVADMenu"))
        #expect(mainMenu.contains("autoCaptionMenuInitialTab = .autoCaption"))

        let canvas = try sourceFile(Self.canvasPopupsPath)
        // Exactly one presentation of the merged menu.
        #expect(countOccurrences(of: "WaveformVADRunPopupView(", in: canvas) == 1)
        #expect(!canvas.contains("isWaveformVADPopupPresented"))
    }

    // MARK: - Owner build-36 addition: no "Subtitle Timing" heading

    @Test func subtitleTimingHeadingIsDeletedFromTheAutoCaptionTab() throws {
        // Code only: a comment that names the deleted label must not satisfy —
        // or falsify — an assertion about what the panel renders.
        let panel = try sourceFile(Self.panelPath)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        #expect(!panel.contains("sttSubtitleTimingSectionTitle"))
        #expect(!panel.contains("Subtitle Timing"))
        // The switch it used to head is still there, unchanged.
        #expect(panel.contains("toggle.stt_popup.align_cuts_and_gaps"))
        // The row directly follows the STT2 controls, so no gap is left behind.
        let content = try sourceSlice(
            panel,
            from: "private var popupContent: some View {",
            to: "private var header: some View {"
        )
        let stt2Index = try #require(content.range(of: "stt2Controls")?.lowerBound)
        let timingIndex = try #require(content.range(of: "subtitleTimingControls")?.lowerBound)
        let statusIndex = try #require(content.range(of: "statusPanel")?.lowerBound)
        #expect(stt2Index < timingIndex)
        #expect(timingIndex < statusIndex)
        #expect(countOccurrences(of: "sectionTitle(", in: content) == 1)
    }

    // MARK: - Helpers

    /// Drops whole-line `//` comments so a comment that names a removed call
    /// cannot satisfy — or falsify — an assertion about what the code does.
    static func strippingComments(_ source: String) -> String {
        source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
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
