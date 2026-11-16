import Combine
import Foundation

@MainActor
final class SRTDocumentPreviewCoordinator: ObservableObject {
    enum State { case loading, loaded(SRTDocumentPreview), failed(SRTDocumentPreview.LoadError) }
    struct Session: Identifiable {
        let id: UUID
        let filename: String
        var state: State
    }
    @Published private(set) var session: Session?
    private var loadTask: Task<Void, Never>?
    private var readTask: Task<SRTDocumentPreview, Error>?

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard SRTDocumentPreview.supports(url) else { return false }
        close()
        let id = UUID()
        session = Session(id: id, filename: url.lastPathComponent, state: .loading)
        let reader = Task.detached(priority: .userInitiated) { try SRTDocumentPreview.load(from: url) }
        readTask = reader
        loadTask = Task { [weak self] in
            let state: State
            do {
                state = .loaded(try await reader.value)
            } catch is CancellationError {
                return
            } catch {
                state = .failed(error as? SRTDocumentPreview.LoadError ?? .unavailable)
            }
            guard !Task.isCancelled, let self, self.session?.id == id else { return }
            self.session?.state = state
            self.readTask = nil
            self.loadTask = nil
            let count: Int
            if case let .loaded(document) = state { count = document.cues.count } else { count = 0 }
            AutomationLogger.shared.log("srt_document_preview_loaded", fields: [
                "segment_count": .int(count), "status": .string(count > 0 ? "ok" : "failed")
            ])
        }
        return true
    }

    func close() {
        loadTask?.cancel()
        readTask?.cancel()
        loadTask = nil
        readTask = nil
        session = nil
    }
}

extension SRTDocumentPreviewCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SRTDocumentPreviewCoordinator.session,
            \SRTDocumentPreviewCoordinator._session
        ]
    }
}
