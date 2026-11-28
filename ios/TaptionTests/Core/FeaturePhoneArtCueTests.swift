import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import Taption

/// `FEAT-030` (`ART1125A01`): a caption holding a bundled text art keeps its
/// shape in the picker insert, the display lines, the burned-in raster and the
/// SRT text, and is left alone by text hygiene. Ordinary captions keep the old
/// trimming.
struct FeaturePhoneArtCueTests {
    static func library() throws -> FeaturePhoneArtLibrary {
        try #require(FeaturePhoneArtLibrary.bundled)
    }

    /// A bundled art whose first line is indented.
    static func indentedArt() throws -> FeaturePhoneArtLibrary.Item {
        try #require(try library().items.first { $0.lines[0].hasPrefix(" ") })
    }

    static func segment(_ text: String, speaker: String? = nil) -> SubtitleSegment {
        SubtitleSegment(
            id: UUID(), index: 1, start: 0, end: 2, text: text, speaker: speaker,
            speakerLineAssignments: nil, speakerAvatarLinePerformances: nil,
            isGap: false, source: "test"
        )
    }

    @Test func bundledD2CodingFontDrawsEveryArtCharacter() throws {
        #expect(FeaturePhoneArtFont.resolveName(bundle: .main) == FeaturePhoneArtFont.preferredName)
        let font = CTFontCreateWithName(FeaturePhoneArtFont.preferredName as CFString, 12, nil)
        for art in try Self.library().items {
            let units = Array(art.lines.joined().utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            #expect(CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count), "\(art.name)")
        }
    }

    @Test func bundledArtsAreRecognizedAndOrdinaryCaptionsAreNot() throws {
        for art in try Self.library().items {
            #expect(FeaturePhoneArtPolicy.isArt(art.text), "\(art.name)")
            #expect(FeaturePhoneArtPolicy.isArt("제목\n" + art.text), "\(art.name) after a line")
            var edited = art.lines
            edited[edited.count - 1] = "바꾼 줄"
            #expect(FeaturePhoneArtPolicy.isArt(edited.joined(separator: "\r\n")), "\(art.name) edited")
        }
        #expect(!FeaturePhoneArtPolicy.isArt("안녕하세요\n반갑습니다\n또 만나요"))
        #expect(!FeaturePhoneArtPolicy.isArt("(＾▽＾)"))
        let art = try Self.indentedArt()
        #expect(!FeaturePhoneArtPolicy.isArt(art.lines.prefix(2).joined(separator: "\n")))
    }

    @Test func artKeepsItsIndentationAndDropsSpeakerDecorationWhenRendered() throws {
        let art = try Self.indentedArt()
        let speaker = SpeakerPresentation.slots[0].id
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isSpeakerEnabled = true
        settings.setSpeakerPrefix("진행", for: 0)
        let segment = Self.segment("\n" + art.text + "  \n", speaker: speaker)

        #expect(SubtitleLineDisplayPolicy.displayLines(for: segment) == art.lines)
        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
        #expect(cue.isPreformattedArt)
        #expect(cue.lines.map(\.text) == art.lines)
        #expect(cue.lines.allSatisfy { $0.prefixText == nil && $0.avatarToken == nil })

        let ordinary = SubtitleVideoExportRenderer.renderedCue(
            for: Self.segment("  안녕하세요  ", speaker: speaker), settings: settings
        )
        #expect(!ordinary.isPreformattedArt)
        #expect(ordinary.lines.first?.prefixText == "진행")
        #expect(ordinary.lines.first?.text == "진행 안녕하세요")
    }

    /// Two extra rows of different widths start at the same column. Centered
    /// per line they would start far apart.
    @Test func burnedInArtRowsShareOneLeftEdgeUnderCenterAlignment() throws {
        let art = try Self.indentedArt()
        var settings = SubtitleStyleSettings.desktopDefault
        settings.alignment = .center
        settings.isSpeakerEnabled = false
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        let cue = SubtitleVideoExportRenderer.renderedCue(
            for: Self.segment(art.text + "\n--\n--------------------"), settings: settings
        )
        let image = try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: cue, width: 1280, height: 720, settings: settings
        )
        let bands = try Self.inkBands(image)
        let last = try #require(bands.last)
        let previous = try #require(bands.dropLast().last)
        #expect(abs(last.minX - previous.minX) <= 3, "\(previous) \(last)")
        #expect(last.maxX - previous.maxX > 40, "\(previous) \(last)")
    }

