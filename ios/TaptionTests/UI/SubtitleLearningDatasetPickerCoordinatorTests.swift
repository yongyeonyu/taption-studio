import CryptoKit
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

    @Test
    func viewModelImportsAReleaseArtifactOffTheMainThread() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleLearningArtifactImportTests.\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = SubtitleLearningViewModel(
            directory: directory,
            languages: ["kor"],
            builtinProvider: { _ in (false, false) }
        )
        let payload = Data("policy".utf8)
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let descriptor = SubtitleLearningArtifactDescriptor(
            datasetID: UUID(),
            language: "kor",
            kind: .packagingPolicy,
            sourceRevision: 3,
            byteCount: Int64(payload.count),
            sha256: digest
        )
        let receipt = SubtitleLearningArtifactTrustReceipt(
            manifestSHA256: String(repeating: "a", count: 64),
            signatureAlgorithm: "openssl-sha256-rsa-or-ecdsa",
            modelID: "qwen3-1.7b-4bit",
            modelRevision: "revision",
            promotionEligible: true,
            role: "style_policy",
            rolePayloadSHA256: digest,
            signatureStatus: "verified_signed",
            rolePayloadByteCount: Int64(payload.count),
            networkAccess: false,
            externalTransfer: false
        )
        let envelope = SubtitleLearningArtifactImportEnvelope(
            descriptor: descriptor,
            payload: payload,
            trustReceipt: receipt
        )
        let url = directory.appendingPathComponent("artifact.json")
        try JSONEncoder().encode(envelope).write(to: url, options: .atomic)

        #expect(await model.importArtifact(from: url))
        #expect(model.pendingArtifactIdentifier == descriptor.artifactID.uuidString)
    }
}
