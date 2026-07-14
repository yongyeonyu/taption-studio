import Testing
@testable import Taption

struct LanguagePolicyResolverTests {
    @Test func validatedCustomWinsPerKind() {
        let a = LanguagePolicyAvailability(
            language: "kor",
            hasBuiltinLora: true, hasBuiltinDL: true,
            hasCustomLora: true, hasCustomDL: false
        )
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .custom(language: "kor", kind: .lora))
        // No custom dl -> falls to the enabled built-in dl.
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .builtin(language: "kor", kind: .dl))
    }

    @Test func builtinUsedWhenNoCustom() {
        let a = LanguagePolicyAvailability(language: "kor", hasBuiltinLora: true, hasBuiltinDL: true)
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .builtin(language: "kor", kind: .lora))
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .builtin(language: "kor", kind: .dl))
    }

    @Test func perKindBuiltinDisableFallsToGenericWhenNoCustom() {
        // User keeps built-in lora but drops built-in dl to generic.
        let a = LanguagePolicyAvailability(
            language: "kor",
            hasBuiltinLora: true, hasBuiltinDL: true,
            useBuiltinLora: true, useBuiltinDL: false
        )
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .builtin(language: "kor", kind: .lora))
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .generic)
    }

    @Test func customStillWinsEvenIfBuiltinDisabled() {
        let a = LanguagePolicyAvailability(
            language: "jpn",
            hasBuiltinLora: true,
            hasCustomLora: true,
            useBuiltinLora: false
        )
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .custom(language: "jpn", kind: .lora))
    }

    @Test func unknownLanguageWithNothingResolvesToGeneric() {
        let a = LanguagePolicyAvailability(language: "xyz")
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .generic)
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .generic)
    }

    @Test func resolvedPolicyIDMatchesRegistryContract() {
        let a = LanguagePolicyAvailability(
            language: "kor",
            hasBuiltinDL: true,
            hasCustomLora: true
        )
        #expect(LanguagePolicyResolver.resolvedPolicyID(.lora, availability: a) == "custom_kor_lora")
        #expect(LanguagePolicyResolver.resolvedPolicyID(.dl, availability: a) == "kor_dl")
        let none = LanguagePolicyAvailability(language: "kor")
        #expect(LanguagePolicyResolver.resolvedPolicyID(.lora, availability: none) == "generic_policy")
    }
}
