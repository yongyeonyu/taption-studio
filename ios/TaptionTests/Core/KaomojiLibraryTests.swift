import Foundation
import TaptionSubtitleLearningKit
import Testing
@testable import Taption

/// `KAO1125A01`: the bundled kaomoji library loads, is single-line only, and
/// search finds items by Korean tag, by the kaomoji itself and by category.
@MainActor
struct KaomojiLibraryTests {
    @Test func appBundleLoadsTheWholeSingleLineLibrary() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))

        #expect(library.version == 2)
        #expect(library.categories.count == 10)
        #expect(library.itemCount == 452)
        #expect(library.categories.map(\.id) == [
            "happy", "sad", "angry", "surprised", "love",
            "greeting", "animals", "action", "other", "fusion"
        ])
        let texts = library.categories.flatMap(\.items).map(\.text)
        #expect(Set(texts).count == texts.count)
        #expect(texts.allSatisfy { $0.rangeOfCharacter(from: .newlines) == nil })
    }

    @Test func decodeDropsMultiLineAndEmptyItemsAndEmptyCategories() throws {
        let json = """
        {"version": 9, "categories": [
          {"id": "a", "name": "가", "items": [
            {"text": "(^o^)", "tags": ["기쁨"]},
            {"text": "line one\\nline two", "tags": []},
            {"text": "  ", "tags": []}
          ]},
          {"id": "b", "name": "나", "items": [{"text": "\\r\\n", "tags": []}]}
        ]}
        """
        let library = try KaomojiLibrary.decode(Data(json.utf8))

        #expect(library.version == 9)
        #expect(library.categories.map(\.id) == ["a"])
        #expect(library.categories.first?.items.map(\.text) == ["(^o^)"])
    }

    @Test func emptyQueryListsTheChosenCategoryOrEverything() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let sad = try #require(library.categories.first { $0.id == "sad" })

        #expect(library.items(matching: "", in: "sad") == sad.items)
        #expect(library.items(matching: "   ", in: nil).count == library.itemCount)
    }

    @Test func searchMatchesKoreanTagsAcrossCategoriesWithEveryTerm() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))

        let cats = library.items(matching: "고양이", in: "happy")
        #expect(!cats.isEmpty)
        #expect(cats.allSatisfy { $0.tags.contains { $0.contains("고양이") } })
        // The query searches every category, not only the selected one.
        let animals = try #require(library.categories.first { $0.id == "animals" })
        #expect(cats.contains { item in animals.items.contains(item) })

        let both = library.items(matching: "기쁨 미소", in: nil)
        #expect(!both.isEmpty)
        #expect(both.allSatisfy { item in
            item.tags.contains { $0.contains("기쁨") } && item.tags.contains { $0.contains("미소") }
        })
        #expect(library.items(matching: "기쁨 존재하지않는태그", in: nil).isEmpty)
    }

    @Test func searchMatchesTheKaomojiTextAndTheDisplayedCategoryName() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let first = try #require(library.categories.first?.items.first)

        #expect(library.items(matching: first.text, in: nil).first == first)

        let happyCount = try #require(library.categories.first { $0.id == "happy" }).items.count
        let byEnglishName = library.items(matching: "happy", in: nil) { category in
            category.id == "happy" ? "Happy" : category.name
        }
        #expect(byEnglishName.count >= happyCount)
    }
}

/// `KAO1125A01`: an inserted kaomoji is plain subtitle text, so every bundled
/// item survives SRT export and re-import unchanged.
@MainActor
struct KaomojiSRTRoundTripTests {
    @Test func everyBundledKaomojiSurvivesSRTExportAndImport() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let items = library.categories.flatMap(\.items)
        let segments = items.enumerated().map { index, item in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index) + 0.5,
                text: "자막 \(item.text) 끝"
            )
        }
        let exported = SRTExport.contents(for: segments)
        let imported = SRTParser.parse(exported)

        #expect(imported.count == items.count)
        for (segment, item) in zip(imported, items) {
            #expect(segment.text == "자막 \(item.text) 끝", "\(item.text) changed in SRT")
        }
    }
}

