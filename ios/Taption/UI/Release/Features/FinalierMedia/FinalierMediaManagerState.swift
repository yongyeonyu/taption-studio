import Foundation
import FinalierProjectFormatKit

extension Notification.Name {
    /// Posted by the Project menu row; the editor host presents the Media
    /// Manager through the model. Keeps `EditorCanvasView` free of a new
    /// stored closure (main-thread stack budget, `MEDMGR1104`).
    static let taptionPresentFinalierMediaManager = Notification.Name(
        "taption.presentFinalierMediaManager"
    )
}

/// One media record of the saved project as the Media Manager shows it.
nonisolated struct FinalierMediaManagerItem: Equatable, Sendable, Identifiable {
    let mediaID: UUID
    let fileName: String
    let mode: TaptionFinalierMediaRecord.Mode
    /// False when the bookmark/path no longer resolves to a file.
    let isResolved: Bool
    let byteSize: Int64
    let durationFrames: Int?
    let fpsNumerator: Int?
    let fpsDenominator: Int?
    let width: Int?
    let height: Int?
    /// True when at least one timeline clip (deleted-but-kept included) uses it.
    let isReferenced: Bool
    let resolvedPath: String?

    var id: UUID { mediaID }

    init(
        record: TaptionFinalierMediaRecord,
        isResolved: Bool,
        isReferenced: Bool,
        resolvedPath: String?
    ) {
        mediaID = record.mediaID
        fileName = record.fileName
        mode = record.mode
        self.isResolved = isResolved
        byteSize = record.byteSize
        durationFrames = record.durationFrames
        fpsNumerator = record.fpsNumerator
        fpsDenominator = record.fpsDenominator
        width = record.width
        height = record.height
        self.isReferenced = isReferenced
        self.resolvedPath = resolvedPath
    }

    /// Frames per second with up to three decimals ("29.97", "30").
    var fpsText: String? {
        guard let fpsNumerator, let fpsDenominator, fpsDenominator > 0 else { return nil }
        let value = Double(fpsNumerator) / Double(fpsDenominator)
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.3f", value).replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
    }

    var geometryText: String? {
        FinalierMediaRelinkComparison.geometryText(width, height)
    }

    /// Removal from the popup is offered only for an unreferenced linked file;
    /// a managed copy is listed but its removal stays open.
    var canRemoveReference: Bool { !isReferenced && mode == .external }

    /// Locate is offered unless the record is a managed copy still inside the
    /// project; the store refuses that relink anyway (`MEDFIX1128`).
    var canRelink: Bool { mode != .managed || !isResolved }
}

/// A relink the user still has to confirm because the comparison warned.
nonisolated struct FinalierMediaManagerPendingRelink: Equatable, Sendable {
    let mediaID: UUID
    let fileName: String
    let candidateURL: URL
    let comparison: FinalierMediaRelinkComparison
}

/// Visible state of the Media Manager popup. Published on the main actor before
/// any file work starts and after every outcome; the view only renders it.
nonisolated struct FinalierMediaManagerState: Equatable, Sendable {
    /// Nil when no saved project is open; the popup then shows the empty state.
    /// Changes when saving a project opened from outside the library creates its copy.
    var packageURL: URL?
    var items: [FinalierMediaManagerItem] = []
    var isLoading = false
    var isWorking = false
    var workingMessage: String?
    var progressCompleted = 0
    var progressTotal = 0
    /// True while the running work is a copy that `cancelCopy()` can stop.
    var canCancelWork = false
    /// Catalog-source English; the view localizes and substitutes.
    var message: String?
    var messageReplacements: [String: String] = [:]
    var pendingRelink: FinalierMediaManagerPendingRelink?
    var pendingRemovalMediaID: UUID?

    var unusedItems: [FinalierMediaManagerItem] { items.filter { !$0.isReferenced } }
    var hasCopyableMedia: Bool { items.contains { $0.mode == .external && $0.isResolved } }
    var isBusy: Bool { isLoading || isWorking }

    var pendingRemovalItem: FinalierMediaManagerItem? {
        guard let pendingRemovalMediaID else { return nil }
        return items.first { $0.mediaID == pendingRemovalMediaID }
    }
}
