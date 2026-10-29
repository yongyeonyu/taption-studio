//
//  SubtitleRowTimeTagSpeakerPopupPolicyTests.swift
//  TaptionTests
//
//  Owner 538 report guards:
//  A) Tapping a subtitle editor row's time tag opens the time/frame adjust
//     popup — pin the whole wiring chain (row button -> tap policy ->
//     onRequestTimeTagEdit -> requestSubtitleTimeEdit -> popup render) so a
//     refactor cannot silently drop one link again.
//  B) Tapping the row's "S1" speaker badge opens the direct speaker picker;
//     selection routes through the typed notification into the view model's
//     direct single-row setter, changing only speaker attribution.
//

import Foundation
import Testing
@testable import Taption

@MainActor
struct SubtitleRowTimeTagSpeakerPopupPolicyTests {
    // MARK: - A: time tag popup wiring guards

    @Test func timeTagButtonRoutesTapThroughTimeTagIntentPolicy() throws {
        let componentsSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let buttonSource = try sourceSlice(
            componentsSource,
            from: "var subtitleTimeTagButton: some View",
            to: "var speakerIconLane: some View"
        )
        #expect(buttonSource.contains("handleTimeTagTap()"))
        #expect(buttonSource.contains("button.subtitle_segment_select."))

        let rowSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        let handlerSource = try sourceSlice(
            rowSource,
            from: "func handleTimeTagTap()",
            to: "func selectRowIfDisplayMode()"
        )
        #expect(handlerSource.contains("SubtitleEditorTapGesturePolicy.timeTagIntent"))
        #expect(handlerSource.contains("onRequestTimeTagEdit(segment)"))
    }

    @Test func rowChromeKeepsTheOrdinarySelectionRouteWithoutMovementMode() throws {
        let rowSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        let chromeHandler = try sourceSlice(
            rowSource,
            from: "func selectRowIfDisplayMode()",
            to: "func handleSubtitleTextTap(count: Int)"
        )
        #expect(chromeHandler.contains("onSelectRow(segment.id)"))
        #expect(chromeHandler.contains("SubtitleEditorTapGesturePolicy.intent("))

        let panelSource = try sourceFile("Taption/UI/Release/SubtitleEditorPanelView.swift")
        #expect(!rowSource.contains("onCancelRowReorder"))
        #expect(!panelSource.contains("cancelActiveRowReorder"))
    }

