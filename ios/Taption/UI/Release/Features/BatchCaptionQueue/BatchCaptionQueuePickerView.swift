import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BatchCaptionQueuePickerView: UIViewControllerRepresentable {
    let purpose: BatchCaptionQueueCoordinator.PickerPurpose
    let initialDirectoryURL: URL?
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker: UIDocumentPickerViewController
        switch purpose {
        case .files:
            picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [.movie, UTType(importedAs: "com.taption.camera-proxy-video", conformingTo: .movie)],
                asCopy: false
            )
            picker.allowsMultipleSelection = true
        case .openCollection:
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: false)
            picker.allowsMultipleSelection = false
        case .folder, .photosOutput, .grantFolder, .collectionFolder, .cutOutputFolder:
            picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [.folder],
                asCopy: false
            )
            picker.allowsMultipleSelection = false
        }
        picker.delegate = context.coordinator
        picker.directoryURL = initialDirectoryURL
        picker.view.accessibilityIdentifier = accessibilityIdentifier
        return picker
    }

    func updateUIViewController(
        _ picker: UIDocumentPickerViewController,
        context: Context
    ) {
        picker.delegate = context.coordinator
        picker.directoryURL = initialDirectoryURL
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.view.accessibilityIdentifier = accessibilityIdentifier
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
        case .openCollection: return "picker.batch_caption_queue.open_collection"
        case .cutOutputFolder: return "picker.batch_caption_queue.cut_output_folder"
        }
    }

    private var allowsMultipleSelection: Bool {
        if case .files = purpose { return true }
        return false
    }

    final class PickerCoordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: ([URL]) -> Void
        private let onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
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
