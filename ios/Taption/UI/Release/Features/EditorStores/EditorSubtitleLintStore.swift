import Combine
import Foundation

/// Subtitle lint findings leaf store (`PERF20X1226-W2`).
/// Prevents async lint completions from invalidating `ContentViewModel` and
/// the entire editor canvas when only `SubtitleEditorPanelView` displays them.
@MainActor
final class EditorSubtitleLintStore: ObservableObject {
    @Published private(set) var findings: [UUID: [SubtitleLintFinding]] = [:]

    init(findings: [UUID: [SubtitleLintFinding]] = [:]) {
        self.findings = findings
    }

    func setFindings(_ next: [UUID: [SubtitleLintFinding]]) {
        guard findings != next else { return }
        findings = next
    }

    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm`.
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorSubtitleLintStore.findings,
            \EditorSubtitleLintStore._findings
        ]
    }
}
