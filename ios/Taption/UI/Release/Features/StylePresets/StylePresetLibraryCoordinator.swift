import Combine
import Foundation
import TaptionFileSupportKit

/// Owns the Style Presets overlay state and every library mutation
/// (`STYPRS1104`): save, rename, duplicate, delete with confirmation, Brand Kit
/// export and import. The style panel renders this state; applying a preset
/// is routed to the app through the panel's `onApplyPreset` callback so the
/// document path (preview, undo, save, export) stays with the model.
@MainActor
final class StylePresetLibraryCoordinator: ObservableObject {
    nonisolated struct ImportSummary: Equatable, Sendable {
        let kitName: String
        let importedCount: Int
        let droppedCount: Int
    }

    enum Message: Equatable {
        case saveFailed
        case libraryNewer
        case exportFailed
        case importFailed
        case importTooLarge
        case importNewer
        case imported(ImportSummary)
    }

    @Published private(set) var library: SubtitleStylePresetLibrary = .empty
    @Published private(set) var generation = 0
    @Published private(set) var isLibraryLocked = false
    @Published var nameDraft = ""
    @Published private(set) var renameTargetID: String?
    @Published private(set) var deleteCandidateID: String?
    @Published private(set) var message: Message?

    private let store: SubtitleStylePresetStore
    private let makeID: () -> String
    private let exportDirectoryURL: URL

    init(
        store: SubtitleStylePresetStore = .shared,
        makeID: @escaping () -> String = SubtitleStylePresetKit.makePresetID,
        exportDirectoryURL: URL = FileManager.default.temporaryDirectory
    ) {
        self.store = store
        self.makeID = makeID
        self.exportDirectoryURL = exportDirectoryURL
    }

    var isRenaming: Bool { renameTargetID != nil }

    // MARK: - Library

    func reload() {
        switch store.loadState() {
        case .missing, .unreadable:
            library = .empty
            generation = 0
            isLibraryLocked = false
        case .readable(let kit):
            library = kit.library
            generation = kit.generation
            isLibraryLocked = false
        case .newerSchemaVersion:
            library = .empty
            generation = 0
            isLibraryLocked = true
            message = .libraryNewer
        }
    }

    /// Saves the draft name with `settings`, or completes a rename when one is
    /// in progress. Clears the field only after a successful write.
    func submitNameDraft(settings: SubtitleStyleSettings) {
        if let renameTargetID {
            let renamed = library.renaming(id: renameTargetID, to: nameDraft)
            guard persist(renamed) else { return }
            self.renameTargetID = nil
        } else {
            let added = library.adding(id: makeID(), name: nameDraft, settings: settings.normalized)
            guard persist(added) else { return }
        }
        nameDraft = ""
    }

    func beginRename(id: String) {
        guard let preset = library.preset(withID: id) else { return }
        deleteCandidateID = nil
        renameTargetID = id
        nameDraft = preset.name
    }

    func cancelRename() {
        renameTargetID = nil
        nameDraft = ""
    }

    func duplicate(id: String, nameTemplate: String) {
        guard let preset = library.preset(withID: id) else { return }
        let name = nameTemplate.replacingOccurrences(of: "{name}", with: preset.name)
        persist(library.duplicating(id: id, newID: makeID(), name: name))
    }

    func requestDelete(id: String) {
        guard library.preset(withID: id) != nil else { return }
        if renameTargetID == id { cancelRename() }
        deleteCandidateID = id
    }

    func cancelDelete() {
        deleteCandidateID = nil
    }

    func confirmDelete() {
        guard let deleteCandidateID else { return }
        self.deleteCandidateID = nil
        persist(library.removing(id: deleteCandidateID))
    }

    func dismissMessage() {
        message = nil
    }

    // MARK: - Brand Kit

    /// Writes the current library as one Brand Kit file for the share sheet.
    func makeExportFile(fileName: String) -> URL? {
        let kit = SubtitleStylePresetKit(
            generation: generation,
            name: store.loadKit()?.name ?? SubtitleStylePresetKit.defaultName,
            presets: library.presets
        )
        let folder = exportDirectoryURL.appendingPathComponent(
            "StylePresetExport-\(UUID().uuidString)",
            isDirectory: true
        )
        let url = folder.appendingPathComponent("\(fileName).json")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try SubtitleStylePresetKitCodec.encode(kit).write(to: url, options: .atomic)
            return url
        } catch {
            message = .exportFailed
            return nil
        }
    }

    func discardExportFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    /// Imports a picked file. The read is bounded, the decode strict, every
    /// value clamped by the codec; failures leave the library unchanged.
    func importKit(from url: URL) {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer { if didStartAccessing { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do {
            data = try TaptionBoundedFileReader.read(
                at: url,
                maximumBytes: SubtitleStylePresetKit.maximumBytes
            )
        } catch TaptionBoundedFileReader.ReadError.exceedsLimit {
            message = .importTooLarge
            return
        } catch {
            message = .importFailed
            return
        }
        importKit(data: data)
    }

    func importKit(data: Data) {
        let kit: SubtitleStylePresetKit
        do {
            kit = try SubtitleStylePresetKitCodec.decode(data, makeReplacementID: makeID)
        } catch SubtitleStylePresetKitDecodeError.exceedsMaximumBytes {
            message = .importTooLarge
            return
        } catch SubtitleStylePresetKitDecodeError.newerSchemaVersion {
            message = .importNewer
            return
        } catch {
            message = .importFailed
            return
        }
        let merge = library.merging(kit.presets)
        guard persist(merge.library) else { return }
        message = .imported(ImportSummary(
            kitName: kit.name,
            importedCount: merge.addedCount + merge.updatedCount,
            droppedCount: merge.droppedCount
        ))
    }

    // MARK: - Persistence

    @discardableResult
    private func persist(_ updated: SubtitleStylePresetLibrary) -> Bool {
        do {
            let kit = try store.save(updated)
            library = kit.library
            generation = kit.generation
            isLibraryLocked = false
            message = nil
            return true
        } catch SubtitleStylePresetStoreError.newerLibraryOnDisk {
            isLibraryLocked = true
            message = .libraryNewer
            return false
        } catch {
            message = .saveFailed
            return false
        }
    }
}

extension StylePresetLibraryCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \StylePresetLibraryCoordinator.library,
            \StylePresetLibraryCoordinator._library,
            \StylePresetLibraryCoordinator.generation,
            \StylePresetLibraryCoordinator._generation,
            \StylePresetLibraryCoordinator.isLibraryLocked,
            \StylePresetLibraryCoordinator._isLibraryLocked,
            \StylePresetLibraryCoordinator.nameDraft,
            \StylePresetLibraryCoordinator._nameDraft,
            \StylePresetLibraryCoordinator.renameTargetID,
            \StylePresetLibraryCoordinator._renameTargetID,
            \StylePresetLibraryCoordinator.deleteCandidateID,
            \StylePresetLibraryCoordinator._deleteCandidateID,
            \StylePresetLibraryCoordinator.message,
            \StylePresetLibraryCoordinator._message
        ]
    }
}
