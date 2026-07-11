import Foundation

#if DEBUG

extension ContentViewModel {
    /// In-process re-expression of the assertion-class (non-physical-gesture)
    /// voice-input panel XCUITests. Drives `ContentViewModel` directly instead of
    /// `XCUIApplication` taps so the in-app Test Console covers the pure
    /// state/model assertions of:
    ///   - testVoiceBoundaryPanelCreatesTemporarySegment (boundary panel creates a
    ///     temporary placeholder segment)
    ///   - testVoiceSpeechPanelAppliesMockTranscriptToPlaceholder (speech panel
    ///     applies a recognized transcript onto the placeholder)
    ///   - testVoiceLiveVADPanelAppliesMockDetectedSegments (live-VAD panel applies
    ///     the detected segments as subtitles)
    ///
    /// All three seams are callable in-process on `ContentViewModel`:
    /// `createTemporaryVoiceInputSegment(startFrame:endFrame:)`,
    /// `applyVoiceInputTranscript(_:to:sourceLabel:segmentIndex:)`, and
    /// `applyVoiceInputVADTranscriptions(_:fallbackSourceLabel:)` — the same
    /// methods the boundary/speech/live-VAD panel closures invoke.
    ///
    /// The "tapping outside cancels the live-VAD panel" XCUITest
    /// (testVoiceLiveVADPanelCancelsWhenTappingOutsidePanel) is intentionally NOT
    /// covered here: its assertion is purely about panel-presentation dismissal
    /// (`cancelVoiceInputLiveVADSession()` clears `voiceInputLiveVADSessionState`)
    /// with no VM-observable subtitle/segment model change, so there is nothing to
    /// assert beyond the SwiftUI dismiss the console cannot drive.
    func performVoicePanelAssertionsBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var failures: [String] = []

        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            emitVoicePanelAssertionsCompletion(
                configuration: configuration,
                proofLogger: proofLogger,
                startedUptime: startedUptime,
                failures: ["media_missing"]
            )
            return
        }

        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 500_000_000)

        let fps = canvasVideoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: 2.0, fps: fps, mode: .nearest)

        // Sub-case 1: boundary panel creates a temporary placeholder segment.
        resetVoicePanelTimeline()
        let createdSegment = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
        if !createdSegment { failures.append("boundary_create_returned_false") }
        if subtitles.count != 1 { failures.append("boundary_segment_count") }
        guard let placeholder = subtitles.first(where: { $0.id == selectedSubtitleID }) else {
            failures.append("boundary_selected_placeholder_missing")
            emitVoicePanelAssertionsCompletion(
                configuration: configuration,
                proofLogger: proofLogger,
                startedUptime: startedUptime,
                failures: failures
            )
            return
        }
        if !VoiceInputPlaceholderPolicy.isPendingPlaceholder(placeholder) {
            failures.append("boundary_not_pending_placeholder")
        }
        if placeholder.text != AppUIStrings.voiceInputPendingText {
            failures.append("boundary_placeholder_text")
        }
        proofLogger.log(
            "voice_panel_boundary_segment_created",
            fields: [
                "workflow": .string("voice_panel_assertions"),
                "sub_case": .string("boundary"),
                "segment_id": .string(placeholder.id.uuidString),
                "is_pending_placeholder": .bool(VoiceInputPlaceholderPolicy.isPendingPlaceholder(placeholder)),
                "status": .string("created")
            ]
        )

        // Sub-case 2: speech panel applies a recognized transcript to the placeholder.
        resetVoicePanelTimeline()
        _ = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
        let transcript = "Mock voice line"
        if let target = subtitles.first(where: { $0.id == selectedSubtitleID }) {
            let sourceLabel = SpeechAutoCaptionSegmentMapper.sourceLabel(
                for: .sfSpeechRecognizerOnDevice,
                localeIdentifier: effectiveVoiceInputLocaleIdentifier
            )
            applyVoiceInputTranscript(
                transcript,
                to: target.id,
                sourceLabel: sourceLabel,
                segmentIndex: target.index
            )
            if let applied = subtitles.first(where: { $0.id == target.id }) {
                if applied.text != transcript { failures.append("speech_transcript_text") }
                if !VoiceInputPlaceholderPolicy.isRecognizedTranscript(applied) {
                    failures.append("speech_not_recognized_transcript")
                }
                if VoiceInputPlaceholderPolicy.isPendingPlaceholder(applied) {
                    failures.append("speech_still_pending_placeholder")
                }
                proofLogger.log(
                    "voice_panel_speech_transcript_applied",
                    fields: [
                        "workflow": .string("voice_panel_assertions"),
                        "sub_case": .string("speech"),
                        "segment_id": .string(applied.id.uuidString),
                        "text_length": .int(applied.text.count),
                        "is_recognized_transcript": .bool(VoiceInputPlaceholderPolicy.isRecognizedTranscript(applied)),
                        "status": .string("applied")
                    ]
                )
            } else {
                failures.append("speech_segment_missing_after_apply")
            }
        } else {
            failures.append("speech_placeholder_missing")
        }

        // Sub-case 3: live-VAD panel applies the detected segments as subtitles.
        resetVoicePanelTimeline()
        let firstLine = "First live voice line"
        let secondLine = "Second live voice line"
        let transcriptions = [
            VoiceInputVADTranscription(
                segment: VoiceInputVADSegment(startTime: 2.2, endTime: 3.0),
                chunks: [
                    AppleSpeechTranscriptionChunk(
                        startTime: 2.2,
                        endTime: 3.0,
                        text: firstLine,
                        backend: .sfSpeechRecognizerOnDevice
                    )
                ]
            ),
            VoiceInputVADTranscription(
                segment: VoiceInputVADSegment(startTime: 3.4, endTime: 4.2),
                chunks: [
                    AppleSpeechTranscriptionChunk(
                        startTime: 3.4,
                        endTime: 4.2,
                        text: secondLine,
                        backend: .sfSpeechRecognizerOnDevice
                    )
                ]
            )
        ]
        let insertedCount = applyVoiceInputVADTranscriptions(
            transcriptions,
            fallbackSourceLabel: "Live VAD"
        )
        if insertedCount != 2 { failures.append("live_vad_inserted_count") }
        if subtitles.filter({ !$0.isGap }).count != 2 { failures.append("live_vad_segment_count") }
        if !subtitles.contains(where: { $0.text == firstLine }) {
            failures.append("live_vad_first_line_missing")
        }
        if !subtitles.contains(where: { $0.text == secondLine }) {
            failures.append("live_vad_second_line_missing")
        }
        proofLogger.log(
            "voice_panel_live_vad_segments_applied",
            fields: [
                "workflow": .string("voice_panel_assertions"),
                "sub_case": .string("live_vad"),
                "detected_segment_count": .int(transcriptions.count),
                "inserted_segment_count": .int(insertedCount),
                "status": .string(insertedCount > 0 ? "applied" : "empty")
            ]
        )

        emitVoicePanelAssertionsCompletion(
            configuration: configuration,
            proofLogger: proofLogger,
            startedUptime: startedUptime,
            failures: failures
        )
    }

    /// Clears the timeline so each voice-panel sub-case starts from a clean,
    /// overlap-free subtitle state (the boundary/live-VAD apply paths reject
    /// candidates that overlap existing non-gap segments).
    private func resetVoicePanelTimeline() {
        subtitles = []
        selectedSubtitleID = nil
    }

    private func emitVoicePanelAssertionsCompletion(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        startedUptime: TimeInterval,
        failures: [String]
    ) {
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("voice_panel_assertions")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["subtitle_count"] = .int(subtitles.count)
        fields["failure_count"] = .int(failures.count)
        fields["failures"] = .string(failures.joined(separator: ","))
        fields["status"] = .string(failures.isEmpty ? "ok" : "failed")
        // DEX-192: emit the standard workflow-completed row (matching
        // editor_workflow) so the zero-execution gate counts this assertion plan
        // as having executed units. The custom `voice_panel_*` proof rows above
        // are not in the gate's counted set; this one is.
        logAutomation("beta_device_test_voice_panel_assertions_completed", fields: fields)
        proofLogger.log("beta_device_test_voice_panel_assertions_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }
}
#endif
