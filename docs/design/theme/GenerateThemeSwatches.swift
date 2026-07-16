import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func hex(_ s: String) -> CGColor {
    var h = s
    if h.hasPrefix("#") { h.removeFirst() }
    let v = UInt32(h, radix: 16) ?? 0
    let r = Double((v >> 16) & 0xFF) / 255
    let g = Double((v >> 8) & 0xFF) / 255
    let b = Double(v & 0xFF) / 255
    return CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

// Fonts (load real files; SF Rounded for headers, SF Mono for hex)
func fontFromFile(_ path: String, size: CGFloat, weight: CGFloat?) -> CTFont {
    guard let p = CGDataProvider(url: URL(fileURLWithPath: path) as CFURL),
          let cg = CGFont(p) else { return CTFontCreateWithName("Helvetica" as CFString, size, nil) }
    let base = CTFontCreateWithGraphicsFont(cg, size, nil, nil)
    guard let weight else { return base }
    let axis: Int = 0x77676874
    let desc = CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute: [axis as CFNumber: weight as CFNumber]] as CFDictionary)
    return CTFontCreateCopyWithAttributes(base, size, nil, desc)
}
let headerFont = fontFromFile("/System/Library/Fonts/SFNSRounded.ttf", size: 26, weight: 680)
let labelFont  = fontFromFile("/System/Library/Fonts/SFNSRounded.ttf", size: 17, weight: 600)
let smallFont  = fontFromFile("/System/Library/Fonts/SFNSRounded.ttf", size: 13, weight: 520)
let monoFont   = CTFontCreateWithName("Menlo-Regular" as CFString, 13, nil)

func draw(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor, at p: CGPoint, centerX: CGFloat? = nil) {
    let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
    let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!)
    var x = p.x
    if let cx = centerX {
        var a: CGFloat = 0, d: CGFloat = 0, l: CGFloat = 0
        let w = CGFloat(CTLineGetTypographicBounds(line, &a, &d, &l))
        x = cx - w / 2
    }
    ctx.textPosition = CGPoint(x: x, y: p.y)
    CTLineDraw(line, ctx)
}

func roundRect(_ ctx: CGContext, _ r: CGRect, radius: CGFloat, fill: CGColor, stroke: CGColor? = nil, lw: CGFloat = 1) {
    let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path); ctx.setFillColor(fill); ctx.fillPath()
    if let stroke { ctx.addPath(path); ctx.setStrokeColor(stroke); ctx.setLineWidth(lw); ctx.strokePath() }
}

// blend accent over base at opacity (approx of SwiftUI accent.opacity(a) over panel)
func over(_ top: CGColor, _ bottom: CGColor, _ a: Double) -> CGColor {
    let t = top.components!, b = bottom.components!
    func mix(_ i: Int) -> Double { t[i] * a + b[i] * (1 - a) }
    return CGColor(srgbRed: mix(0), green: mix(1), blue: mix(2), alpha: 1)
}

// ---- Data ----
struct Base { let name, sub, app, panel, elev, border, text, muted: String }
let bases = [
    Base(name: "A  Warm Graphite", sub: "Claude tone (recommended)", app: "1B1A18", panel: "232220", elev: "2B2A27", border: "3A3833", text: "ECEAE3", muted: "8A867E"),
    Base(name: "B  Neutral Graphite", sub: "true gray", app: "1C1D1F", panel: "242528", elev: "2C2E31", border: "3A3D42", text: "E6E8EA", muted: "8B8F95"),
    Base(name: "C  Cool Slate", sub: "Tokyo Night", app: "1A1B26", panel: "20222E", elev: "282A38", border: "363A4F", text: "C0CAF5", muted: "7A82A8"),
]

struct Opt { let label, hex, src: String }
struct Theme { let name: String; let opts: [Opt] }
let themes = [
    Theme(name: "BLUE  (default)", opts: [
        Opt(label: "1  Periwinkle", hex: "7AA2F7", src: "Tokyo Night"),
        Opt(label: "2  Sky",        hex: "61AFEF", src: "One Dark"),
        Opt(label: "3  Pastel",     hex: "89B4FA", src: "Catppuccin"),
    ]),
    Theme(name: "ORANGE", opts: [
        Opt(label: "1  Coral",  hex: "FF9E64", src: "Tokyo Night"),
        Opt(label: "2  Amber",  hex: "D19A66", src: "One Dark"),
        Opt(label: "3  Peach",  hex: "FAB387", src: "Catppuccin"),
    ]),
    Theme(name: "GREEN", opts: [
        Opt(label: "1  Lime",  hex: "9ECE6A", src: "Tokyo Night"),
        Opt(label: "2  Sage",  hex: "98C379", src: "One Dark"),
        Opt(label: "3  Mint",  hex: "A6E3A1", src: "Catppuccin"),
    ]),
    Theme(name: "YELLOW", opts: [
        Opt(label: "1  Amber",  hex: "E0AF68", src: "Tokyo Night"),
        Opt(label: "2  Gold",   hex: "E5C07B", src: "One Dark"),
        Opt(label: "3  Butter", hex: "F9E2AF", src: "Catppuccin"),
    ]),
]

