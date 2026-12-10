import CoreGraphics
import CoreText
import Foundation
import TaptionSubtitleLearningKit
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

    /// `ARTWRP1209`: a sentence in an art caption wraps into more rows; the
    /// art keeps the caption's size. The old rule shrank everything to the
    /// sentence's width.
    @Test func ordinaryLineInAnArtCaptionWrapsInsteadOfShrinkingTheArt() throws {
        let art = try Self.indentedArt()
        let sentence = "Good morning! I'm out by the lake before sunrise, and it is very quiet here."
        let lines = [sentence] + art.lines
        let artIndices = FeaturePhoneArtPolicy.artLineIndices(in: lines)
        #expect(artIndices == Set(1...art.lines.count))
        #expect(FeaturePhoneArtPolicy.artLineIndices(in: ["hello", "there", "again"]).isEmpty)

        let layout = FeaturePhoneArtFont.fittedLayout(
            lines: lines, artLineIndices: artIndices,
            baseSize: 40, maxWidth: 600, maxHeight: 2_000, lineSpacing: 4
        )
        #expect(CTFontGetSize(layout.font) == 40)
        #expect(layout.rows.count > lines.count)
        #expect(layout.rows.filter { $0.sourceLine > 0 }.map(\.text) == art.lines)
        #expect(layout.rows.filter { $0.sourceLine == 0 }.map(\.text).joined(separator: " ") == sentence)
        for row in layout.rows {
            let width = CTLineGetTypographicBounds(
                CTLineCreateWithAttributedString(NSAttributedString(
                    string: row.text,
                    attributes: [NSAttributedString.Key(kCTFontAttributeName as String): layout.font]
                )), nil, nil, nil
            )
            #expect(width <= 600, "\(row.text)")
        }
        // The rule it replaces: one font for the widest line of all.
        let shrunk = FeaturePhoneArtFont.fittedFont(
            lines: lines, baseSize: 40, maxWidth: 600, maxHeight: 2_000, lineSpacing: 4
        )
        #expect(CTFontGetSize(shrunk) < 40)

        // An art wider than the frame still shrinks, and height still bounds the block.
        let wide = FeaturePhoneArtFont.fittedLayout(
            lines: [String(repeating: "-", count: 60), "ab"], artLineIndices: [],
            baseSize: 100, maxWidth: 600, maxHeight: 400, lineSpacing: 4
        )
        #expect(CTFontGetSize(wide.font) < 100)
        #expect(wide.rows.map(\.text) == [String(repeating: "-", count: 60), "ab"])
        let tall = FeaturePhoneArtFont.fittedLayout(
            lines: lines, artLineIndices: artIndices,
            baseSize: 40, maxWidth: 600, maxHeight: 120, lineSpacing: 4
        )
        #expect(CTFontGetSize(tall.font) < 40)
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

/// `ART1125A01` completion conditions, checked for all 26 bundled arts: the
/// burned-in raster keeps the shape, and the caption warnings written for
/// prose stay off a picture.
struct FeaturePhoneArtAllArtsTests {
    private static let binCount = 40

    /// Where the ink sits from left to right, as fractions over `binCount`
    /// equal slices of the ink's own width. It does not depend on size, line
    /// spacing or position, only on the columns the glyphs occupy.
    static func columnProfile(_ image: CGImage) throws -> [Double] {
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
        var columns = [Int](repeating: 0, count: width)
        for row in 0..<height {
            for column in 0..<width where pixels[(row * width + column) * 4 + 3] > 64 {
                columns[column] += 1
            }
        }
        let minX = try #require(columns.firstIndex { $0 > 0 })
        let maxX = try #require(columns.lastIndex { $0 > 0 })
        let span = Double(maxX - minX + 1)
        var bins = [Double](repeating: 0, count: binCount)
        for column in minX...maxX {
            let bin = min(binCount - 1, Int(Double(column - minX) / span * Double(binCount)))
            bins[bin] += Double(columns[column])
        }
        let total = bins.reduce(0, +)
        return bins.map { $0 / total }
    }

    static func inkWidth(_ image: CGImage) throws -> CGFloat {
        let bands = try FeaturePhoneArtCueTests.inkBands(image)
        let minX = try #require(bands.map(\.minX).min())
        let maxX = try #require(bands.map(\.maxX).max())
        return CGFloat(maxX - minX + 1)
    }

    /// The reference drawn at the size that makes it as wide as `image`, so
    /// stroke weight and rasterization are alike on both sides.
    static func reference(lines: [String], matching image: CGImage) throws -> CGImage {
        let trial = try referenceImage(lines: lines)
        let size = 40 * (try inkWidth(image)) / (try inkWidth(trial))
        return try referenceImage(lines: lines, size: size)
    }

    static func distance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        zip(lhs, rhs).reduce(0) { $0 + abs($1.0 - $1.1) }
    }

    /// The art drawn with plain CoreText in D2Coding, every row from the same
    /// left edge. Shares no code with the export renderer.
    static func referenceImage(lines: [String], size: CGFloat = 40) throws -> CGImage {
        let font = CTFontCreateWithName(FeaturePhoneArtFont.preferredName as CFString, size, nil)
        let width = Int(size * 60), rowHeight = Int(size * 1.5)
        let height = rowHeight * (lines.count + 1)
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        for (index, text) in lines.enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: text,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):
                        CGColor(red: 1, green: 1, blue: 1, alpha: 1)
                ]
            ))
            context.textPosition = CGPoint(x: size, y: CGFloat(height - rowHeight * (index + 1)))
            CTLineDraw(line, context)
        }
        return try #require(context.makeImage())
    }

    static func burnedIn(_ text: String) throws -> CGImage {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.alignment = .center
        settings.isSpeakerEnabled = false
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.borderWidth = 0
        // Large glyphs, so the comparison is about columns and not pixels.
        settings.fontSize = 96
        let cue = SubtitleVideoExportRenderer.renderedCue(
            for: FeaturePhoneArtCueTests.segment(text), settings: settings
        )
        return try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: cue, width: 2560, height: 1440, settings: settings
        )
    }

    /// Measured 2026-12-08: the 26 intact arts differ from the reference by
    /// 0.02 to 0.12; the seven arts with indented rows, stripped, by 0.25 to 0.73.
    static let shapeTolerance = 0.15

    @Test func everyArtKeepsItsShapeInTheBurnedInRaster() throws {
        let arts = try FeaturePhoneArtCueTests.library().items
        #expect(arts.count == 26)
        for art in arts {
            let cue = SubtitleVideoExportRenderer.renderedCue(
                for: FeaturePhoneArtCueTests.segment(art.text), settings: .desktopDefault
            )
            #expect(cue.isPreformattedArt, "\(art.name)")
            #expect(cue.lines.map(\.text) == art.lines, "\(art.name)")

            let image = try Self.burnedIn(art.text)
            let drawn = try Self.columnProfile(image)
            let reference = try Self.columnProfile(try Self.reference(lines: art.lines, matching: image))
            let difference = Self.distance(drawn, reference)
            #expect(difference <= Self.shapeTolerance, "\(art.name) differs by \(difference)")
        }
    }

    /// The measure above can fail: an art whose rows lost their indentation is
    /// far from the burned-in picture of the intact art.
    @Test func theShapeMeasureRejectsAnArtThatLostItsIndentation() throws {
        let arts = try FeaturePhoneArtCueTests.library().items.filter { art in
            art.lines.contains { $0.hasPrefix("  ") }
        }
        #expect(!arts.isEmpty)
        for art in arts {
            let image = try Self.burnedIn(art.text)
            let drawn = try Self.columnProfile(image)
            let stripped = art.lines.map { $0.trimmingCharacters(in: .whitespaces) }
            let broken = try Self.columnProfile(try Self.reference(lines: stripped, matching: image))
            let difference = Self.distance(drawn, broken)
            #expect(difference > 0.22, "\(art.name) differs by only \(difference)")
        }
    }

    private let policy = FittedPackagingPolicy(
        targetCompactCharsMin: 16,
        targetCompactCharsMax: 20,
        hardMaxCompactChars: 24,
        minDurationSec: 0.5,
        hardMaxDurationSec: 3.2,
        maxCPS: 10,
        maxDisplayLines: 1,
        orphanLineMaxChars: 4,
        wordGapBreakSec: 0.65,
        sampleCount: 40
    )

    @Test func noArtRaisesAProseWarningAndAShortOneStillRaisesDuration() throws {
        for art in try FeaturePhoneArtCueTests.library().items {
            let shown = SubtitleSegment(index: 1, start: 0, end: 3, text: art.text)
            #expect(SubtitleLintEngine.lintDocument([shown], policy: policy)[shown.id] == nil, "\(art.name)")
            #expect(!SubtitleLintEngine.reportsCanvasWrap(physicalLines: art.lines.count, text: art.text))

            let flash = SubtitleSegment(index: 1, start: 0, end: 0.1, text: art.text)
            let kinds = SubtitleLintEngine.lintDocument([flash], policy: policy)[flash.id]?.map(\.kind)
            #expect(kinds == [.tooShortDuration], "\(art.name)")
        }
    }

    @Test func anOrdinaryMultiLineCaptionIsStillWarned() {
        let text = "안녕하세요 (웃음)\n반갑습니다 여러분\n또 만나요 다음에"
        let kinds = SubtitleLintEngine.lint(text: text, duration: 3, policy: policy).map(\.kind)
        #expect(kinds.contains(.tooManyLines))
        #expect(kinds.contains(.bracketUsage))
        #expect(SubtitleLintEngine.reportsCanvasWrap(physicalLines: 3, text: text))
        #expect(!SubtitleLintEngine.reportsCanvasWrap(physicalLines: 1, text: text))
    }
}
