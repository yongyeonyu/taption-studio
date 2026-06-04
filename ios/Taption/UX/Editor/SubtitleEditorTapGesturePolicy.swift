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
        guard !isGap, !isTextEditing else { return .none }

        // rowChrome 더블탭은 행 선택 토글을 건드리지 않고 편집모드 진입만 막는다.
        if target == .rowChrome && tapCount >= 2 {
            return .none
        }

        if target == .subtitleText && tapCount >= 2 {
            return .beginTextEditing
        }

        if tapCount == 1 {
            return .select
        }

        return .none
    }
}
