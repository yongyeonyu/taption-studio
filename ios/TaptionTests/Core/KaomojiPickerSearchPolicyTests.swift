import Foundation
import Testing
@testable import Taption

/// `KAOSRC1208`: the kaomoji picker searches by what is typed into the
/// subtitle after it opened, and a pick replaces exactly that typed word.
@MainActor
struct KaomojiPickerSearchPolicyTests {
    private func anchor(_ text: String, caret: Int, length: Int = 0) -> KaomojiPickerSearchAnchor {
        KaomojiPickerSearchAnchor(text: text, selection: NSRange(location: caret, length: length))
    }

    private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

    @Test func nothingTypedYetIsAnEmptyQueryAtTheCaret() {
        let typed = KaomojiPickerSearchPolicy.typed(
            since: anchor("안녕 하세요", caret: 3), text: "안녕 하세요", selection: caret(3)
        )
        #expect(typed == .init(query: "", range: NSRange(location: 3, length: 0)))
    }

    @Test func textTypedAtTheCaretIsTheQueryAndItsRange() {
        let typed = KaomojiPickerSearchPolicy.typed(
            since: anchor("안녕 하세요", caret: 3), text: "안녕 고양이하세요", selection: caret(6)
        )
        #expect(typed == .init(query: "고양이", range: NSRange(location: 3, length: 3)))
    }

    @Test func surroundingSpacesStayInTheRangeButNotInTheQuery() {
        let typed = KaomojiPickerSearchPolicy.typed(
            since: anchor("가나", caret: 1), text: "가 기쁨 미소 나", selection: caret(8)
        )
        #expect(typed == .init(query: "기쁨 미소", range: NSRange(location: 1, length: 7)))
    }

    @Test func aSelectionAtOpenIsReplacedByTheTypedWord() {
        // "나다" was selected when the picker opened; typing replaced it.
        let typed = KaomojiPickerSearchPolicy.typed(
            since: anchor("가나다라", caret: 1, length: 2), text: "가토끼라", selection: caret(3)
        )
        #expect(typed == .init(query: "토끼", range: NSRange(location: 1, length: 2)))
    }

