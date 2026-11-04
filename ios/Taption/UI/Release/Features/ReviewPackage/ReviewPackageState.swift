import Foundation

extension Notification.Name {
    /// Posted by the Project menu and phone More menu rows; the editor host
    /// presents the Review Package popup through the model (`REVPKG1104`), so
    /// `EditorCanvasView` gains no stored closure.
    static let taptionPresentReviewPackage = Notification.Name("taption.presentReviewPackage")
}

/// A ready package waiting in the share sheet. Removed when the sheet closes.
nonisolated struct ReviewPackageShareItem: Identifiable, Equatable, Sendable {
    let id = UUID()
    let fileURL: URL
}

/// Visible state of the Review Package popup. Published on the main actor before
/// any file work starts and after every outcome; the view only renders it.
nonisolated struct ReviewPackageState: Equatable, Sendable {
    /// Nil when no saved project is open or the Help practice session is active.
    var packageURL: URL?
    var projectID: UUID?
    var options = ReviewPackageOptions()
    /// Media the timeline references and that resolves to a file right now.
    var media: [ReviewPackageMediaFile] = []
    var isLoadingMedia = false
    var isWorking = false
    var workingMessage: String?
    /// Catalog-source English; the view localizes and substitutes.
    var message: String?
    var messageReplacements: [String: String] = [:]
    var shareItem: ReviewPackageShareItem?
    var comments: [ReviewCommentRecord] = []
    var isImportPickerPresented = false

    var isBusy: Bool { isWorking || isLoadingMedia }
    var hasProject: Bool { packageURL != nil && projectID != nil }
    var mediaByteCount: Int64 { media.reduce(0) { $0 + $1.byteSize } }
    var conflictCount: Int { comments.filter { $0.status == .changed || $0.status == .vanished }.count }
}
