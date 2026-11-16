import Combine
import Foundation

/// iPhone portrait (IPHN019A1 stage 2): whether the editor shows its full
/// transport and the trackpad key column, or only the compact pill. One
/// shared value so the pill and the key column always agree. It starts
/// collapsed on every launch; nothing is persisted.
@MainActor
final class PhoneEditorToolsExpansionStore: ObservableObject {
    static let shared = PhoneEditorToolsExpansionStore()

    /// PHNCLS1108: the iPhone playback menu always shows every button.
    @Published var isExpanded = true
}

extension PhoneEditorToolsExpansionStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \PhoneEditorToolsExpansionStore.isExpanded,
            \PhoneEditorToolsExpansionStore._isExpanded
        ]
    }
}