    /// Horizontal ink extents of each vertically separated run of rows.
    static func inkBands(_ image: CGImage) throws -> [(minX: Int, maxX: Int)] {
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
        var bands: [(minX: Int, maxX: Int)] = []
        var open = false
        for row in 0..<height {
            let columns = (0..<width).filter { pixels[(row * width + $0) * 4 + 3] > 64 }
            guard let first = columns.first, let last = columns.last else {
                open = false
                continue
            }
            if open {
                let band = bands.removeLast()
                bands.append((min(band.minX, first), max(band.maxX, last)))
            } else {
                bands.append((first, last))
                open = true
            }
        }
        return bands
    }

    @Test func artFontShrinksUntilTheBlockFits() {
        let lines = [String(repeating: "-", count: 60), "ab"]
        let font = FeaturePhoneArtFont.fittedFont(
            lines: lines, baseSize: 100, maxWidth: 600, maxHeight: 400, lineSpacing: 4
        )
        let widest = CTLineGetTypographicBounds(
            CTLineCreateWithAttributedString(NSAttributedString(
                string: lines[0],
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )), nil, nil, nil
        )
        #expect(widest <= 600)
        #expect(CTFontGetSize(font) < 100)
        let small = FeaturePhoneArtFont.fittedFont(
            lines: ["ab"], baseSize: 20, maxWidth: 600, maxHeight: 400, lineSpacing: 4
        )
        #expect(CTFontGetSize(small) == 20)
    }

    @Test func textHygieneProposesNothingForArt() throws {
        let rules = Set(SubtitleTextHygieneRule.allCases)
        for art in try Self.library().items {
            #expect(SubtitleTextHygienePolicy.fixed(art.text, rules: rules).text == art.text, "\(art.name)")
        }
        #expect(SubtitleTextHygienePolicy.fixed("  가  나  ", rules: rules).text == "가 나")
    }

    @Test func srtKeepsArtIndentationAndStillTrimsOrdinaryLines() throws {
        let art = try Self.indentedArt()
        let srt = SRTExport.contents(for: [Self.segment(art.text)])
        #expect(srt.hasSuffix("\n" + art.text))
        #expect(SRTParser.parse(srt).map(\.text) == [art.text])

        let ordinary = SRTExport.contents(for: [Self.segment("  안녕  \n  하세요  ")])
        #expect(ordinary.hasSuffix("\n안녕\n하세요"))
        let imported = SRTParser.parse("1\n00:00:00,000 --> 00:00:01,000\n   안녕    하세요  \n")
        #expect(imported.map(\.text) == ["안녕 하세요"])
    }

    @Test func insertionPutsArtOnItsOwnLinesAndRefusesPastTheLineLimit() throws {
        let art = try Self.indentedArt()
        let joined = art.text
        func snippet(_ text: String, at location: Int) -> String? {
            FeaturePhoneArtPolicy.insertionSnippet(
                art.lines, into: text, selection: NSRange(location: location, length: 0)
            )
        }
        #expect(snippet("", at: 0) == joined)
        #expect(snippet("앞뒤", at: 1) == "\n" + joined + "\n")
        #expect(snippet("앞\n", at: 2) == joined)
        let full = Array(repeating: "줄", count: SubtitleMultilineTextPolicy.maxExplicitLineCount - 1)
            .joined(separator: "\n")
        #expect(snippet(full, at: (full as NSString).length) == nil)
        #expect(snippet("a", at: 5) == nil)
    }
}
