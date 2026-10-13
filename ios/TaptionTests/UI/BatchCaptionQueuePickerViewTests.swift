import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueuePickerViewTests {
    @Test func updatesPreserveBrowsedDirectoryAndSelectionMode() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueuePickerTests.\(UUID().uuidString)", isDirectory: true)
        let browsed = directory.appendingPathComponent("DCIM/DJI_001", isDirectory: true)
        try FileManager.default.createDirectory(at: browsed, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        for initialDirectory in [nil, directory] as [URL?] {
            let view = BatchCaptionQueuePickerView(
                purpose: .files, initialDirectoryURL: initialDirectory,
                onPick: { _ in }, onCancel: {}
            )
            let picker = view.makePicker()
            let coordinator = view.makeCoordinator()
            picker.directoryURL = browsed
            let updated = BatchCaptionQueuePickerView(
                purpose: .files, initialDirectoryURL: nil,
                onPick: { _ in }, onCancel: {}
            )
            for _ in 0..<3 { updated.updatePicker(picker, coordinator: coordinator) }
            #expect(picker.directoryURL?.standardizedFileURL == browsed.standardizedFileURL)
            #expect(picker.allowsMultipleSelection)
            #expect(picker.delegate === coordinator)
            #expect(picker.view.accessibilityIdentifier == "picker.batch_caption_queue.videos")
        }
    }

    @Test func updatesUseLatestPickAndCancelCallbacks() {
        var oldPicks = 0
        var oldCancels = 0
        var newPicks: [[URL]] = []
        var newCancels = 0
        let original = BatchCaptionQueuePickerView(
            purpose: .files, initialDirectoryURL: nil,
            onPick: { _ in oldPicks += 1 }, onCancel: { oldCancels += 1 }
        )
        let coordinator = original.makeCoordinator()
        let picker = original.makePicker()
        let updated = BatchCaptionQueuePickerView(
            purpose: .files, initialDirectoryURL: nil,
            onPick: { newPicks.append($0) }, onCancel: { newCancels += 1 }
        )
        updated.updatePicker(picker, coordinator: coordinator)
        let urls = [URL(fileURLWithPath: "/tmp/sample.LRF")]
        coordinator.documentPicker(picker, didPickDocumentsAt: urls)
        coordinator.documentPickerWasCancelled(picker)
        #expect(oldPicks == 0 && oldCancels == 0)
        #expect(newPicks == [urls] && newCancels == 1)
    }

    @Test func fileAndFolderPickersHaveSeparateInitialConfiguration() {
        let initial = URL(fileURLWithPath: "/tmp/queue-folder", isDirectory: true)
        for (purpose, identifier) in [
            (BatchCaptionQueueCoordinator.PickerPurpose.folder, "folder"),
            (.grantFolder, "grant_folder"),
            (.photosOutput, "photos_output_folder"),
            (.collectionFolder, "collection_folder"),
            (.unifiedFolder, "unified_folder"),
            (.openCollection, "open_collection"),
            (.cutOutputFolder, "cut_output_folder"),
            (.queueOutputFolder, "output_folder")
        ] {
            let view = BatchCaptionQueuePickerView(
                purpose: purpose, initialDirectoryURL: initial,
                onPick: { _ in }, onCancel: {}
            )
            let picker = view.makePicker()
            #expect(!picker.allowsMultipleSelection)
            #expect(picker.directoryURL == initial)
            #expect(picker.view.accessibilityIdentifier == "picker.batch_caption_queue.\(identifier)")
        }
    }
}
