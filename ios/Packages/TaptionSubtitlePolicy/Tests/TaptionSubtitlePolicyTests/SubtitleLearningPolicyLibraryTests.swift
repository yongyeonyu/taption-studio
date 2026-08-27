import Testing
@testable import TaptionSubtitlePolicy

@Suite struct SubtitleLearningPolicyLibraryTests {
    @Test func versionedSnapshotIsValidAndKeepsExactCutFirst() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == TaptionSubtitlePolicyVersion.current)
        #expect(SubtitleLearningPolicyLibrary.isValid)
        #expect(SubtitleLearningPolicyLibrary.highestTimingPriority == "cut_exact")
        #expect(SubtitleLearningPolicyLibrary.timingPriorityOrder == [
            "cut_exact",
            "source_stt_start",
            "source_stt_end",
            "line_break_and_split",
            "gap_bridge"
        ])
        #expect(SubtitleLearningPolicyLibrary.forbidsGapBridgeAcrossExactCut)
        #expect(SubtitleLearningPolicyLibrary.helpVersionLabel == "LoRA Policy v01.02.00")
        #expect(SubtitleLearningPolicyLibrary.learningBatchReady)
        #expect(SubtitleLearningPolicyLibrary.isReleaseEligible)
    }

    @Test func completedCandidateMetadataMatchesActiveRuntimeWithoutAutoReplace() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "01.02.00")
        #expect(SubtitleLearningPolicyLibrary.sourceSHA256 ==
            "7aaf2f4d25d48135e0d5569ac4a4e9f76c74a07ad4ff98de3a01adeea2846c55")
        #expect(SubtitleLearningPolicyCandidate.candidateVersion == "01.02.00")
        #expect(SubtitleLearningPolicyCandidate.candidateAvailable)
        #expect(SubtitleLearningPolicyCandidate.candidateCanonicalSHA256 == SubtitleLearningPolicyLibrary.sourceSHA256)
        #expect(SubtitleLearningPolicyCandidate.isMetadataValid)
        #expect(SubtitleLearningPolicyCandidate.completedMediaCount == 52)
        #expect(SubtitleLearningPolicyCandidate.totalTargetMediaCount == 52)
        #expect(SubtitleLearningPolicyCandidate.pendingMediaCount == 0)
        #expect(SubtitleLearningPolicyCandidate.progressFraction == 1.0)
        #expect(SubtitleLearningPolicyCandidate.learningBatchReady)
        #expect(SubtitleLearningPolicyCandidate.releaseEligible)
        #expect(SubtitleLearningPolicyCandidate.runtimeAutoReplace == false)
        #expect(SubtitleLearningPolicyCandidate.mayReplaceActiveRuntime == false)
        #expect(SubtitleLearningPolicyCandidate.timingPriorityOrder.first == "cut_exact")
        #expect(SubtitleLearningPolicyCandidate.immutableCutAlignedEdges)
        #expect(SubtitleLearningPolicyCandidate.gapBridgeMustNotCrossCut)
    }

    @Test func bundledRegistryHashAndKoreanRoutingMatchCanonicalSnapshot() throws {
        let bundle = try LanguagePolicyBundle.bundled()

        #expect(bundle.manifest.policyVersion == "01.02.00")
        #expect(bundle.manifest.bundleSHA256 ==
            "7aaf2f4d25d48135e0d5569ac4a4e9f76c74a07ad4ff98de3a01adeea2846c55")
        #expect(bundle.manifest.files.count == 5)
        for alias in ["ko", "ko-KR", "kor", "korean"] {
            let policy = bundle.resolve(languageTag: alias)
            #expect(policy.resolvedLanguage == "kor")
            #expect(policy.loraPolicyID == "kor_lora")
            #expect(policy.dlPolicyID == "kor_dl")
            #expect(policy.profileID == "kor_lora+kor_dl")
            #expect(policy.languageSpecificLoRAEnabled)
            #expect(policy.languageSpecificDLEnabled)
            #expect(policy.loraLearningBatchReady)
            #expect(policy.dlLearningBatchReady)
            #expect(policy.loraReleaseEligible)
            #expect(policy.dlReleaseEligible)
            let timing = try #require(policy.dlTiming)
            #expect(timing.hardMaxDurationMinSec == 2.8)
            #expect(timing.hardMaxDurationSec == 3.2)
            #expect(timing.minDurationSec == 0.3)
            #expect(timing.maxCPS == 10.0)
            #expect(timing.wordGapBreakSec == 0.65)
            #expect(timing.isStructurallyValid)
            #expect(Set(policy.dlAllowedAdjustments) == Set([
                "subtitle_start", "subtitle_end", "subtitle_spacing"
            ]))
            #expect(policy.timingPriority.order.first == "cut_exact")
            #expect(policy.timingPriority.immutableCutAlignedEdges)
            #expect(policy.timingPriority.gapBridgeMustNotCrossCut)
        }
    }

    @Test func unknownLanguagesFailClosedToGenericWithoutKoreanLexicon() throws {
        let bundle = try LanguagePolicyBundle.bundled()

        for language in ["en-US", "ja-JP", "xx-ZZ", ""] {
            let policy = bundle.resolve(languageTag: language)
            #expect(policy.resolvedLanguage == "generic")
            #expect(policy.profileID == "generic_policy")
            #expect(policy.loraPolicyID == nil)
            #expect(policy.dlPolicyID == nil)
            #expect(policy.boundaryLexicon == nil)
            #expect(policy.languageSpecificLoRAEnabled == false)
            #expect(policy.languageSpecificDLEnabled == false)
            #expect(policy.loraLearningBatchReady == false)
            #expect(policy.dlLearningBatchReady == false)
            #expect(policy.loraReleaseEligible == false)
            #expect(policy.dlReleaseEligible == false)
            let timing = try #require(policy.dlTiming)
            #expect(timing.maxCPS == 10.0)
            #expect(timing.isStructurallyValid)
            #expect(policy.dlAllowedAdjustments.isEmpty)
            #expect(policy.packaging.targetCompactCharsMin == 24)
            #expect(policy.packaging.targetCompactCharsMax == 30)
            #expect(policy.packaging.hardMaxCompactChars == 39)
            #expect(policy.lineBreak.naturalBreakMinCompactChars == 14)
            #expect(policy.packaging.orphanLineMaxChars == 6)
        }
    }

    @Test func loraAndDLArtifactsResolveAndFailClosedIndependently() throws {
        let bundled = try LanguagePolicyBundle.bundled()

        let loraOnly = bundle(
            basedOn: bundled,
            pair: LanguagePolicyProfilePair(loraPolicyID: "kor_lora", dlPolicyID: nil)
        ).resolve(languageTag: "ko-KR")
        #expect(loraOnly.loraPolicyID == "kor_lora")
        #expect(loraOnly.dlPolicyID == nil)
        #expect(loraOnly.loraReleaseEligible)
        #expect(!loraOnly.dlReleaseEligible)
        #expect(loraOnly.boundaryLexicon != nil)
        #expect(loraOnly.dlTiming?.maxCPS == bundled.generic.timing.maxCPS)

        let dlOnly = bundle(
            basedOn: bundled,
            pair: LanguagePolicyProfilePair(loraPolicyID: nil, dlPolicyID: "kor_dl")
        ).resolve(languageTag: "ko-KR")
        #expect(dlOnly.loraPolicyID == nil)
        #expect(dlOnly.dlPolicyID == "kor_dl")
        #expect(!dlOnly.loraReleaseEligible)
        #expect(dlOnly.dlReleaseEligible)
        #expect(dlOnly.boundaryLexicon == nil)
        #expect(dlOnly.dlTiming != nil)

        let eligibleLoRA = try #require(bundled.loraProfiles["kor_lora"])
        let ineligibleLoRA = LanguageLoRAPolicy(
            schema: eligibleLoRA.schema,
            policyVersion: eligibleLoRA.policyVersion,
            profileID: eligibleLoRA.profileID,
            language: eligibleLoRA.language,
            learningBatchReady: eligibleLoRA.learningBatchReady,
            releaseEligible: false,
            packaging: eligibleLoRA.packaging,
            lineBreak: eligibleLoRA.lineBreak,
            split: eligibleLoRA.split,
            merge: eligibleLoRA.merge,
            boundaryLexicon: eligibleLoRA.boundaryLexicon,
            benchmark: eligibleLoRA.benchmark
        )
        var loraProfiles = bundled.loraProfiles
        loraProfiles["kor_lora"] = ineligibleLoRA
        let mixed = bundle(
            basedOn: bundled,
            pair: LanguagePolicyProfilePair(
                loraPolicyID: "kor_lora",
                dlPolicyID: "kor_dl"
            ),
            loraProfiles: loraProfiles
        ).resolve(languageTag: "ko-KR")
        #expect(!mixed.loraReleaseEligible)
        #expect(mixed.dlReleaseEligible)
    }

    @Test func koreanBoundaryLexiconRetainsEvidenceMetrics() throws {
        let korean = try LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR")
        let lexicon = try #require(korean.boundaryLexicon)
        let preferred = try #require(lexicon.preferredAfter.first { $0.value == "자막" })
        let avoided = try #require(lexicon.avoidAfter.first { $0.value == "할" })
        let context = try #require(lexicon.preferredContext.first { $0.value == "네 맞습니다" })

        #expect(preferred.match == "suffix")
        #expect(preferred.boundaryCount == 35)
        #expect(preferred.occurrenceCount == 35)
        #expect(preferred.mediaCount == 35)
        #expect(preferred.boundaryRate == 1.0)
        #expect(avoided.match == "exact")
        #expect(avoided.boundaryRate == 0.0)
        #expect(context.match == "last_two_eojeol")
        #expect(context.boundaryRate == 1.0)
    }

    @Test func symbolPolicyRemovesOnlyOneTerminalASCIIPeriodPerLine() {
        let input = "버전 1.2.3에서 3.14입니다.\nmail@example.com.\n말줄임...\n전각。\n끝.  "
        #expect(LanguageSubtitleSymbolPolicy.stripSentenceFinalASCIIPeriods(input) ==
            "버전 1.2.3에서 3.14입니다\nmail@example.com\n말줄임...\n전각。\n끝  ")
    }

    private func bundle(
        basedOn base: LanguagePolicyBundle,
        pair: LanguagePolicyProfilePair,
        loraProfiles: [String: LanguageLoRAPolicy]? = nil
    ) -> LanguagePolicyBundle {
        let registry = LanguagePolicyRegistry(
            schema: base.registry.schema,
            policyVersion: base.registry.policyVersion,
            defaultPolicyID: base.registry.defaultPolicyID,
            symbolPolicyID: base.registry.symbolPolicyID,
            languageAliases: base.registry.languageAliases,
            languageProfiles: ["kor": pair],
            profileFiles: base.registry.profileFiles
        )
        return LanguagePolicyBundle(
            manifest: base.manifest,
            registry: registry,
            generic: base.generic,
            symbol: base.symbol,
            loraProfiles: loraProfiles ?? base.loraProfiles,
            dlProfiles: base.dlProfiles
        )
    }
}
