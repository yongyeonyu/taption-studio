import Combine
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum SubtitleLearningDatasetSource: String, CaseIterable, Codable, Equatable, Sendable {
    case currentProject
    case files
    case photosAlbum
}

struct SubtitleLearningDatasetSelection: Equatable, Sendable {
    let source: SubtitleLearningDatasetSource
    let mediaURL: URL?
    let photoAssetIdentifier: String?
    let pairedSubtitleURL: URL?
}

enum SubtitleLearningDatasetPickerError: Error, Equatable, Sendable {
    case noSupportedFile
    case multipleSubtitleFiles
    case unsupportedSubtitleFile
}

/// FileDocument used for dataset and artifact JSON export/import. It keeps the
/// picker coordinator independent from the learning store and the Settings UI.
struct SubtitleLearningJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
final class SubtitleLearningDatasetPickerCoordinator: ObservableObject {
    @Published private(set) var source: SubtitleLearningDatasetSource = .currentProject
    @Published private(set) var selectedMediaURL: URL?
    @Published private(set) var photoAssetIdentifier: String?
    @Published private(set) var pairedSubtitleURL: URL?
    @Published var selectedPhotoItems: [PhotosPickerItem] = []
    @Published var isFileImporterPresented = false
    @Published var isPairedSubtitleImporterPresented = false
    @Published var isPhotosPickerPresented = false
    @Published var isArtifactImporterPresented = false
    @Published var isDatasetExporterPresented = false
    @Published var datasetDocument = SubtitleLearningJSONDocument()
    @Published private(set) var lastError: SubtitleLearningDatasetPickerError?

    var selection: SubtitleLearningDatasetSelection {
        SubtitleLearningDatasetSelection(
            source: source,
            mediaURL: selectedMediaURL,
            photoAssetIdentifier: photoAssetIdentifier,
            pairedSubtitleURL: pairedSubtitleURL
        )
    }

    var sourceContentTypes: [UTType] {
        [.movie, .mpeg4Movie, .quickTimeMovie, .plainText]
            + subtitleContentTypes
    }

    var subtitleContentTypes: [UTType] {
        ["srt", "vtt", "ass", "ssa"].compactMap { UTType(filenameExtension: $0) }
            + [.plainText]
    }

    func chooseCurrentProject() {
        source = .currentProject
        selectedMediaURL = nil
        photoAssetIdentifier = nil
        pairedSubtitleURL = nil
        selectedPhotoItems = []
        lastError = nil
    }

    func chooseFiles() {
        source = .files
        selectedPhotoItems = []
        photoAssetIdentifier = nil
        selectedMediaURL = nil
        pairedSubtitleURL = nil
        isFileImporterPresented = true
    }

    func choosePhotosAlbum() {
        source = .photosAlbum
        selectedMediaURL = nil
        pairedSubtitleURL = nil
        selectedPhotoItems = []
        isPhotosPickerPresented = true
    }

    func choosePairedSubtitleFile() {
        isPairedSubtitleImporterPresented = true
    }

    func chooseArtifactImport() {
        isArtifactImporterPresented = true
    }

    func beginDatasetExport(_ data: Data) {
        datasetDocument = SubtitleLearningJSONDocument(data: data)
        isDatasetExporterPresented = true
    }

    func handleFileImport(_ result: Result<[URL], Error>) {
        guard case let .success(urls) = result else { return }
        let subtitleURLs = urls.filter(isSubtitleURL)
        let mediaURLs = urls.filter(isMediaURL)
        guard !mediaURLs.isEmpty || !subtitleURLs.isEmpty,
              mediaURLs.count <= 1,
              subtitleURLs.count <= 1 else {
            lastError = subtitleURLs.count > 1
                ? .multipleSubtitleFiles
                : .noSupportedFile
            return
        }
        selectedMediaURL = mediaURLs.first
        if let subtitleURL = subtitleURLs.first {
            pairedSubtitleURL = subtitleURL
        }
        lastError = nil
    }

    func handlePairedSubtitleImport(_ result: Result<[URL], Error>) {
        guard case let .success(urls) = result,
              let subtitleURL = urls.first else { return }
        guard isSubtitleURL(subtitleURL) else {
            lastError = .unsupportedSubtitleFile
            return
        }
        pairedSubtitleURL = subtitleURL
        lastError = nil
    }

    func handlePhotoSelection(_ items: [PhotosPickerItem]) {
        selectedPhotoItems = items
        photoAssetIdentifier = items.first?.itemIdentifier
        selectedMediaURL = nil
        source = .photosAlbum
        if photoAssetIdentifier != nil {
            isPairedSubtitleImporterPresented = true
        }
    }

    private func isSubtitleURL(_ url: URL) -> Bool {
        ["srt", "vtt", "ass", "ssa"].contains(url.pathExtension.lowercased())
    }

    private func isMediaURL(_ url: URL) -> Bool {
        [
            "mov", "mp4", "m4v", "avi", "mkv", "webm",
            "mp3", "m4a", "wav", "aiff", "taption", "zip"
        ].contains(url.pathExtension.lowercased())
    }
}

extension SubtitleLearningDatasetPickerCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleLearningDatasetPickerCoordinator.source,
            \SubtitleLearningDatasetPickerCoordinator._source,
            \SubtitleLearningDatasetPickerCoordinator.selectedMediaURL,
            \SubtitleLearningDatasetPickerCoordinator._selectedMediaURL,
            \SubtitleLearningDatasetPickerCoordinator.photoAssetIdentifier,
            \SubtitleLearningDatasetPickerCoordinator._photoAssetIdentifier,
            \SubtitleLearningDatasetPickerCoordinator.pairedSubtitleURL,
            \SubtitleLearningDatasetPickerCoordinator._pairedSubtitleURL,
            \SubtitleLearningDatasetPickerCoordinator.selectedPhotoItems,
            \SubtitleLearningDatasetPickerCoordinator._selectedPhotoItems,
            \SubtitleLearningDatasetPickerCoordinator.isFileImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator._isFileImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator.isPairedSubtitleImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator._isPairedSubtitleImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator.isPhotosPickerPresented,
            \SubtitleLearningDatasetPickerCoordinator._isPhotosPickerPresented,
            \SubtitleLearningDatasetPickerCoordinator.isArtifactImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator._isArtifactImporterPresented,
            \SubtitleLearningDatasetPickerCoordinator.isDatasetExporterPresented,
            \SubtitleLearningDatasetPickerCoordinator._isDatasetExporterPresented,
            \SubtitleLearningDatasetPickerCoordinator.datasetDocument,
            \SubtitleLearningDatasetPickerCoordinator._datasetDocument,
            \SubtitleLearningDatasetPickerCoordinator.lastError,
            \SubtitleLearningDatasetPickerCoordinator._lastError
        ]
    }
}
