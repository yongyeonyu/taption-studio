import Testing

@testable import Taption

struct SubtitleEditLogDisplayPolicyTests {
    @Test
    func unsavedChangesUseEditLogLabelsBeforeSourceLabels() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Progressive Draft",
                hasUnsavedTimingChange: true,
                hasUnsavedTextChange: true
            ) == "Text + timing"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Progressive Draft",
                hasUnsavedTextChange: true
            ) == "Text edit"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Progressive Draft",
                hasUnsavedTimingChange: true
            ) == "Timing edit"
        )
    }

    @Test
    func whisperSourcesStayShortButSpecific() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Progressive Draft"
            ) == "Whisper draft"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Progressive Silence"
            ) == "Whisper gap"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Small Device Proof"
            ) == "Whisper proof"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "WhisperKit Medium"
            ) == "Whisper medium"
        )
    }

    @Test
    func appleSpeechSourcesKeepCompactLocaleContext() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Apple Speech Legacy (ko-KR)"
            ) == "Apple legacy ko-KR"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Apple Speech Server (en_US)"
            ) == "Apple cloud en-US"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Apple Dictation"
            ) == "Dictation"
        )
    }

    @Test
    func manualImportAndSeedSourcesUseHumanLabels() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: SubtitleSegment.manualAddRowSource
            ) == "Manual"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "plain_text_seed"
            ) == "Plain text"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "ai_review_manual_srt"
            ) == "AI review"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "roughcut_sidecar"
            ) == "Rough cut"
        )
    }

    @Test
    func analysisStagesExposeResultsSkipsAndReviewState() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Whisper Large + VAD aligned"
            ) == "VAD result"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Auto Caption LoRA refinement"
            ) == "LoRA refined"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Deep Learning final timing"
            ) == "DL refined"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Cut boundary snap"
            ) == "Cut snapped"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Speaker diarization"
            ) == "Speaker assigned"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "Auto Caption"
            ) == "Auto caption"
        )
        #expect(SubtitleEditLogDisplayPolicy.displayText(forSource: "VAD skipped") == "VAD skipped")
        #expect(SubtitleEditLogDisplayPolicy.displayText(forSource: "LoRA skipped") == "LoRA skipped")
        #expect(SubtitleEditLogDisplayPolicy.displayText(forSource: "DL skipped") == "DL skipped")
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(forSource: "cut snap skipped")
                == "Cut snap skipped"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(forSource: "speaker skipped")
                == "Speaker skipped"
        )
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(forSource: "review required")
                == "Needs review"
        )
    }

    @Test
    func selectedRowContextUsesFrameClockTruthAndCompactSpeakerContext() {
        let fps = 29.97
        let segment = SubtitleSegment(
            index: 7,
            start: FrameClockSync.time(for: 60, fps: fps),
            end: FrameClockSync.time(for: 150, fps: fps),
            text: "Context",
            speaker: "S2"
        )

        #expect(
            SubtitleEditLogDisplayPolicy.contextText(for: segment, fps: fps)
                == "F60–150 · S2"
        )
    }

    @Test
    func unknownSourcesFallBackToShortReadableText() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "third_party_custom_source_name_that_is_too_long"
            ) == "Third party custom"
        )
        #expect(SubtitleEditLogDisplayPolicy.displayText(forSource: "   ") == nil)
    }
}
