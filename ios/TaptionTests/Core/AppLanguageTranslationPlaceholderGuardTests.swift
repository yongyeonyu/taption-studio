import Testing
@testable import Taption

/// Owner escalation ("{값1}"): Apple on-device translation localized literal
/// `{value1}` template tokens, breaking runtime substitution. These tests pin
/// the mask/restore guard and the fall-back-to-English safety.
struct AppLanguageTranslationPlaceholderGuardTests {
    @Test func maskReplacesEachPlaceholderWithIndexedSentinel() {
        let masked = AppLanguageTranslationPlaceholderGuard.maskedSourceText(
            "Frame {value1} of {value2}"
        )

        #expect(masked == "Frame ⟦0⟧ of ⟦1⟧")
    }

    @Test func maskLeavesPlaceholderFreeTextUnchanged() {
        let source = "Playhead Actions"

        #expect(
            AppLanguageTranslationPlaceholderGuard.maskedSourceText(source) == source
        )
    }

    @Test func restoreRoundTripsSentinelsBackToOriginalTokens() {
        let source = "{value1} · downloaded"
        let translated = "⟦0⟧ · 다운로드됨"

        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            translated,
            source: source
        )

        #expect(restored == "{value1} · 다운로드됨")
    }

    @Test func restoreHandlesReorderedSentinels() {
        let source = "Loaded {value1} video{value2}."
        let translated = "⟦1⟧개의 비디오 ⟦0⟧을 불러왔습니다."

        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            translated,
            source: source
        )

        #expect(restored == "{value2}개의 비디오 {value1}을 불러왔습니다.")
    }

    @Test func restoreFallsBackWhenTranslatorDropsASentinel() {
        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            "프레임",
            source: "Frame {value1}"
        )

        #expect(restored == nil)
    }

    @Test func restoreFallsBackWhenTranslatorDuplicatesASentinel() {
        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            "⟦0⟧ 프레임 ⟦0⟧",
            source: "Frame {value1}"
        )

        #expect(restored == nil)
    }

    @Test func restoreFallsBackWhenTranslationContainsLocalizedPlaceholder() {
        // The legacy pollution shape: the translator rewrote the token itself.
        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            "프레임 {값1}",
            source: "Frame {value1}"
        )

        #expect(restored == nil)
    }

    @Test func restoreFallsBackWhenBraceTokensAppearFromNowhere() {
        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            "재생 {value9} 동작",
            source: "Playhead Actions"
        )

        #expect(restored == nil)
    }

    @Test func restorePassesThroughCleanPlaceholderFreeTranslation() {
        let restored = AppLanguageTranslationPlaceholderGuard.restoredTranslation(
            "플레이헤드 동작",
            source: "Playhead Actions"
        )

        #expect(restored == "플레이헤드 동작")
    }

    @Test func placeholderTokensPreserveOrderAndDuplicates() {
        let tokens = AppLanguageTranslationPlaceholderGuard.placeholderTokens(
            in: "{value2} then {value1} then {value1}"
        )

        #expect(tokens == ["{value2}", "{value1}", "{value1}"])
    }
}
