import Testing
@testable import Taption

struct SpeakerEmojiCatalogTests {
    @Test func premadeSetIsNonEmptyAndHasStableUniqueValues() {
        let values = SpeakerEmojiCatalog.premadeValues
        #expect(!values.isEmpty)
        #expect(Set(values).count == values.count)
        #expect(values.allSatisfy { !$0.isEmpty })
    }

    @Test func premadeOptionIdentityMatchesValue() {
        let option = SpeakerEmojiOption(value: "🙂", label: "Smiling face")
        #expect(option.id == "🙂")
    }

    @Test func isPremadeValueRecognizesCatalogMembers() {
        #expect(SpeakerEmojiCatalog.isPremadeValue(SpeakerEmojiCatalog.premadeValues[0]))
        #expect(SpeakerEmojiCatalog.isPremadeValue("definitely-not-in-set") == false)
    }
}
