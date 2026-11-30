import Foundation
import Testing
@testable import Taption

/// Regression for owner 2026-11-30 20:02: switching the recognition engine is a
/// setting change only — the edited caption track, its timing and its text stay
/// exactly as the user left them.
@MainActor
extension ContentViewModelTests {
    @Test func switchingTheRecognitionEngineKeepsTheEditedCaptionTrack() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let edited = [
            SubtitleSegment(
                index: 0,
                start: 0.5,
                end: 1.75,
                text: "직접 고친 첫 자막",
                source: "manual"
            ),
            SubtitleSegment(
                index: 1,
                start: 2.0,
                end: 3.25,
                text: "edited by the user",
                source: "manual"
            )
        ]
        model.subtitles = edited

        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingSpeechRecognitionEngine(.deepgram)
        )

        #expect(model.editorInterfaceSettings.speechRecognitionEngine == .deepgram)
        #expect(model.subtitles.map(\.text) == edited.map(\.text))
        #expect(model.subtitles.map(\.start) == edited.map(\.start))
        #expect(model.subtitles.map(\.end) == edited.map(\.end))
        #expect(model.subtitles.map(\.id) == edited.map(\.id))

        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingSpeechRecognitionEngine(.whisper)
        )

        #expect(model.editorInterfaceSettings.speechRecognitionEngine == .whisper)
        #expect(model.subtitles.map(\.text) == edited.map(\.text))
        #expect(model.subtitles.map(\.start) == edited.map(\.start))
    }
}
