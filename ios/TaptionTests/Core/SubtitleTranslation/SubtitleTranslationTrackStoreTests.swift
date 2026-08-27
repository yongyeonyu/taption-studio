import Foundation
import Testing
@testable import Taption

@Suite("Subtitle translation track persistence")
struct SubtitleTranslationTrackStoreTests {
    @Test func independentTracksRoundTripWithChecksumAndActiveSelection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "translation-store-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("My Project.fcpxml")
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: 12,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: [
                .init(clientIdentifier: source.id.uuidString, translatedText: "Hello")
            ]
        ))
        var state = SubtitleTranslationProjectState.initial
        state.isEnabled = true
        state.sourceLanguage = track.sourceLanguage
        state.targetLanguageTags = ["en"]
        let didInstall = state.install(track)
        #expect(didInstall)

        #expect(SubtitleTranslationTrackStore.save(state, projectURL: projectURL))
        #expect(SubtitleTranslationTrackStore.restore(projectURL: projectURL) == state)

        let fileURL = SubtitleTranslationTrackStore.fileURL(for: projectURL)
        var data = try Data(contentsOf: fileURL)
        data[data.startIndex] ^= 0x01
        try data.write(to: fileURL, options: .atomic)
        #expect(SubtitleTranslationTrackStore.restore(projectURL: projectURL) == nil)
    }
}
