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
    func unknownSourcesFallBackToShortReadableText() {
        #expect(
            SubtitleEditLogDisplayPolicy.displayText(
                forSource: "third_party_custom_source_name_that_is_too_long"
            ) == "Third party custom"
        )
        #expect(SubtitleEditLogDisplayPolicy.displayText(forSource: "   ") == nil)
    }
}
