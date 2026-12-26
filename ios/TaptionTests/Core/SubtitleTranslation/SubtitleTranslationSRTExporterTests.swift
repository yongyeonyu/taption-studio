import Foundation
import Testing
@testable import Taption

@Suite("Translated SRT export")
struct SubtitleTranslationSRTExporterTests {
    @Test func fiveTranslatedOnlyFilesKeepExactOrderTimingAndDistinctContents() throws {
        let source = [
            SubtitleSegment(index: 1, start: 1.234, end: 2.345, text: "첫째"),
            SubtitleSegment(index: 2, start: 3.456, end: 5.678, text: "둘째")
        ]
        let languages = ["en", "ja", "fr", "de", "es"]
        let tracks = try languages.map { language -> SubtitleTranslationTrack in
            try #require(SubtitleTranslationTrackBuilder.build(
                sourceSegments: source,
                sourceRevision: 4,
                sourceLanguage: .init(languageTag: "ko", origin: .recognitionMetadata),
                targetLanguageTag: language,
                providerID: .apple,
                outputStyle: .translatedOnly,
                responses: source.map {
                    .init(
                        clientIdentifier: $0.id.uuidString,
                        translatedText: "\(language)-\($0.index)"
                    )
                }
            ))
        }
        let plans = try SubtitleTranslationSRTExporter.plans(
            tracks: tracks,
            baseStem: "My Video 01",
            localizedLanguageName: { "name-\($0)" }
        )
        #expect(plans.count == 5)
        #expect(Set(plans.map(\.filename)).count == 5)
        #expect(plans[0].filename == "My Video 01_name-en.srt")
        #expect(Set(plans.map(\.content)).count == 5)
        for plan in plans {
            let parsed = SRTParser.parse(plan.content)
            #expect(parsed.count == 2)
            #expect(abs(parsed[0].start - source[0].start) <= 0.000_51)
            #expect(abs(parsed[1].end - source[1].end) <= 0.000_51)
        }
    }

    @Test func localizedFilenameCollisionFailsBeforeAnyDirectoryIsPublished() throws {
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        let tracks = try ["en", "ja"].map { language in
            try #require(SubtitleTranslationTrackBuilder.build(
                sourceSegments: [source],
                sourceRevision: 1,
                sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
                targetLanguageTag: language,
                providerID: .apple,
                outputStyle: .translatedOnly,
                responses: [
                    .init(
                        clientIdentifier: source.id.uuidString,
                        translatedText: language
                    )
                ]
            ))
        }
        #expect(throws: SubtitleTranslationSRTExportError.self) {
            _ = try SubtitleTranslationSRTExporter.plans(
                tracks: tracks,
                baseStem: "Video/Name",
                localizedLanguageName: { _ in "Same" }
            )
        }
    }

    @Test func translationAndOriginalAllowsMultipleTargetsAndPreservesOrder() throws {
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        let tracks = try ["en", "ja"].map { language in
            try #require(SubtitleTranslationTrackBuilder.build(
                sourceSegments: [source],
                sourceRevision: 1,
                sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
                targetLanguageTag: language,
                providerID: .apple,
                outputStyle: .translationAndOriginal,
                responses: [
                    .init(
                        clientIdentifier: source.id.uuidString,
                        translatedText: language
                    )
                ]
            ))
        }
        let plans = try SubtitleTranslationSRTExporter.plans(
            tracks: tracks,
            baseStem: "Video",
            localizedLanguageName: { $0 == "ja" ? "일본어" : "영어" }
        )
        #expect(plans.map(\.filename) == ["Video_영어.srt", "Video_일본어.srt"])
        #expect(plans[0].content.contains("en\n(원문)"))
        #expect(plans[1].content.contains("ja\n(원문)"))

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "translation-srt-individual-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let urls = try SubtitleTranslationSRTExporter.writeIndividualFilesAtomically(
            plans,
            to: root.appendingPathComponent("files", isDirectory: true)
        )
        #expect(urls.map(\.lastPathComponent) == ["Video_영어.srt", "Video_일본어.srt"])
        for url in urls {
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test func writeAtomicallyPublishesCompleteSetOrNothing() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent(
            "translation-srt-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fileManager.removeItem(at: root) }
        let destination = root.appendingPathComponent("My Video_SRT", isDirectory: true)
        let plans = [
            SubtitleTranslationSRTDocumentPlan(
                targetLanguageTag: "en",
                filename: "My Video_English.srt",
                content: "1\n00:00:00,000 --> 00:00:01,000\nHello\n"
            ),
            SubtitleTranslationSRTDocumentPlan(
                targetLanguageTag: "ja",
                filename: "My Video_Japanese.srt",
                content: "1\n00:00:00,000 --> 00:00:01,000\nこんにちは\n"
            )
        ]

        try SubtitleTranslationSRTExporter.writeAtomically(
            plans,
            to: destination,
            fileManager: fileManager
        )

        let filenames = try fileManager.contentsOfDirectory(
            at: destination,
            includingPropertiesForKeys: nil
        ).map(\.lastPathComponent).sorted()
        #expect(filenames == ["My Video_English.srt", "My Video_Japanese.srt"])
        #expect(try String(
            contentsOf: destination.appendingPathComponent("My Video_Japanese.srt"),
            encoding: .utf8
        ).contains("こんにちは"))
        let parentEntries = try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        )
        #expect(parentEntries == [destination])
    }

    @Test func writeAtomicallyLeavesDestinationAbsentOnInvalidMember() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent(
            "translation-srt-failure-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fileManager.removeItem(at: root) }
        let destination = root.appendingPathComponent("Export", isDirectory: true)
        let plans = [
            SubtitleTranslationSRTDocumentPlan(
                targetLanguageTag: "en",
                filename: "English.srt",
                content: "valid"
            ),
            SubtitleTranslationSRTDocumentPlan(
                targetLanguageTag: "ja",
                filename: "nested/Japanese.srt",
                content: "invalid member path"
            )
        ]

        #expect(throws: SubtitleTranslationSRTExportError.self) {
            try SubtitleTranslationSRTExporter.writeAtomically(
                plans,
                to: destination,
                fileManager: fileManager
            )
        }
        #expect(!fileManager.fileExists(atPath: destination.path))
        if fileManager.fileExists(atPath: root.path) {
            let entries = try fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil
            )
            #expect(entries.isEmpty)
        }
    }

    @Test func filenameSanitizerPreservesCaseAndSpacesButRemovesIllegalCharacters() {
        #expect(
            SubtitleTranslationSRTExporter.sanitizeFilenameComponent(
                "  My Video: Final/01  "
            ) == "  My Video_ Final_01  "
        )
        #expect(
            SubtitleTranslationSRTExporter.sanitizeFilenameComponent(
                "A  Mixed CASE Name"
            ) == "A  Mixed CASE Name"
        )
        #expect(
            SubtitleTranslationSRTExporter.sanitizeFilenameComponent(" /:<> ")
                == " ____ "
        )
    }
}
