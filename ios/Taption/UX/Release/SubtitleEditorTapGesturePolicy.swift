import Foundation

enum SubtitleEditorTapTarget: Equatable, Sendable {
    case rowChrome
    case timeTag
    case subtitleText
}

enum SubtitleEditorTapIntent: Equatable, Sendable {
    case none
    case select
    case beginTextEditing
}

enum SubtitleEditorTapGesturePolicy {
    static func intent(
        target: SubtitleEditorTapTarget,
        tapCount: Int,
        isGap: Bool,
        isTextEditing: Bool
    ) -> SubtitleEditorTapIntent {
        guard !isTextEditing else { return .none }

        if tapCount == 1 {
            return .select
        }

        if !isGap && tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            return .beginTextEditing
        }

        return .none
    }
}
