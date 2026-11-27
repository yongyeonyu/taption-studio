import Foundation
import Testing
@testable import Taption

/// `ART1125A01`: the bundled feature-phone multi-line arts are authored for
/// D2Coding 1.3.2 cells. Every character must be one D2Coding draws itself
/// (no fallback font), and box-shaped arts keep their sides on one column.
struct FeaturePhoneArtD2CodingTests {
    /// Characters measured in D2Coding-Ver1.3.2-20180524.ttf with CoreText on
    /// 2026-11-28: each has its own glyph, 1 cell (halfwidth) or 2 cells
    /// (Hangul, kana, fullwidth forms, CJK punctuation). Add a character here
    /// only after measuring it in that font.
    static let d2CodingCharacters = Set(
        " \"'()*+,./0235:<>AIJOUW[\\]^_`abcdhilnoprty{|}"
            + "¨°³´·¸×ˆ˘θωД”„•‾‿↻⇆∀∧∨∩∪⊂⌒"
            + "─━┃┌┏┐┓└┗┘┛┠┨┳┷┻═╭╮╯╰▄▆▇■▷▾◁◎●☆♡♥♪❚"
            + "、。】〓しっつづニノーㅁㅅ게내놨눈다뒤들라랑사썹었에을저쨕칵햝）／Ｕ＼＿ｃｙ｜￣"
    )

    struct Art: Decodable {
        let name: String
        let lines: [String]
    }

    struct Category: Decodable {
        let items: [Art]
    }

    struct File: Decodable {
        let count: Int
        let categories: [Category]
    }

    static func bundledArts() throws -> (count: Int, arts: [Art]) {
        let url = try #require(Bundle.main.url(forResource: "FeaturePhoneArt", withExtension: "json"))
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        return (file.count, file.categories.flatMap(\.items))
    }

    /// D2Coding cell width: 2 for Hangul, kana, CJK punctuation and fullwidth
    /// forms, 1 for everything else this data uses.
    static func cells(_ text: Substring) -> Int {
        text.unicodeScalars.reduce(0) { total, scalar in
            let value = scalar.value
            let wide = (0x1100...0x115F).contains(value) || (0x3000...0x30FF).contains(value)
                || (0x3130...0x318F).contains(value) || (0xAC00...0xD7A3).contains(value)
                || (0xFF01...0xFF60).contains(value) || (0xFFE0...0xFFE6).contains(value)
            return total + (wide ? 2 : 1)
        }
    }

    @Test func everyArtCharacterHasAD2CodingGlyph() throws {
        let (count, arts) = try Self.bundledArts()

        #expect(count == 26)
        #expect(arts.count == 26)
        for art in arts {
            #expect(art.lines.count >= 3, "\(art.name)")
            for line in art.lines {
                let outside = line.filter { !Self.d2CodingCharacters.contains($0) }
                #expect(outside.isEmpty, "\(art.name): \(outside)")
                #expect(line == line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression),
                        "\(art.name) has trailing spaces")
            }
        }
    }

    @Test func boxShapedArtsKeepTheirSidesOnOneColumn() throws {
        let arts = Dictionary(uniqueKeysWithValues: try Self.bundledArts().arts.map { ($0.name, $0.lines) })

        for name in ["고양이 길쭉", "곰 얼굴", "강아지", "미소 박스", "기차"] {
            let lines = try #require(arts[name])
            #expect(Set(lines.map { Self.cells($0[...]) }).count == 1, "\(name)")
        }
        // Piano: the right edge "||" sits in the same column under the lid's ┐.
        let piano = try #require(arts["피아노 고양이"])
        let lid = try #require(piano[0].firstIndex(of: "┐"))
        let edge = Self.cells(piano[0][..<lid])
        for line in piano.dropFirst() {
            let bars = try #require(line.range(of: "||"))
            #expect(Self.cells(line[..<bars.lowerBound]) + 1 == edge, "\(line)")
        }
        // Love letter: the bubble's tail line is exactly as wide as the bubble.
        let letter = try #require(arts["사랑 고백"])
        #expect(Self.cells(letter[0][...]) == Self.cells(letter[1][...]))
    }
}
