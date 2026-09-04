import Foundation
import TaptionSubtitleLearningKit
import Testing
@testable import Taption

struct LanguagePolicyResolverTests {
    private func packaging(maxCPS: Double, sampleCount: Int = 40) -> FittedPackagingPolicy {
        FittedPackagingPolicy(
            targetCompactCharsMin: 12,
            targetCompactCharsMax: 18,
            hardMaxCompactChars: 24,
            minDurationSec: 0.3,
            hardMaxDurationSec: 3.2,
            maxCPS: maxCPS,
            maxDisplayLines: 2,
            orphanLineMaxChars: 4,
            wordGapBreakSec: 0.65,
            sampleCount: sampleCount
        )
    }

    private func timing(maxCPS: Double, sampleCount: Int = 40) -> FittedDLTimingPolicy {
        FittedDLTimingPolicy(
            hardMaxDurationMinSec: 2.8,
            hardMaxDurationSec: 3.2,
            minDurationSec: 0.3,
            maxCPS: maxCPS,
            wordGapBreakSec: 0.65,
            sampleCount: sampleCount
        )
    }

    private func custom(
        kind: SubtitlePolicyKind,
        maxCPS: Double
    ) -> CustomSubtitlePolicyBundle {
        CustomSubtitlePolicyBundle(
            language: "kor",
            kind: kind,
            packaging: kind == .lora ? packaging(maxCPS: maxCPS) : nil,
            timing: kind == .dl ? timing(maxCPS: maxCPS) : nil,
            validated: true,
            coverage: 1,
            sampleCount: 40
        )
    }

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

    @Test func appAvailabilityComesFromShippedRegistry() {
        #expect(SubtitleLearningRuntime.shippedLanguages.contains("kor"))
        let korean = SubtitleLearningRuntime.builtinAvailability(for: "kor")
        #expect(korean.lora)
        #expect(korean.dl)
        let unknown = SubtitleLearningRuntime.builtinAvailability(for: "xyz")
        #expect(!unknown.lora)
        #expect(!unknown.dl)
    }

    @Test func editorLinterFallsBackToShippedPackagingWithoutCustom() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lint-registry-\(UUID().uuidString)", isDirectory: true)
        let policy = SubtitleLearningRuntime.resolvedLintPolicy(
            for: "kor",
            directory: directory
        )
        #expect(policy != nil)
        #expect((policy?.hardMaxCompactChars ?? 0) > 0)
        #expect((policy?.maxCPS ?? 0) > 0)
    }

    @Test func editorLinterResolvesBothKindsIndependentlyAndUsesStricterCap() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lint-custom-both-\(UUID().uuidString)", isDirectory: true)
        let store = CustomSubtitlePolicyStore(directory: directory)
        try store.store(custom(kind: .lora, maxCPS: 12))
        try store.store(custom(kind: .dl, maxCPS: 7))

        let result = try #require(
            SubtitleLearningRuntime.resolvedLintPolicyResult(
                for: "kor",
                directory: directory
            )
        )
        #expect(result.loraPolicyID == "custom_kor_lora")
        #expect(result.dlPolicyID == "custom_kor_dl")
        #expect(result.loraMaxCPS == 12)
        #expect(result.dlMaxCPS == 7)
        #expect(result.effectiveMaxCPS == 7)
        #expect(result.policy.maxCPS == 7)
    }

    @Test func editorLinterSupportsCustomLoraOnlyAndCustomDLOnly() throws {
        let loraDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lint-custom-lora-\(UUID().uuidString)", isDirectory: true)
        try CustomSubtitlePolicyStore(directory: loraDirectory)
            .store(custom(kind: .lora, maxCPS: 6))
        let loraOnly = try #require(
            SubtitleLearningRuntime.resolvedLintPolicyResult(
                for: "kor",
                directory: loraDirectory
            )
        )
        #expect(loraOnly.loraPolicyID == "custom_kor_lora")
        #expect(loraOnly.dlPolicyID == "kor_dl")
        #expect(loraOnly.policy.maxCPS == 6)

        let dlDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lint-custom-dl-\(UUID().uuidString)", isDirectory: true)
        try CustomSubtitlePolicyStore(directory: dlDirectory)
            .store(custom(kind: .dl, maxCPS: 8))
        let dlOnly = try #require(
            SubtitleLearningRuntime.resolvedLintPolicyResult(
                for: "kor",
                directory: dlDirectory
            )
        )
        #expect(dlOnly.loraPolicyID == "kor_lora")
        #expect(dlOnly.dlPolicyID == "custom_kor_dl")
        #expect(dlOnly.dlMaxCPS == 8)
        #expect(dlOnly.policy.maxCPS == min(dlOnly.loraMaxCPS, 8))
    }

    @Test func editorLinterUnknownLanguageUsesIndependentGenericSources() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lint-generic-\(UUID().uuidString)", isDirectory: true)
        let result = try #require(
            SubtitleLearningRuntime.resolvedLintPolicyResult(
                for: "xyz",
                directory: directory
            )
        )
        #expect(result.loraPolicyID == "generic_policy")
        #expect(result.dlPolicyID == "generic_policy")
        #expect(result.policy.maxCPS == min(result.loraMaxCPS, result.dlMaxCPS))
    }
}
