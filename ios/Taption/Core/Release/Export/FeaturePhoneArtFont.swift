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

    /// One drawn row of an art caption: the display line it came from and its text.
    struct Row: Equatable, Sendable {
        let sourceLine: Int
        let text: String
    }

    /// `ARTWRP1209` (owner 2026-12-09: more caption lines, not smaller text).
    /// The font shrinks only until the art's own lines fit the width; an
    /// ordinary line that is still too wide wraps into more rows. Height still
    /// bounds the whole block. With no art line known, every line counts as
    /// art, which is `fittedFont`'s old rule.
    static func fittedLayout(
        lines: [String],
        artLineIndices: Set<Int>,
        baseSize: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        lineSpacing: CGFloat,
        name: String = resolvedName
    ) -> (font: CTFont, rows: [Row]) {
        let unwrapped = lines.indices.map { Row(sourceLine: $0, text: lines[$0]) }
        let artIndices = artLineIndices.isEmpty ? Set(lines.indices) : artLineIndices
        let usableWidth = max(0, maxWidth - 2)
        func font(_ size: CGFloat) -> CTFont { CTFontCreateWithName(name as CFString, max(1, size), nil) }
        func attributed(_ text: String, _ font: CTFont) -> NSAttributedString {
            NSAttributedString(
                string: text,
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
        }
        func metrics(_ text: String, _ font: CTFont) -> (width: CGFloat, height: CGFloat) {
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let line = CTLineCreateWithAttributedString(attributed(text, font))
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            return (width, ceil(ascent + descent + leading))
        }
        func rows(_ font: CTFont) -> [Row] {
            lines.indices.flatMap { index -> [Row] in
                let text = lines[index]
                guard !artIndices.contains(index), usableWidth > 0,
                      metrics(text, font).width > usableWidth else {
                    return [Row(sourceLine: index, text: text)]
                }
                let source = text as NSString
                let typesetter = CTTypesetterCreateWithAttributedString(attributed(text, font))
                var pieces: [Row] = []
                var start = 0
                while start < source.length {
                    let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(usableWidth)))
                    let piece = source.substring(with: NSRange(location: start, length: min(count, source.length - start)))
                        .trimmingCharacters(in: .whitespaces)
                    if !piece.isEmpty { pieces.append(Row(sourceLine: index, text: piece)) }
                    start += count
                }
                return pieces.isEmpty ? [Row(sourceLine: index, text: text)] : pieces
            }
        }

        var size = baseSize
        let base = font(size)
        let widestArt = artIndices.map { metrics(lines[$0], base).width }.max() ?? 0
        if widestArt > usableWidth, widestArt > 0 { size *= usableWidth / widestArt }
        guard maxHeight > 0 else { return (font(size), unwrapped) }
        // A smaller font wraps differently, so the height is fitted in a few passes.
        var current = font(size)
        var wrapped = rows(current)
        for _ in 0..<4 {
            let gaps = lineSpacing * CGFloat(max(0, wrapped.count - 1))
            let height = wrapped.reduce(CGFloat(0)) { $0 + metrics($1.text, current).height }
            guard height > 0, height + gaps > maxHeight else { break }
            size *= max(0, maxHeight - gaps) / height
            current = font(size)
            wrapped = rows(current)
        }
        return (current, wrapped)
    }
}
