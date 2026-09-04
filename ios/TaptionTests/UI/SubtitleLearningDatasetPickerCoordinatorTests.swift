import Foundation
import TaptionSubtitleLearningKit
import Testing
@testable import Taption

@MainActor
struct SubtitleLearningDatasetPickerCoordinatorTests {
    @Test
    func fileSelectionSeparatesMediaAndPairedSubtitle() {
        let coordinator = SubtitleLearningDatasetPickerCoordinator()
        coordinator.chooseFiles()

        let mediaURL = URL(fileURLWithPath: "/tmp/sample.mov")
        let subtitleURL = URL(fileURLWithPath: "/tmp/sample.srt")
        coordinator.handleFileImport(.success([mediaURL, subtitleURL]))

        #expect(coordinator.source == .files)
        #expect(coordinator.selectedMediaURL == mediaURL)
        #expect(coordinator.pairedSubtitleURL == subtitleURL)
        #expect(coordinator.selection.source == .files)
    }

    @Test
    func photosSelectionKeepsAssetAndRequestsSubtitlePair() {
        let coordinator = SubtitleLearningDatasetPickerCoordinator()
        coordinator.choosePhotosAlbum()
        #expect(coordinator.source == .photosAlbum)
        #expect(coordinator.isPhotosPickerPresented)
        #expect(coordinator.selection.pairedSubtitleURL == nil)
    }

    @Test
    func currentProjectClearsExternalSelection() {
        let coordinator = SubtitleLearningDatasetPickerCoordinator()
        let mediaURL = URL(fileURLWithPath: "/tmp/sample.mov")
        let subtitleURL = URL(fileURLWithPath: "/tmp/sample.srt")
        coordinator.chooseFiles()
        coordinator.handleFileImport(.success([mediaURL, subtitleURL]))

        coordinator.chooseCurrentProject()

        #expect(coordinator.selection == SubtitleLearningDatasetSelection(
            source: .currentProject,
            mediaURL: nil,
            photoAssetIdentifier: nil,
            pairedSubtitleURL: nil
        ))
    }

    @Test
    func unsupportedAndDuplicateSubtitleSelectionsFailClosed() {
        let coordinator = SubtitleLearningDatasetPickerCoordinator()
        coordinator.handlePairedSubtitleImport(.success([
            URL(fileURLWithPath: "/tmp/sample.txt")
        ]))
        #expect(coordinator.lastError == .unsupportedSubtitleFile)

        coordinator.handleFileImport(.success([
            URL(fileURLWithPath: "/tmp/a.mov"),
            URL(fileURLWithPath: "/tmp/a.srt"),
            URL(fileURLWithPath: "/tmp/b.srt")
        ]))
        #expect(coordinator.lastError == .multipleSubtitleFiles)
    }

    @Test
    func jsonDocumentRetainsExportData() {
        let expected = Data("{\"schema\":1}".utf8)
        let document = SubtitleLearningJSONDocument(data: expected)
        #expect(document.data == expected)
    }

    @Test
    func viewModelBuildsDatasetAndAddsLanguage() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleLearningDatasetPickerTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = SubtitleLearningViewModel(
            directory: directory,
            languages: ["kor"],
            builtinProvider: { _ in (false, false) }
        )
        #expect(model.addLanguage("jpn"))
        #expect(!model.addLanguage("jpn"))

        model.prepareDataset(
            captions: [
                SubtitleSegment(index: 1, start: 0, end: 2, text: "안녕하세요"),
                SubtitleSegment(index: 2, start: 2, end: 4, text: "반갑습니다")
            ],
            languageTag: "ko-KR",
            sourceRevision: 7,
            selection: SubtitleLearningDatasetSelection(
                source: .currentProject,
                mediaURL: nil,
                photoAssetIdentifier: nil,
                pairedSubtitleURL: nil
            )
        )

        #expect(model.datasetManifest?.examples.count == 2)
        let exported = try #require(model.datasetExportData())
        let manifest = try JSONDecoder().decode(
            SubtitleLearningDatasetManifest.self,
            from: exported
        )
        #expect(manifest.sourceRevision == 7)
    }
}
