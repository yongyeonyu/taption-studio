import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Document-picker wrappers used by ContentView, moved out of ContentView.swift
// unchanged (REL1116ALL refactor).

struct CompanionFolderAccessPickerView: UIViewControllerRepresentable {
    let initialDirectoryURL: URL?
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.folder],
            asCopy: false
        )
        picker.allowsMultipleSelection = false
        picker.directoryURL = initialDirectoryURL
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        uiViewController.directoryURL = initialDirectoryURL
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

struct SubtitleVideoExportPickerView: UIViewControllerRepresentable {
    let exportURL: URL
    let onCompletion: (Result<URL, Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: [exportURL],
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURL: exportURL, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURL: URL
        private let onCompletion: (Result<URL, Error>) -> Void

        init(exportURL: URL, onCompletion: @escaping (Result<URL, Error>) -> Void) {
            self.exportURL = exportURL
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.first ?? exportURL))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

struct TranslationSRTExportPickerView: UIViewControllerRepresentable {
    let exportURLs: [URL]
    let onCompletion: (Result<[URL], Error>) -> Void

    init(
        exportURLs: [URL],
        onCompletion: @escaping (Result<[URL], Error>) -> Void
    ) {
        self.exportURLs = exportURLs
        self.onCompletion = onCompletion
    }

    init(
        exportURL: URL,
        onCompletion: @escaping (Result<URL, Error>) -> Void
    ) {
        self.exportURLs = [exportURL]
        self.onCompletion = { result in
            onCompletion(result.map { $0.first ?? exportURL })
        }
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: exportURLs,
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(
        _ uiViewController: UIDocumentPickerViewController,
        context: Context
    ) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURLs: exportURLs, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURLs: [URL]
        private let onCompletion: (Result<[URL], Error>) -> Void
        private var isFinished = false

        init(
            exportURLs: [URL],
            onCompletion: @escaping (Result<[URL], Error>) -> Void
        ) {
            self.exportURLs = exportURLs
            self.onCompletion = onCompletion
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            finish(.success(urls.isEmpty ? exportURLs : urls))
        }

        func documentPickerWasCancelled(
            _ controller: UIDocumentPickerViewController
        ) {
            finish(.failure(CocoaError(.userCancelled)))
        }

        private func finish(_ result: Result<[URL], Error>) {
            guard !isFinished else { return }
            isFinished = true
            onCompletion(result)
        }
    }
}

struct FCPXMLExportPickerView: UIViewControllerRepresentable {
    let exportURLs: [URL]
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: exportURLs,
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURLs: exportURLs, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURLs: [URL]
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(exportURLs: [URL], onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.exportURLs = exportURLs
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.isEmpty ? exportURLs : urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

struct TaptionProjectExportPickerView: UIViewControllerRepresentable {
    let exportURL: URL
    let onCompletion: (Result<URL, Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: [exportURL],
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURL: exportURL, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURL: URL
        private let onCompletion: (Result<URL, Error>) -> Void

        init(exportURL: URL, onCompletion: @escaping (Result<URL, Error>) -> Void) {
            self.exportURL = exportURL
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.first ?? exportURL))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

struct LumaProjectExportPickerView: UIViewControllerRepresentable {
    let exportURLs: [URL]
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: exportURLs,
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURLs: exportURLs, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURLs: [URL]
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(exportURLs: [URL], onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.exportURLs = exportURLs
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.isEmpty ? exportURLs : urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}
