import Combine
import Foundation

/// Owns a revocable editor export intent, not the document or speech runtime.
@MainActor
final class SubtitleVideoCaptionChoiceCoordinator: ObservableObject {
    @Published private(set) var isPresented = false
    @Published private(set) var isRegenerating = false
    var isActive: Bool { token != nil }
    private var token: UUID?
    private var isCurrent: (() -> Bool)?
    private var regenerate: (() async throws -> Void)?
    private var export: (() -> Void)?
    private var failure: ((Error) -> Void)?
    private var task: Task<Void, Never>?

    func request(hasSubtitles: Bool, isCurrent: @escaping () -> Bool,
                 regenerate: @escaping () async throws -> Void,
                 export: @escaping () -> Void, failure: @escaping (Error) -> Void) {
        guard !isActive, isCurrent() else { return }
        guard hasSubtitles else { export(); return }
        token = UUID()
        self.isCurrent = isCurrent
        self.regenerate = regenerate
        self.export = export
        self.failure = failure
        isPresented = true
    }

    func choose(_ choice: SubtitleVideoCaptionChoice) {
        guard isPresented else { return }
        guard let token, isCurrent?() == true else { cancel(); return }
        AutomationLogger.shared.log("subtitle_video_caption_choice", fields: [
            "source": .string("editor"), "choice": .string(choice.rawValue)
        ])
        isPresented = false
        if choice == .reuse {
            let action = export
            finish()
            action?()
            return
        }
        isRegenerating = true
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.regenerate?()
                try Task.checkCancellation()
                guard self.token == token else { return }
                guard self.isCurrent?() == true else { self.finish(); return }
                let action = self.export
                self.finish()
                action?()
            } catch {
                guard self.token == token else { return }
                let report = self.failure
                self.finish()
                if !(error is CancellationError) { report?(error) }
            }
        }
    }

    func cancel() { task?.cancel(); finish() }
    private func finish() {
        token = nil
        task = nil
        isPresented = false
        isRegenerating = false
        isCurrent = nil
        regenerate = nil
        export = nil
        failure = nil
    }
}

extension SubtitleVideoCaptionChoiceCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleVideoCaptionChoiceCoordinator.isPresented,
            \SubtitleVideoCaptionChoiceCoordinator._isPresented,
            \SubtitleVideoCaptionChoiceCoordinator.isRegenerating,
            \SubtitleVideoCaptionChoiceCoordinator._isRegenerating
        ]
    }
}