extension KaomojiLibraryTests {
    @Test func tagFilterIsExactAcrossCategoriesAndPopularTagsRankByUse() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))

        let cats = library.items(taggedWith: "고양이")
        #expect(!cats.isEmpty)
        #expect(cats.allSatisfy { $0.tags.contains("고양이") })
        #expect(library.items(taggedWith: "고양") .isEmpty)

        let tags = library.popularTags(in: "happy", limit: 12)
        #expect(tags.count == 12)
        #expect(Set(tags).count == tags.count)
        let happy = try #require(library.categories.first { $0.id == "happy" })
        let counts = tags.map { tag in happy.items.filter { $0.tags.contains(tag) }.count }
        #expect(counts == counts.sorted(by: >))
        #expect(library.popularTags(in: "missing", limit: 5).isEmpty)
        #expect(library.popularTags(in: "happy", limit: 0).isEmpty)
    }
}

/// `KAO1125A01`: the checks written for ordinary prose leave a picked kaomoji
/// alone, and still act on the text around it.
@MainActor
struct KaomojiTextProtectionTests {
    private let policy = FittedPackagingPolicy(
        targetCompactCharsMin: 16,
        targetCompactCharsMax: 60,
        hardMaxCompactChars: 80,
        minDurationSec: 0.5,
        hardMaxDurationSec: 6,
        maxCPS: 40,
        maxDisplayLines: 1,
        orphanLineMaxChars: 4,
        wordGapBreakSec: 0.65,
        sampleCount: 40
    )

    private func hasBracketWarning(_ text: String) -> Bool {
        SubtitleLintEngine.lint(text: text, duration: 5, policy: policy)
            .contains { $0.kind == .bracketUsage }
    }

    @Test func noBundledKaomojiRaisesTheBracketWarning() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let items = library.categories.flatMap(\.items)
        // The data really is full of brackets, so this measures something.
        #expect(items.filter { $0.text.contains("(") || $0.text.contains(")") }.count > 300)

        for item in items {
            #expect(!hasBracketWarning(item.text), "\(item.text) alone is flagged")
            #expect(!hasBracketWarning("자막 \(item.text) 끝"), "\(item.text) in a caption is flagged")
        }
    }

    @Test func aTypedBracketBesideAKaomojiIsStillFlagged() {
        #expect(!hasBracketWarning("오늘 날씨 좋다 (＾▽＾)"))
        #expect(hasBracketWarning("(웃음) 오늘 날씨 좋다 (＾▽＾)"))
        #expect(hasBracketWarning("오늘 날씨 좋다 (＾▽＾) [박수]"))
        // A face the library does not carry is ordinary text.
        #expect(hasBracketWarning("오늘 날씨 좋다 (가나다)"))
    }

    @Test func everyBundledKaomojiSurvivesEveryHygieneRule() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let rules = Set(SubtitleTextHygieneRule.allCases)
        let items = library.categories.flatMap(\.items)
        // Some items carry their own ellipsis, the form the rule rewrites.
        #expect(items.contains { $0.text.contains("…") })

        for item in items {
            for caption in [item.text, "자막 \(item.text) 끝", "자막 \(item.text)"] {
                let fixed = SubtitleTextHygienePolicy.fixed(caption, rules: rules)
                #expect(fixed.text == caption, "\(item.text) changed to \(fixed.text)")
                #expect(fixed.rules.isEmpty)
            }
        }
    }

    @Test func hygieneStillFixesTheTextAroundAKaomoji() {
        let rules = Set(SubtitleTextHygieneRule.allCases)
        let fixed = SubtitleTextHygienePolicy.fixed("그래서…  (×_×)…▱ 졌어요.", rules: rules)
        #expect(fixed.text == "그래서... (×_×)…▱ 졌어요")
        #expect(fixed.rules == [.ellipsisAsThreePeriods, .collapseRepeatedSpaces, .trailingPeriodOrComma])
    }

    @Test func rangesPreferTheLongestItemAndNeverOverlap() {
        let kaomoji = KaomojiTextProtection.longestFirst(["(^o^)", "\\(^o^)/", ""])
        let text = "a \\(^o^)/ b (^o^) c"
        let found = KaomojiTextProtection.ranges(in: text, kaomoji: kaomoji).map { String(text[$0]) }
        #expect(found == ["\\(^o^)/", "(^o^)"])
        #expect(KaomojiTextProtection.removingKaomoji(from: text, kaomoji: kaomoji) == "a  b  c")
        #expect(KaomojiTextProtection.mapOutsideKaomoji(text, kaomoji: kaomoji) { $0.uppercased() }
            == "A \\(^o^)/ B (^o^) C")
        #expect(KaomojiTextProtection.ranges(in: "", kaomoji: kaomoji).isEmpty)
    }
}
