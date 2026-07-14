import Testing
@testable import TaptionSubtitlePolicy

@Suite struct SubtitleLearningPolicyLibraryTests {
    @Test func versionedSnapshotIsValidAndKeepsExactCutFirst() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "01.01.00")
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
        #expect(SubtitleLearningPolicyLibrary.helpVersionLabel == "LoRA Policy v01.01.00")
        #expect(SubtitleLearningPolicyLibrary.learningBatchReady)
        #expect(SubtitleLearningPolicyLibrary.isReleaseEligible)
    }

    @Test func candidateMetadataStaysSeparatedFromActiveRuntime() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "01.01.00")
        #expect(SubtitleLearningPolicyLibrary.sourceSHA256 ==
            "a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48")
        #expect(SubtitleLearningPolicyCandidate.candidateVersion == "01.02.00")
        #expect(SubtitleLearningPolicyCandidate.candidateAvailable == false)
        #expect(SubtitleLearningPolicyCandidate.candidateCanonicalSHA256 == nil)
        #expect(SubtitleLearningPolicyCandidate.isMetadataValid)
        #expect(SubtitleLearningPolicyCandidate.completedMediaCount == 8)
        #expect(SubtitleLearningPolicyCandidate.totalTargetMediaCount == 52)
        #expect(SubtitleLearningPolicyCandidate.pendingMediaCount == 44)
        #expect(SubtitleLearningPolicyCandidate.progressFraction > 0.153)
        #expect(SubtitleLearningPolicyCandidate.progressFraction < 0.155)
        #expect(SubtitleLearningPolicyCandidate.learningBatchReady == false)
        #expect(SubtitleLearningPolicyCandidate.releaseEligible == false)
        #expect(SubtitleLearningPolicyCandidate.runtimeAutoReplace == false)
        #expect(SubtitleLearningPolicyCandidate.mayReplaceActiveRuntime == false)
        #expect(SubtitleLearningPolicyCandidate.timingPriorityOrder.first == "cut_exact")
        #expect(SubtitleLearningPolicyCandidate.immutableCutAlignedEdges)
        #expect(SubtitleLearningPolicyCandidate.gapBridgeMustNotCrossCut)
    }

    @Test func bundledRegistryHashAndKoreanRoutingMatchCanonicalSnapshot() throws {
        let bundle = try LanguagePolicyBundle.bundled()

        #expect(bundle.manifest.policyVersion == "01.01.00")
        #expect(bundle.manifest.bundleSHA256 ==
            "a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48")
        #expect(bundle.manifest.files.count == 5)
        for alias in ["ko", "ko-KR", "kor", "korean"] {
            let policy = bundle.resolve(languageTag: alias)
            #expect(policy.resolvedLanguage == "kor")
            #expect(policy.loraPolicyID == "kor_lora")
            #expect(policy.dlPolicyID == "kor_dl")
            #expect(policy.profileID == "kor_lora+kor_dl")
            #expect(policy.languageSpecificLoRAEnabled)
            #expect(policy.languageSpecificDLEnabled)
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
            #expect(policy.packaging.targetCompactCharsMin == 24)
            #expect(policy.packaging.targetCompactCharsMax == 30)
            #expect(policy.packaging.hardMaxCompactChars == 39)
            #expect(policy.lineBreak.naturalBreakMinCompactChars == 14)
            #expect(policy.packaging.orphanLineMaxChars == 6)
        }
    }

    @Test func koreanBoundaryLexiconRetainsEvidenceMetrics() throws {
        let korean = try LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR")
        let lexicon = try #require(korean.boundaryLexicon)
        let preferred = try #require(lexicon.preferredAfter.first { $0.value == "고요" })
        let avoided = try #require(lexicon.avoidAfter.first { $0.value == "그리고" })
        let context = try #require(lexicon.preferredContext.first { $0.value == "네 맞습니다" })

        #expect(preferred.match == "suffix")
        #expect(preferred.boundaryCount == 99)
        #expect(preferred.occurrenceCount == 102)
        #expect(preferred.mediaCount == 8)
        #expect(preferred.boundaryRate == 0.971)
        #expect(avoided.match == "exact")
        #expect(avoided.boundaryRate == 0.006)
        #expect(context.match == "last_two_eojeol")
        #expect(context.boundaryRate == 1.0)
    }

    @Test func symbolPolicyRemovesOnlyOneTerminalASCIIPeriodPerLine() {
        let input = "버전 1.2.3에서 3.14입니다.\nmail@example.com.\n말줄임...\n전각。\n끝.  "
        #expect(LanguageSubtitleSymbolPolicy.stripSentenceFinalASCIIPeriods(input) ==
            "버전 1.2.3에서 3.14입니다\nmail@example.com\n말줄임...\n전각。\n끝  ")
    }
}