// ---- Layout ----
let W: CGFloat = 980
let H: CGFloat = 998
let pageBG = hex("14130F")
let recBase = bases[0] // render accents over Base A panel

func render(into ctx: CGContext) {
    ctx.setFillColor(pageBG); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    // Top-down layout: yt grows downward from the page top. Convert once.
    func tb(_ ytBaseline: CGFloat) -> CGFloat { H - ytBaseline }                       // text baseline
    func rTop(_ x: CGFloat, _ yt: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {      // rect by top edge
        CGRect(x: x, y: H - yt - h, width: w, height: h)
    }
    func text(_ s: String, _ f: CTFont, _ c: CGColor, _ x: CGFloat, _ ytBaseline: CGFloat, centerX: CGFloat? = nil) {
        draw(ctx, s, font: f, color: c, at: CGPoint(x: x, y: tb(ytBaseline)), centerX: centerX)
    }

    text("Taption  ·  C1 Theme Palette", headerFont, hex("ECEAE3"), 40, 52)
    text("pick 1 base + a shade per accent · columns: 1 Tokyo Night (vivid) · 2 One Dark (muted) · 3 Catppuccin (pastel)", smallFont, hex("8A867E"), 40, 76)

    // BASE
    text("BASE  (dark-gray, shared across all 4 themes)", labelFont, hex("B8B4AC"), 40, 118)
    let baseTop: CGFloat = 132, cardH: CGFloat = 176
    let baseW: CGFloat = 290, gap: CGFloat = 20
    for (i, b) in bases.enumerated() {
        let x = 40 + CGFloat(i) * (baseW + gap)
        roundRect(ctx, rTop(x, baseTop, baseW, cardH), radius: 14, fill: hex(b.app), stroke: hex(b.border), lw: 1.5)
        text(b.name, labelFont, hex(b.text), x + 16, baseTop + 30)
        text(b.sub, smallFont, hex(b.muted), x + 16, baseTop + 50)
        roundRect(ctx, rTop(x + 16, baseTop + 62, baseW - 32, 72), radius: 10, fill: hex(b.panel), stroke: hex(b.border), lw: 1)
        text("Sample subtitle text", smallFont, hex(b.text), x + 30, baseTop + 88)
        text("muted metadata  00:12", smallFont, hex(b.muted), x + 30, baseTop + 116)
        let dots = [b.app, b.panel, b.elev, b.border]
        for (j, d) in dots.enumerated() {
            roundRect(ctx, rTop(x + 16 + CGFloat(j) * 26, baseTop + 144, 20, 20), radius: 5, fill: hex(d), stroke: hex(b.border), lw: 0.5)
        }
    }

    // ACCENT THEMES — rendered over Base A panel for context
    var yt: CGFloat = baseTop + cardH + 40
    let cellH: CGFloat = 116, cellW: CGFloat = 290
    for th in themes {
        text(th.name, labelFont, hex("B8B4AC"), 40, yt + 4)
        let rowTop = yt + 18
        for (i, o) in th.opts.enumerated() {
            let x = 40 + CGFloat(i) * (cellW + gap)
            roundRect(ctx, rTop(x, rowTop, cellW, cellH), radius: 12, fill: hex(recBase.panel), stroke: hex(recBase.border), lw: 1)
            let accent = hex(o.hex)
            text(o.label, labelFont, hex(recBase.text), x + 16, rowTop + 26)
            // filled "Button" pill
            let pill = rTop(x + 16, rowTop + 42, 116, 34)
            roundRect(ctx, pill, radius: 17, fill: accent)
            draw(ctx, "Button", font: smallFont, color: hex("14130F"), at: CGPoint(x: pill.midX, y: pill.midY - 5), centerX: pill.midX)
            // "selected" tinted row (accent.opacity(0.22) fill + accent text)
            let sel = rTop(x + 148, rowTop + 42, 126, 34)
            roundRect(ctx, sel, radius: 8, fill: over(accent, hex(recBase.panel), 0.22), stroke: over(accent, hex(recBase.panel), 0.6), lw: 1)
            draw(ctx, "selected", font: smallFont, color: accent, at: CGPoint(x: sel.minX + 14, y: sel.midY - 5))
            // hex + source
            text("#\(o.hex)", monoFont, accent, x + 16, rowTop + 104)
            text(o.src, smallFont, hex(recBase.muted), x + 124, rowTop + 104)
        }
        yt = rowTop + cellH + 24
    }
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let scale: CGFloat = 2
let pxW = Int(W * scale), pxH = Int(H * scale)
guard let bmp = CGContext(data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError() }
bmp.scaleBy(x: scale, y: scale)
render(into: bmp)
if let img = bmp.makeImage() {
    let url = URL(fileURLWithPath: out).appendingPathComponent("theme_swatches.png")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}
