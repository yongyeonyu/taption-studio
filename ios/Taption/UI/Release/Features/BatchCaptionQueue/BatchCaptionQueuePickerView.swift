import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BatchCaptionQueuePickerView: UIViewControllerRepresentable {
    let purpose: BatchCaptionQueueCoordinator.PickerPurpose
    let initialDirectoryURL: URL?
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = makePicker()
        updatePicker(picker, coordinator: context.coordinator)
        return picker
    }

    func makePicker() -> UIDocumentPickerViewController {
        let picker: UIDocumentPickerViewController
        switch purpose {
        case .files:
            picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [.movie, UTType(importedAs: "com.taption.camera-proxy-video", conformingTo: .movie)],
                asCopy: false
            )
        case .openCollection:
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: false)
        case .folder, .photosOutput, .grantFolder, .collectionFolder, .unifiedFolder, .cutOutputFolder, .queueOutputFolder:
            picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [.folder],
                asCopy: false
            )
        }
        picker.directoryURL = initialDirectoryURL
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.view.accessibilityIdentifier = accessibilityIdentifier
        return picker
    }

    func updateUIViewController(
        _ picker: UIDocumentPickerViewController,
        context: Context
    ) {
        updatePicker(picker, coordinator: context.coordinator)
    }

    func updatePicker(_ picker: UIDocumentPickerViewController, coordinator: PickerCoordinator) {
        // Navigation and selection belong to the presented picker. Reapplying
        // its starting directory or selection mode on a SwiftUI update can
        // discard the folder and files the user has already chosen.
        coordinator.updateCallbacks(onPick: onPick, onCancel: onCancel)
        picker.delegate = coordinator
    }

    func makeCoordinator() -> PickerCoordinator {
        PickerCoordinator(onPick: onPick, onCancel: onCancel)
    }

    private var accessibilityIdentifier: String {
        switch purpose {
        case .files: return "picker.batch_caption_queue.videos"
        case .folder: return "picker.batch_caption_queue.folder"
        case .photosOutput: return "picker.batch_caption_queue.photos_output_folder"
        case .grantFolder: return "picker.batch_caption_queue.grant_folder"
        case .collectionFolder: return "picker.batch_caption_queue.collection_folder"
        case .unifiedFolder: return "picker.batch_caption_queue.unified_folder"
        case .openCollection: return "picker.batch_caption_queue.open_collection"
        case .cutOutputFolder: return "picker.batch_caption_queue.cut_output_folder"
        case .queueOutputFolder: return "picker.batch_caption_queue.output_folder"
        }
    }

    private var allowsMultipleSelection: Bool {
        if case .files = purpose { return true }
        return false
    }

    final class PickerCoordinator: NSObject, UIDocumentPickerDelegate {
        private var onPick: ([URL]) -> Void
        private var onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func updateCallbacks(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