    @Test func timeTagIntentOutsideEditingSessionRequestsTimeTagEdit() {
        #expect(
            SubtitleEditorTapGesturePolicy.timeTagIntent(hasActiveEditingSession: false)
                == .requestTimeTagEdit
        )
        // Keyboard edit-mode contract: inside an active session the tap
        // retargets the session instead of opening the popup.
        #expect(
            SubtitleEditorTapGesturePolicy.timeTagIntent(hasActiveEditingSession: true)
                == .beginTextEditing
        )
    }

    @Test func panelAndCanvasKeepTimeTagEditWiredToTimeEditPopup() throws {
        let panelSource = try sourceFile("Taption/UI/Release/SubtitleEditorPanelView.swift")
        #expect(panelSource.contains("onRequestTimeTagEdit: onRequestTimeTagEdit"))

        let primarySource = try sourceFile("Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift")
        #expect(primarySource.contains("onRequestTimeTagEdit: requestSubtitleTimeEdit"))

        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let requestSource = try sourceSlice(
            popupsSource,
            from: "func requestSubtitleTimeEdit(_ segment: SubtitleSegment)",
            to: "func commitSubtitleTimeEdit("
        )
        #expect(requestSource.contains("pendingSubtitleTimeEditDraft = SubtitleTimeEditDraftState("))

        let overlaySource = try sourceSlice(
            popupsSource,
            from: "if let draft = pendingSubtitleTimeEditDraft {",
            to: "if let speakerSavePrompt = subtitleSpeakerSavePrompt {"
        )
        #expect(overlaySource.contains("SubtitleTimeEditPopupView("))
    }

    @Test func subtitleTimeFormatSwitchPublishesConvertedPreviewImmediately() throws {
        let popupSource = try sourceFile("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let switchSource = try sourceSlice(
            popupSource,
            from: "private func switchDisplayFormat(",
            to: "private func frameEditRow("
        )

        #expect(switchSource.contains("displayFormat = nextFormat"))
        #expect(switchSource.contains("publishPreview()"))
        #expect(
            switchSource.range(of: "displayFormat = nextFormat")!.lowerBound
                < switchSource.range(of: "publishPreview()")!.lowerBound
        )
    }

    @Test func subtitleTimePopupOwnsExplicitLocalizedRippleCheckboxes() throws {
        let popupSource = try sourceFile("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let draftSource = try sourceSlice(
            popupSource,
            from: "struct SubtitleTimeEditDraftState: Equatable",
            to: "struct SubtitleTimeEditPopupView: View"
        )
        let popupBody = try sourceSlice(
            popupSource,
            from: "struct SubtitleTimeEditPopupView: View",
            to: "private struct RepeatingStepperButton: View"
        )

        #expect(draftSource.contains("var movesPreviousSubtitles = false"))
        #expect(draftSource.contains("var movesFollowingSubtitles = true"))
        #expect(popupBody.contains("AppUIStrings.subtitleTimeEditMovePreviousTitle"))
        #expect(popupBody.contains("AppUIStrings.subtitleTimeEditMoveFollowingTitle"))
        #expect(popupBody.contains("toggle.subtitle_time_edit.move_previous"))
        #expect(popupBody.contains("toggle.subtitle_time_edit.move_following"))
        #expect(popupBody.contains("SettingsPopupToggleControl("))
        #expect(popupBody.contains("SettingsPopupCard {"))
        #expect(popupBody.contains("movesPreviousSubtitles,"))
        #expect(popupBody.contains("movesFollowingSubtitles"))
    }

    @Test func subtitleTimePopupUsesThePreviousCenteredLayout() throws {
        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let overlaySource = try sourceSlice(
            popupsSource,
            from: "if let draft = pendingSubtitleTimeEditDraft {",
            to: "if let speakerSavePrompt = subtitleSpeakerSavePrompt {"
        )
        let popupViewSource = try sourceFile("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let popupBodySource = try sourceSlice(
            popupViewSource,
            from: "struct SubtitleTimeEditPopupView: View {",
            to: "@ViewBuilder\n    private var timeEditorRows: some View {"
        )

        #expect(overlaySource.contains("ZStack {"))
        #expect(popupBodySource.contains(".padding(.horizontal, TaptionDesignMetrics.largeSpacing)"))
        #expect(popupBodySource.contains(".padding(.vertical, TaptionDesignMetrics.roomySpacing)"))
        #expect(TaptionDesignMetrics.largeSpacing == 24)
        #expect(TaptionDesignMetrics.roomySpacing == 18)
        #expect(!overlaySource.contains("touchWidgetTrackpadInteractionFrame"))
        #expect(!overlaySource.contains("trackpadFrame.midY"))
    }

    @Test func subtitleTimePopupExcludesItsModalBoundsFromVideoTapOwnership() throws {
        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let overlaySource = try sourceSlice(
            popupsSource,
            from: "if let draft = pendingSubtitleTimeEditDraft {",
            to: "if let speakerSavePrompt = subtitleSpeakerSavePrompt {"
        )

        #expect(overlaySource.contains("SubtitleTimeEditPopupView("))
        #expect(overlaySource.contains("onTapGesture(perform: cancelSubtitleTimeEditPopup)"))
        let fullModalFrame = try #require(
            overlaySource.range(of: ".frame(maxWidth: .infinity, maxHeight: .infinity)")
        )
        let exclusionRegistration = try #require(
            overlaySource.range(of: ".background(VideoSurfaceControlExclusion())")
        )
        #expect(fullModalFrame.upperBound < exclusionRegistration.lowerBound)
    }

    // MARK: - A: editing-gate regression (root cause of the dead popup)

    /// Root cause of the owner 538 report: project open seeds the triangle
    /// zoom from the frame-quantized duration (owner B5, `totalFrames`),
    /// while the editing gate reads the raw asset duration after media
    /// attaches. When the raw duration rounds DOWN to `totalFrames` the gate
    /// threshold sits up to half a frame above the seeded scale, and the old
    /// absolute 1e-4 epsilon classified the freshly opened project as
    /// read-only — silently disabling the time-tag popup, speaker badges and
    /// Del on every subtitle editor row.
    @Test func triangleSeededProjectOpenStaysEditableWhenRawDurationRoundsDown() {
        let fps = 29.97
        let window = 15.0
        let totalFrames = 53_946
        let quantizedDuration = FrameTimeQuantizer.time(for: totalFrames, fps: fps)
        // Raw asset duration 0.4 frame longer: still rounds to the same
        // totalFrames, but exceeds the quantized duration used by the seed.
        let rawDuration = quantizedDuration + 0.4 / fps
        #expect(FrameTimeQuantizer.frameCount(duration: rawDuration, fps: fps) == totalFrames)

        let seededScale = TimelineZoomState.triangleZoomScale(
            totalDuration: quantizedDuration,
            visibleSeconds: window
        )
        var state = TimelineZoomState()
        state.zoomToScale(seededScale, probeSource: "test.triangle_seed")

        #expect(state.allowsTimelineEditing(
            totalDuration: rawDuration,
            detailWindowDuration: window
        ))
    }

    @Test func exactTrianglePresetRemainsEditable() {
        let duration = 1800.0
        let window = 15.0
        var state = TimelineZoomState()
        state.setVisibleDuration(
            seconds: window,
            totalDuration: duration,
            probeSource: "test.triangle_button"
        )
        #expect(state.allowsTimelineEditing(
            totalDuration: duration,
            detailWindowDuration: window
        ))
    }

    @Test func genuineOverviewZoomStaysReadOnly() {
        let duration = 1800.0
        let window = 15.0
        let threshold = TimelineZoomState.timelineEditingScaleThreshold(
            totalDuration: duration,
            detailWindowDuration: window
        )
        // One discrete zoom-out step below the triangle preset must remain a
        // read-only overview; the sub-frame tolerance must not leak this far.
        var state = TimelineZoomState()
        state.zoomToScale(threshold / 1.5, probeSource: "test.overview")
        #expect(!state.allowsTimelineEditing(
            totalDuration: duration,
            detailWindowDuration: window
        ))
    }

    // MARK: - A: overview-zoom reachability (owner build 38)

    /// Owner (build 38, device): "태그 눌러서 시간 조정하는 메뉴 사라짐".
    ///
    /// The numbers come from the owner's own session log
    /// (`TaptionLogs-20260805-185038`): project 1692.583 s with an 8 s zoom
    /// window, so the triangle threshold is 211.573. Two subtitle boundary
    /// drags COMMITTED at zoom scale 175.568 (`subtitle_boundary_adjusted`
    /// 09:49:03.737 and 09:49:08.289), then nine time-tag taps at that same
    /// scale produced only `subtitle_select_from_editor`.
    ///
    /// The zoom gate itself is correct and must stay false here — this pins
    /// that the time-tag popup no longer depends on it.
    @Test func ownerBuild38OverviewZoomKeepsTheTimeTagReachable() {
        let totalDuration = 1692.5833333333333
        let detailWindow = 8.0
        let observedScale = 175.568

        #expect(
            TimelineZoomState.timelineEditingScaleThreshold(
                totalDuration: totalDuration,
                detailWindowDuration: detailWindow
            ) == 211.57291666666666
        )
        #expect(!TimelineZoomState(scale: observedScale).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(
            SubtitleEditorTimeTagInteractionPolicy.isAvailable(
                showsTimeTags: true,
                isGap: false
            )
        )
    }

    @Test func timeTagAvailabilityFollowsTheDrawnTagOnRealSubtitleRows() {
        #expect(
            SubtitleEditorTimeTagInteractionPolicy.isAvailable(
                showsTimeTags: true,
                isGap: false
            )
        )
        // No drawn tag, no tap target.
        #expect(
            !SubtitleEditorTimeTagInteractionPolicy.isAvailable(
                showsTimeTags: false,
                isGap: false
            )
        )
        // A silence row's tags keep the editing gate they always had.
        #expect(
            !SubtitleEditorTimeTagInteractionPolicy.isAvailable(
                showsTimeTags: true,
                isGap: true
            )
        )
    }

    @Test func timeTagStaysTouchableWhenTheTimelineIsReadOnly() throws {
        let componentsSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let buttonSource = try sourceSlice(
            componentsSource,
            from: "var subtitleTimeTagButton: some View",
            to: "var speakerIconLane: some View"
        )
        #expect(buttonSource.contains("allowsContentEditing || allowsTimeTagInteraction"))

        let rowSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        #expect(rowSource.contains("SubtitleEditorTimeTagInteractionPolicy.isAvailable"))
        let handlerSource = try sourceSlice(
            rowSource,
            from: "func handleTimeTagTap()",
            to: "func selectRowIfDisplayMode()"
        )
        #expect(handlerSource.contains("guard allowsContentEditing || allowsTimeTagInteraction else"))

        // The panel's read-only lid must not cover the button the row just
        // kept alive.
        let panelSource = try sourceFile("Taption/UI/Release/SubtitleEditorPanelView.swift")
        #expect(panelSource.contains("let allowsTimeTagInteraction"))
        #expect(panelSource.contains(
            "allowsEditing || allowsSpeakerBadgeInteraction || allowsTimeTagInteraction"
        ))
        #expect(panelSource.contains(
            "!allowsEditing && !allowsSpeakerBadgeInteraction && !allowsTimeTagInteraction"
        ))
    }

    // MARK: - B: speaker badge picker wiring guards

    @Test func speakerBadgeOpensPickerInsteadOfBlindCycling() throws {
        let componentsSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let laneSource = try sourceSlice(
            componentsSource,
            from: "var speakerIconLane: some View",
            to: "var currentSpeakerAssignments: [String?]"
        )
        #expect(laneSource.contains("speakerPickerLineIndex = lineIndex"))
        #expect(laneSource.contains("SubtitleRowSpeakerPickerView("))
        #expect(laneSource.contains("postSpeakerAssignment("))
        #expect(laneSource.contains("DispatchQueue.main.async"))
        #expect(!laneSource.contains("selectRowPreservingEditingIfNeeded()"))
        #expect(!laneSource.contains("onAssignNextSpeaker("))

        #expect(componentsSource.contains("button.subtitle_row.speaker_badge."))
        #expect(componentsSource.contains("popover.subtitle_row.speaker_picker"))
        #expect(componentsSource.contains("button.subtitle_row.speaker_option."))
    }

    @Test func speakerBadgeStaysTouchableWhenTheTimelineIsReadOnly() throws {
        #expect(
            SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(
                showsSpeakerIcon: true,
                isGap: false
            )
        )

        let panelSource = try sourceFile("Taption/UI/Release/SubtitleEditorPanelView.swift")
        #expect(panelSource.contains("let allowsSpeakerBadgeInteraction"))
        #expect(panelSource.contains("allowsEditing || allowsSpeakerBadgeInteraction"))
        #expect(panelSource.contains("!allowsEditing && !allowsSpeakerBadgeInteraction"))

        let componentsSource = try sourceFile(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        let badgeButtonSource = try sourceSlice(
            componentsSource,
            from: "struct SubtitleRowSpeakerBadgeButton: View",
            to: "private extension EdgeInsets"
        )
        #expect(!badgeButtonSource.contains("allowsContentEditing"))
        #expect(!badgeButtonSource.contains(".disabled("))
    }

    @Test func softWrappedSingleLineKeepsOneSpeakerBadge() throws {
        let text = String(
            repeating: "A long subtitle without a newline ",
            count: 8
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: text,
            speaker: "00"
        )

        let explicitLineCount =
            SubtitleMultilineTextPolicy.explicitLineCount(for: text)
        #expect(explicitLineCount == 1)
        #expect(
            segment.resolvedSpeakerLineAssignments(
                lineCount: explicitLineCount
            ).count == 1
        )

        let componentsSource = try sourceFile(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        let assignmentsSource = try sourceSlice(
            componentsSource,
            from: "var currentSpeakerAssignments: [String?]",
            to: "var displayedLineCount: Int"
        )
        #expect(
            assignmentsSource.contains(
                "SubtitleMultilineTextPolicy.explicitLineCount"
            )
        )

        let panelSource = try sourceFile(
            "Taption/UI/Release/SubtitleEditorPanelView.swift"
        )
        #expect(
            panelSource.contains(
                "lineCount: SubtitleMultilineTextPolicy.explicitLineCount"
            )
        )
    }

    @Test func contentViewAppliesSpeakerPickerSelectionThroughDirectSetter() throws {
        let contentViewSource = try sourceFile("Taption/ContentView.swift")
        #expect(contentViewSource.contains("SubtitleRowSpeakerAssignmentNotification.name"))
        #expect(contentViewSource.contains("model.assignSpeaker("))
    }

    @Test func speakerAssignmentNotificationPayloadRoundTrips() {
        let segmentID = UUID()
        let userInfo = SubtitleRowSpeakerAssignmentNotification.userInfo(
            segmentID: segmentID,
            speakerID: "01",
            lineIndex: 1,
            lineCount: 2
        )
        let payload = SubtitleRowSpeakerAssignmentNotification.payload(from: userInfo)
        #expect(payload == SubtitleRowSpeakerAssignmentNotification.Payload(
            segmentID: segmentID,
            speakerID: "01",
            lineIndex: 1,
            lineCount: 2
        ))

        let noneInfo = SubtitleRowSpeakerAssignmentNotification.userInfo(
            segmentID: segmentID,
            speakerID: nil,
            lineIndex: nil,
            lineCount: nil
        )
        let nonePayload = SubtitleRowSpeakerAssignmentNotification.payload(from: noneInfo)
        #expect(nonePayload == SubtitleRowSpeakerAssignmentNotification.Payload(
            segmentID: segmentID,
            speakerID: nil,
            lineIndex: nil,
            lineCount: nil
        ))

        #expect(SubtitleRowSpeakerAssignmentNotification.payload(from: nil) == nil)
        #expect(SubtitleRowSpeakerAssignmentNotification.payload(from: [:]) == nil)
    }

    // MARK: - B: direct setter behavior (invariant: only speaker changes)

    @Test func assignSpeakerSetsExactSpeakerAndRegistersUndo() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Speaker test", speaker: "00")
        model.subtitles = [segment]

        model.assignSpeaker("02", to: segment.id, lineIndex: 0, lineCount: 1)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].speaker == "02")
        #expect(model.subtitles[0].id == segment.id)
        #expect(model.subtitles[0].start == segment.start)
        #expect(model.subtitles[0].end == segment.end)
        #expect(model.subtitles[0].text == segment.text)
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
        #expect(model.canUndoSubtitleEdit == true)

        model.undoSubtitleEdit()
        #expect(model.subtitles[0].speaker == "00")
    }

    @Test func assignSpeakerNoneClearsOnlyTargetLine() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "02"]
        )
        model.subtitles = [segment]

        model.assignSpeaker(nil, to: segment.id, lineIndex: 1, lineCount: 2)

        #expect(model.subtitles[0].resolvedSpeakerLineAssignments(lineCount: 2) == ["00", nil])
        #expect(model.subtitles[0].start == segment.start)
        #expect(model.subtitles[0].end == segment.end)
        #expect(model.subtitles[0].text == segment.text)
    }

    @Test func assignSpeakerSameValueIsNoOpWithoutUndoEntry() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Same", speaker: "01")
        model.subtitles = [segment]

        model.assignSpeaker("01", to: segment.id, lineIndex: 0, lineCount: 1)

        #expect(model.subtitles[0].speaker == "01")
        #expect(model.canUndoSubtitleEdit == false)
    }

    // MARK: - helpers

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
    }

    private func sourceSlice(_ source: String, from startToken: String, to endToken: String) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }
}
