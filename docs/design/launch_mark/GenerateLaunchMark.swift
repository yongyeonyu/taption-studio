import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates the Taption launch mark as a true vector PDF:
//   three offset gradient capsule bars (the app-icon motif) + "Taption" wordmark.
// Also emits a PNG preview so the result can be eyeballed.

// MARK: - Color helpers

func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ stops: [(Double, CGColor)]) -> CGGradient {
    let colors = stops.map { $0.1 } as CFArray
    let locations = stops.map { CGFloat($0.0) }
    return CGGradient(colorsSpace: sRGB, colors: colors, locations: locations)!
}

// MARK: - Layout constants

struct Bar {
    let left: CGFloat
    let width: CGFloat
    let bottom: CGFloat
    let height: CGFloat
    let fill: CGGradient
    let stroke: CGColor
}

let barHeight: CGFloat = 30
let barGap: CGFloat = 18
let strokeWidth: CGFloat = 4

// Warm (red -> orange -> yellow), Green (green -> teal -> cyan), Blue (blue -> purple).
let warmFill = gradient([(0.0, rgb(238, 76, 62)), (0.5, rgb(245, 135, 46)), (1.0, rgb(247, 206, 74))])
let greenFill = gradient([(0.0, rgb(61, 190, 110)), (0.5, rgb(55, 201, 162)), (1.0, rgb(36, 201, 245))])
let blueFill = gradient([(0.0, rgb(78, 123, 240)), (1.0, rgb(162, 75, 224))])

let warmStroke = rgb(110, 21, 18)
let greenStroke = rgb(18, 77, 42)
let blueStroke = rgb(18, 35, 77)

// Vertical stack (top bar highest). Group is centered later.
// Bar tops, from top: A (warm), B (green), C (blue).
let groupTop: CGFloat = barHeight * 3 + barGap * 2  // 126 tall block, y measured from block bottom = 0

// Positions within the block (y from block bottom):
let barA_bottom = barHeight * 2 + barGap * 2         // top bar
let barB_bottom = barHeight + barGap                 // middle bar
let barC_bottom: CGFloat = 0                          // bottom bar

// Staggered horizontal (subtitle-line feel), within x in [0, contentWidth].
let barsContentLeftPad: CGFloat = 0
let barA = (left: CGFloat(28), width: CGFloat(150))
let barB = (left: CGFloat(0),  width: CGFloat(200))   // widest, leftmost
let barC = (left: CGFloat(14), width: CGFloat(178))
let barsWidth: CGFloat = 200  // max extent (barB)

// MARK: - Wordmark

let wordmark = "Taption"
let wordmarkFontSize: CGFloat = 56
// SF Pro Rounded pairs with the capsule shapes. Load the on-disk variable font
// and instantiate a bold weight via the 'wght' axis; fall back to Helvetica Neue Bold.
func roundedBoldFont(size: CGFloat, weight: CGFloat) -> CTFont {
    let fallback = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
    let url = URL(fileURLWithPath: "/System/Library/Fonts/SFNSRounded.ttf")
    guard let provider = CGDataProvider(url: url as CFURL),
          let cg = CGFont(provider) else { return fallback }
    let base = CTFontCreateWithGraphicsFont(cg, size, nil, nil)
    let wghtAxis: Int = 0x77676874 // 'wght'
    let variation: [CFNumber: CFNumber] = [
        wghtAxis as CFNumber: weight as CFNumber,
    ]
    let attrs: [CFString: Any] = [kCTFontVariationAttribute: variation]
    let desc = CTFontDescriptorCreateWithAttributes(attrs as CFDictionary)
    let font = CTFontCreateCopyWithAttributes(base, size, nil, desc)
    let ps = CTFontCopyPostScriptName(font) as String
    print("wordmark font: \(ps)")
    return font
}
let wordmarkFont = roundedBoldFont(size: wordmarkFontSize, weight: 680)
let wordmarkColor = rgb(242, 244, 245)

