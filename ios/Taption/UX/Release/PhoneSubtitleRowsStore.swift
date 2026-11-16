import Combine
import CoreGraphics

/// IPHN019A1 stage 4: how many subtitle rows the iPhone portrait editor shows
/// beyond the guaranteed three. The preview-height handle changes it one row at
/// a time; the preview gives up exactly that height. App-session state, not
/// persisted, and never read by iPad layouts.
@MainActor
final class PhoneSubtitleRowsStore: ObservableObject {
    static let shared = PhoneSubtitleRowsStore()
    static let guaranteedRows = 3
    static let maximumExtraRows = 6
    @Published private(set) var extraRows = 0

    func setExtraRows(_ rows: Int) {
        let clamped = max(0, min(Self.maximumExtraRows, rows))
        if clamped != extraRows { extraRows = clamped }
    }
}

nonisolated enum PhoneSubtitleRowsHandle {
    /// Height of the touch area around the handle.
    /// 44 pt minimum touch target (TaptionControlMetrics), over the preview.
    static let hitHeight: CGFloat = 44
    static let hitWidth: CGFloat = 120

    /// One row per `rowHeight` of drag; dragging up grows the editor.
    static func extraRows(start: Int, verticalTranslation: CGFloat, rowHeight: CGFloat) -> Int {
        guard rowHeight > 0 else { return start }
        return start + Int((-verticalTranslation / rowHeight).rounded())
    }
}

extension PhoneSubtitleRowsStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \PhoneSubtitleRowsStore.extraRows,
            \PhoneSubtitleRowsStore._extraRows
        ]
    }
}
