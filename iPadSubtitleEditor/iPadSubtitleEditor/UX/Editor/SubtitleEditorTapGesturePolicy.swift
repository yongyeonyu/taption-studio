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

        // 삭제 금지: 더블클릭 시 텍스트 편집 모드로 들어가도록 허용
        if (target == .subtitleText || target == .rowChrome) && tapCount >= 2 {
            return .beginTextEditing
        }

        if tapCount == 1 {
            return .select
        }

        return .none
    }
}