    @Test func movedCaretDeletedPrefixLineBreakAndLongRunsAreNotAQuery() {
        let opened = anchor("안녕 하세요", caret: 3)
        // Caret moved away from the end of the typed word.
        #expect(KaomojiPickerSearchPolicy.typed(since: opened, text: "안녕 고양이하세요", selection: caret(4)) == nil)
        // A selection is not a caret.
        #expect(KaomojiPickerSearchPolicy.typed(
            since: opened, text: "안녕 고양이하세요", selection: NSRange(location: 3, length: 3)
        ) == nil)
        // Backspace went past the anchor.
        #expect(KaomojiPickerSearchPolicy.typed(since: opened, text: "안녕하세요", selection: caret(2)) == nil)
        // Text after the caret changed.
        #expect(KaomojiPickerSearchPolicy.typed(since: opened, text: "안녕 고양이하세", selection: caret(6)) == nil)
        // A line break is subtitle text, not a search word.
        #expect(KaomojiPickerSearchPolicy.typed(since: opened, text: "안녕 고\n하세요", selection: caret(5)) == nil)
        // So is a long run.
        let long = String(repeating: "가", count: KaomojiPickerSearchPolicy.maxQueryLength + 1)
        #expect(KaomojiPickerSearchPolicy.typed(
            since: opened, text: "안녕 \(long)하세요", selection: caret(3 + long.utf16.count)
        ) == nil)
        let limit = String(repeating: "가", count: KaomojiPickerSearchPolicy.maxQueryLength)
        #expect(KaomojiPickerSearchPolicy.typed(
            since: opened, text: "안녕 \(limit)하세요", selection: caret(3 + limit.utf16.count)
        )?.query == limit)
    }

    @Test func emojiBeforeTheCaretKeepsUTF16Ranges() {
        let text = "👋가"
        let opened = anchor(text, caret: 2)
        let typed = KaomojiPickerSearchPolicy.typed(since: opened, text: "👋곰가", selection: caret(3))
        #expect(typed == .init(query: "곰", range: NSRange(location: 2, length: 1)))
    }

    @Test func hangulBeingComposedAlreadyMatches() {
        let fields = ["고양이", "동물"]
        func matches(_ query: String) -> Bool {
            PickerSearchText.matches(terms: PickerSearchText.terms(query), fields: fields)
        }
        // The steps a two-set keyboard goes through on the way to "고양이".
        #expect(PickerSearchText.terms("ㄱ").isEmpty)
        for step in ["고", "공", "고야", "고양", "고양ㅇ", "고양이"] {
            #expect(matches(step), "\(step)")
        }
        // "토끼" passes through "톢", "닭고기" through "닭곡".
        #expect(PickerSearchText.matches(terms: PickerSearchText.terms("톢"), fields: ["토끼"]))
        #expect(PickerSearchText.matches(terms: PickerSearchText.terms("닭곡"), fields: ["닭고기"]))
        // A finished final consonant is not loosened into another word.
        #expect(!PickerSearchText.matches(terms: PickerSearchText.terms("곰"), fields: ["고양이"]))
        #expect(!matches("고영"))
        #expect(!matches("강아지"))
        #expect(matches("고양 동"))
        #expect(!matches("고양 강"))
        #expect(PickerSearchText.matches(terms: PickerSearchText.terms("CAT"), fields: ["Cat face"]))
        #expect(PickerSearchText.terms("  ").isEmpty)
    }

    @Test func kaomojiSearchFindsByTagTextAndCategoryWhileComposing() throws {
        let library = try #require(KaomojiLibrary.load(bundle: .main))
        let whole = library.items(matching: "고양이", in: nil)
        #expect(!whole.isEmpty)
        // One jamo short of the last syllable finds at least the same items.
        let composing = library.items(matching: "고양ㅇ", in: nil)
        #expect(Set(composing.map(\.text)).isSuperset(of: whole.map(\.text)))
        #expect(composing.count < library.itemCount)
        // A lone consonant is not a word yet: nothing is filtered.
        #expect(library.items(matching: "ㄱ", in: nil).count == library.itemCount)
        // The kaomoji itself.
        let first = try #require(library.categories.first?.items.first)
        #expect(library.items(matching: first.text, in: nil).contains(first))
        // A category name.
        let sad = try #require(library.categories.first { $0.id == "sad" })
        let byCategory = library.items(matching: sad.name, in: nil)
        #expect(Set(byCategory.map(\.text)).isSuperset(of: sad.items.map(\.text)))
        #expect(library.items(matching: "존재하지않는검색어", in: nil).isEmpty)
    }

    @Test func artSearchFindsByNameTagAndCategory() throws {
        let library = try #require(FeaturePhoneArtLibrary.bundled)
        let all = library.categories.flatMap(\.items)
        #expect(library.items(matching: "").count == all.count)
        #expect(library.items(matching: "ㅌ").count == all.count)

        let rabbit = library.items(matching: "토끼")
        #expect(rabbit.contains { $0.name == "토끼" })
        #expect(rabbit.count < all.count)
        // Still composing the second syllable.
        #expect(library.items(matching: "톢").contains { $0.name == "토끼" })

        // A tag that is not the item's name.
        let cats = library.items(matching: "고양이")
        #expect(cats.contains { $0.name == "모나" })
        #expect(cats.allSatisfy { item in
            item.name.contains("고양이") || item.tags.contains { $0.contains("고양이") }
        })

        // A category name, as shown and as given by the caller.
        let animals = try #require(library.categories.first { $0.id == "animals" })
        #expect(Set(library.items(matching: animals.name).map(\.name)).isSuperset(of: animals.items.map(\.name)))
        let byDisplayName = library.items(matching: "creatures") { $0.id == "animals" ? "Creatures" : $0.name }
        #expect(byDisplayName.map(\.name) == animals.items.map(\.name))

        // Every term must match.
        #expect(library.items(matching: "고양이 인사").contains { $0.name == "절하는 고양이" })
        #expect(!library.items(matching: "고양이 인사").contains { $0.name == "모나" })
        #expect(library.items(matching: "존재하지않는검색어").isEmpty)
    }

    @Test func searchPromptIsAuthoredInEnglishAndKorean() throws {
        for (language, expected) in [("en", "Type to search"), ("ko", "입력해서 찾기")] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            #expect(bundle.localizedString(forKey: "kaomoji.picker.search_prompt", value: nil, table: nil) == expected)
        }
    }

    // MARK: - KAOCLR1208: closing without a pick

    @Test func closingRemovesExactlyWhatWasTypedSinceThePickerOpened() {
        let opened = anchor("안녕 하세요", caret: 3)
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕 고양이하세요", selection: caret(6)
        ) == NSRange(location: 3, length: 3))
        // Spaces typed around the word go too: the text is back as it was.
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕  고양이 하세요", selection: caret(8)
        ) == NSRange(location: 3, length: 5))
        // A syllable still being composed is part of the word.
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕 톢하세요", selection: caret(4)
        ) == NSRange(location: 3, length: 1))
    }

    @Test func closingWithNothingTypedRemovesNothing() {
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: anchor("안녕 하세요", caret: 3), text: "안녕 하세요", selection: caret(3)
        ) == nil)
    }

    @Test func closingKeepsTextThatIsNotASearchWord() {
        let opened = anchor("안녕 하세요", caret: 3)
        // Text from before the picker opened was edited.
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안 고양이하세요", selection: caret(5)
        ) == nil)
        // The caret left the typed word.
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕 고양이하세요", selection: caret(1)
        ) == nil)
        // A line break or a long run is the subtitle being written.
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕 고\n양이하세요", selection: caret(7)
        ) == nil)
        let sentence = String(repeating: "가", count: KaomojiPickerSearchPolicy.maxQueryLength + 1)
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: opened, text: "안녕 \(sentence)하세요", selection: caret(3 + sentence.count)
        ) == nil)
    }
}
