import UIKit

/// EMPHDS1213 stage 5: the "Emphasize" submenu of a text selection in the
/// subtitle editor. The caption's words never change; the span goes to the
/// emphasis owner as one Undo.
struct SubtitleEmphasisEditMenu {
    let localization: AppUILocalization
    /// Returns whether the span was added.
    let apply: @MainActor (SubtitleEmphasisSpan) -> Bool

    /// The colour emphasis choices, in palette order.
    static let colorNames = [
        AppUIStrings.subtitleEmphasisColorYellow,
        AppUIStrings.subtitleEmphasisColorRed,
        AppUIStrings.subtitleEmphasisColorSkyBlue,
        AppUIStrings.subtitleEmphasisColorPink
    ]

    /// Nil when the selection cannot be emphasised (empty, spaces only,
    /// across lines).
    @MainActor
    func menu(for range: NSRange, in text: String) -> UIMenu? {
        guard SubtitleEmphasisSpan.selection(range, in: text, style: .bold) != nil else { return nil }
        func action(_ title: String, _ style: SubtitleEmphasisStyle, color: String? = nil, image: UIImage?) -> UIAction {
            UIAction(title: localization.text(title), image: image) { _ in
                guard let span = SubtitleEmphasisSpan.selection(range, in: text, style: style, colorHex: color) else { return }
                _ = apply(span)
            }
        }
        let colors = zip(SubtitleEmphasisSpan.palette, Self.colorNames).map { hex, name in
            action(name, .color, color: hex, image: Self.swatch(hex))
        }
        return UIMenu(
            title: localization.text(AppUIStrings.subtitleEmphasisMenuTitle),
            image: UIImage(systemName: "textformat"),
            children: [
                action(AppUIStrings.settingsAIEmphasisStyleBold, .bold, image: UIImage(systemName: "bold")),
                action(AppUIStrings.settingsAIEmphasisStyleItalic, .italic, image: UIImage(systemName: "italic")),
                action(AppUIStrings.settingsAIEmphasisStyleUnderline, .underline, image: UIImage(systemName: "underline")),
                UIMenu(
                    title: localization.text(AppUIStrings.settingsAIEmphasisStyleColor),
                    image: UIImage(systemName: "paintpalette"),
                    children: colors
                )
            ]
        )
    }

    private static func swatch(_ hex: String) -> UIImage? {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        let color = UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
        return UIImage(systemName: "circle.fill")?.withTintColor(color, renderingMode: .alwaysOriginal)
    }
}