func makeLine(_ text: String, font: CTFont, color: CGColor, tracking: CGFloat) -> CTLine {
    let attrs: [CFString: Any] = [
        kCTFontAttributeName: font,
        kCTForegroundColorAttributeName: color,
        kCTKernAttributeName: tracking,
    ]
    let attributed = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
    return CTLineCreateWithAttributedString(attributed)
}

let line = makeLine(wordmark, font: wordmarkFont, color: wordmarkColor, tracking: 0.5)
var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
let textWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

// MARK: - Canvas

let gapBarsToText: CGFloat = 34
let contentWidth = max(barsWidth, textWidth)
let sidePad: CGFloat = 24
let topPad: CGFloat = 24
let bottomPad: CGFloat = 24
let canvasWidth = ceil(contentWidth + sidePad * 2)
let textBlockHeight = ascent + descent
let canvasHeight = ceil(topPad + groupTop + gapBarsToText + textBlockHeight + bottomPad)

let mediaBox = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)

// Centering offsets
let barsOriginX = (canvasWidth - barsWidth) / 2
let barsOriginY = canvasHeight - topPad - groupTop  // block bottom in PDF coords (y up)

func drawBar(_ ctx: CGContext, leftInset: CGFloat, width: CGFloat, bottomInset: CGFloat,
             fill: CGGradient, stroke: CGColor) {
    let rect = CGRect(
        x: barsOriginX + leftInset,
        y: barsOriginY + bottomInset,
        width: width,
        height: barHeight
    )
    let radius = barHeight / 2
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Stroke (drawn as a slightly larger underlay so the fill sits inside a rim).
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(strokeWidth)
    ctx.setStrokeColor(stroke)
    ctx.strokePath()
    ctx.restoreGState()

    // Gradient fill clipped to the capsule.
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(
        fill,
        start: CGPoint(x: rect.minX, y: rect.midY),
        end: CGPoint(x: rect.maxX, y: rect.midY),
        options: []
    )
    ctx.restoreGState()
}

func drawMark(into ctx: CGContext) {
    // Bars
    drawBar(ctx, leftInset: barA.left, width: barA.width, bottomInset: barA_bottom, fill: warmFill, stroke: warmStroke)
    drawBar(ctx, leftInset: barB.left, width: barB.width, bottomInset: barB_bottom, fill: greenFill, stroke: greenStroke)
    drawBar(ctx, leftInset: barC.left, width: barC.width, bottomInset: barC_bottom, fill: blueFill, stroke: blueStroke)

    // Wordmark, centered under the bars.
    let textX = (canvasWidth - textWidth) / 2
    let textBaselineY = bottomPad + descent
    ctx.textPosition = CGPoint(x: textX, y: textBaselineY)
    CTLineDraw(line, ctx)
}

// MARK: - PDF output

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let pdfURL = URL(fileURLWithPath: outDir).appendingPathComponent("LaunchMark.pdf")

var box = mediaBox
guard let pdfCtx = CGContext(pdfURL as CFURL, mediaBox: &box, nil) else {
    fatalError("cannot create PDF context")
}
pdfCtx.beginPDFPage(nil)
drawMark(into: pdfCtx)
pdfCtx.endPDFPage()
pdfCtx.closePDF()
print("wrote \(pdfURL.path)  (\(Int(canvasWidth)) x \(Int(canvasHeight)) pt)")

// MARK: - PNG preview (2x)

let scale: CGFloat = 3
let pxW = Int(canvasWidth * scale)
let pxH = Int(canvasHeight * scale)
guard let bmp = CGContext(
    data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
    space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("cannot create bitmap") }
// Dark launch background for the preview so contrast reads true.
bmp.setFillColor(rgb(8, 8, 13))
bmp.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
bmp.scaleBy(x: scale, y: scale)
drawMark(into: bmp)
if let img = bmp.makeImage() {
    let pngURL = URL(fileURLWithPath: outDir).appendingPathComponent("LaunchMark_preview.png")
    if let dest = CGImageDestinationCreateWithURL(pngURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
        print("wrote \(pngURL.path)")
    }
}
