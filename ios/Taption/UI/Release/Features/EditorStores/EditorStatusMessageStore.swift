import Combine
import Foundation

/// High-churn editor footer/toast status message leaf store (`PERF20X1226-W2`).
/// Isolates status updates from `ContentViewModel.objectWillChange` so footer
/// progress/log ticks never invalidate the root editor canvas.
@MainActor
final class EditorStatusMessageStore: ObservableObject {
    @Published private(set) var statusMessage: String

    init(initialMessage: String = "") {
        self.statusMessage = initialMessage
    }

    func set(_ message: String) {
        guard statusMessage != message else { return }
        statusMessage = message
    }

    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm`.
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorStatusMessageStore.statusMessage,
            \EditorStatusMessageStore._statusMessage
        ]
    }
}
