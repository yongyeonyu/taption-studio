import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import Taption

/// EMPHDS1213 stage 4: the player overlay and the video exports draw emphasis
/// through the one shared line renderer.
struct SubtitleEmphasisRenderTests {
    private static func plainSettings(bold: Bool = true) -> SubtitleStyleSettings {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isBold = bold
        settings.isSpeakerEnabled = false
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.borderWidth = 0
        return settings
    }

    private static func span(_ phrase: String, line: Int = 0, _ style: SubtitleEmphasisStyle,
                             color: String? = nil) -> SubtitleEmphasisSpan {
        SubtitleEmphasisSpan(line: line, phrase: phrase, style: style, colorHex: color)!
    }

    private static func raster(_ segment: SubtitleSegment, emphasis: [SubtitleEmphasisSpan],
                               bold: Bool = true) throws -> [UInt8] {
        let settings = plainSettings(bold: bold)
        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings, emphasis: emphasis)
        let image = try SubtitleVideoExportRenderer.makeOverlayFrame(
            cue: cue, width: 1280, height: 720, settings: settings
        ).image
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    private static func count(_ pixels: [UInt8], where match: (UInt8, UInt8, UInt8, UInt8) -> Bool) -> Int {
        stride(from: 0, to: pixels.count, by: 4).reduce(0) { total, i in
            total + (match(pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3]) ? 1 : 0)
        }
    }

    private static func isRed(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> Bool {
        a > 200 && r > 200 && g < 120 && b < 120
    }

    private static func isWhite(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> Bool {
        a > 200 && r > 220 && g > 220 && b > 220
    }

    @Test func colourEmphasisPaintsOnlyItsWordsInTheRaster() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 2, text: "HELLO WORLD")
        let plain = try Self.raster(segment, emphasis: [])
        let coloured = try Self.raster(segment, emphasis: [Self.span("WORLD", .color, color: "#FF453A")])
        #expect(Self.count(plain, where: Self.isRed) == 0)
        #expect(Self.count(coloured, where: Self.isRed) > 100)
        // The other word stays the caption colour; only the emphasised word
        // lost its white.
        #expect(Self.count(coloured, where: Self.isWhite) > 0)
        #expect(Self.count(coloured, where: Self.isWhite) < Self.count(plain, where: Self.isWhite))
    }

    @Test func boldAndUnderlineAddInkAndChangeTheRasterIdentity() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 2, text: "HELLO WORLD")
        let ink: ([UInt8]) -> Int = { Self.count($0) { _, _, _, a in a > 128 } }
        let plain = try Self.raster(segment, emphasis: [])
        // The default caption is bold: bold emphasis must still show.
        let bold = try Self.raster(segment, emphasis: [Self.span("WORLD", .bold)])
        let underlined = try Self.raster(segment, emphasis: [Self.span("WORLD", .underline)])
        #expect(ink(bold) > ink(plain))
        #expect(ink(underlined) > ink(plain))
        let regular = try Self.raster(segment, emphasis: [], bold: false)
        let regularBold = try Self.raster(segment, emphasis: [Self.span("WORLD", .bold)], bold: false)
        #expect(ink(regularBold) > ink(regular))
        let settings = Self.plainSettings()
        let plainCue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
        let boldCue = SubtitleVideoExportRenderer.renderedCue(
            for: segment, settings: settings, emphasis: [Self.span("WORLD", .bold)]
        )
        #expect(plainCue.renderSignature != boldCue.renderSignature)
        #expect(plainCue.text == boldCue.text)
    }

    @Test func italicSlantsAFontThatHasNoItalicFace() {
        let font = CTFontCreateWithName("AppleSDGothicNeo-Regular" as CFString, 40, nil)
        let italic = SubtitleVideoExportRenderer.emphasizedFont(font, bold: false, italic: true)
        let traits = CTFontGetSymbolicTraits(italic)
        #expect(traits.contains(.traitItalic) || CTFontGetMatrix(italic).c != 0)
        #expect(CTFontGetSize(italic) == 40)
        let bold = SubtitleVideoExportRenderer.emphasizedFont(font, bold: true, italic: false)
        #expect(CTFontGetSymbolicTraits(bold).contains(.traitBold))
    }

    @Test func spansStayOnTheirOwnLine() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 2, text: "첫 줄 강조\n둘째 줄 강조")
        let cue = SubtitleVideoExportRenderer.renderedCue(
            for: segment, settings: Self.plainSettings(), emphasis: [Self.span("강조", line: 1, .bold)]
        )
        #expect(cue.lines.count == 2)
        #expect(cue.lines[0].emphasis.isEmpty)
        #expect(cue.lines[1].emphasis.map(\.phrase) == ["강조"])
    }

    @Test func typingLinesAndGoneCaptionsCarryNoEmphasis() {
        let typed = SubtitleSegment(index: 1, start: 0, end: 1, text: "타자 효과")
        let plain = SubtitleSegment(index: 2, start: 1, end: 2, text: "보통 줄")
        let emphasis = SubtitleEmphasis(spansByLineID: [
            typed.id: [Self.span("효과", .bold)],
            plain.id: [Self.span("보통", .italic)],
            UUID(): [Self.span("x", .bold)]
        ])
        let typing = SubtitleTypingEffectSettings(lineIDs: [typed.id], speed: 1)
        #expect(SubtitleEmphasisPresentation.spans(emphasis, for: typed, typingEffect: typing).isEmpty)
        #expect(SubtitleEmphasisPresentation.spans(emphasis, for: plain, typingEffect: typing).map(\.phrase) == ["보통"])
        #expect(SubtitleEmphasisPresentation.spans(emphasis, for: nil, typingEffect: typing).isEmpty)
    }

    @Test func backgroundJobCarriesEmphasisAndOlderJobsDecodeWithout() throws {
        let line = SubtitleSegment(index: 1, start: 0, end: 1, text: "아주 중요한 말")
        let emphasis = SubtitleEmphasis(spansByLineID: [line.id: [Self.span("중요한", .bold)]])
        func snapshot(_ value: SubtitleEmphasis?) -> BackgroundBurnedExportSnapshot {
            BackgroundBurnedExportSnapshot(
                projectIdentifier: "p", projectGeneration: "g", projectDisplayName: "P",
                sourceDisplayName: "s.mov", frameRateNumerator: 30, frameRateDenominator: 1,
                totalFrameCount: 30, subtitles: [line], styleSettings: SubtitleStyleSettings(),
                canvasSettings: .default, presentationReferenceWidth: 1_024, outputFormat: .mp4,
                subtitleEmphasis: value
            )
        }
        let data = try JSONEncoder().encode(snapshot(emphasis))
        #expect(try JSONDecoder().decode(BackgroundBurnedExportSnapshot.self, from: data).subtitleEmphasis == emphasis)
        #expect(snapshot(.empty).subtitleEmphasis == nil)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "subtitleEmphasis")
        let legacy = try JSONDecoder().decode(
            BackgroundBurnedExportSnapshot.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(legacy.subtitleEmphasis == nil)
    }
}
