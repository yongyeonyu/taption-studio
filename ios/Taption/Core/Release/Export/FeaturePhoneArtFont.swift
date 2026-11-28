import CoreText
import Foundation

/// The monospaced font that text-art captions are drawn in. The arts are
/// authored for D2Coding cells, and the app bundles that font. Without the file
/// a system monospaced font is used; wide characters then fall back to other
/// fonts, so some arts do not line up exactly.
nonisolated enum FeaturePhoneArtFont {
    static let resourceName = "D2Coding-Ver1.3.2-20180524"
    static let preferredName = "D2Coding"
    static let fallbackName = "Menlo-Regular"

    static let resolvedName = resolveName(bundle: .main)

    static func resolveName(bundle: Bundle) -> String {
        if let url = bundle.url(forResource: resourceName, withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        let candidate = CTFontCreateWithName(preferredName as CFString, 12, nil)
        return CTFontCopyPostScriptName(candidate) as String == preferredName
            ? preferredName
            : fallbackName
    }

    /// The caption font shrunk until no art line wraps and the whole block fits.
    static func fittedFont(
        lines: [String],
        baseSize: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        lineSpacing: CGFloat,
        name: String = resolvedName
    ) -> CTFont {
        let base = CTFontCreateWithName(name as CFString, baseSize, nil)
        var widest: CGFloat = 0
        var height: CGFloat = 0
        for text in lines {
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: text,
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): base]
            ))
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            widest = max(widest, width)
            height += ceil(ascent + descent + leading)
        }
        let gaps = lineSpacing * CGFloat(max(0, lines.count - 1))
        var scale: CGFloat = 1
        // 2 px of slack absorbs the pixel rounding of the text rect.
        if widest > 0 { scale = min(scale, max(0, maxWidth - 2) / widest) }
        if height > 0 { scale = min(scale, max(0, maxHeight - gaps) / height) }
        guard scale < 1 else { return base }
        return CTFontCreateWithName(name as CFString, max(1, baseSize * scale), nil)
    }
}
