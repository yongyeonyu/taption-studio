import Foundation
import TaptionSubtitleLearningKit
import Testing
import UIKit
@testable import Taption
import TaptionSubtitlePolicy

/// Owner (build 38): 끝말 잘림/어색, 맞춤법 틀림, 단어 이상 in the subtitle row
/// warning system.
///
/// Every rule is tested from both sides. A missed defect is a nuisance; a
/// warning triangle on a correct caption is a defect the user cannot turn off,
/// so the false-positive guards below carry the same weight as the positives
/// and are drawn from ordinary Korean and English caption text.
struct SubtitleLinguisticWarningPolicyTests {
    private typealias Policy = SubtitleLinguisticWarningPolicy

    private func evidence(_ text: String, next: String? = nil) -> [Policy.Evidence] {
        Policy.findings(text: text, nextText: next).map(\.evidence)
    }

    // MARK: - 끝말 잘림 / 어색

    @Test func captionEndingOnAStrayJamoIsAMidWordCut() {
        let findings = Policy.findings(text: "안녕하세ㅇ", nextText: "요 반갑습니다")
        #expect(findings.contains { $0.evidence == .midWordCut })
    }

    @Test func expressiveCompatibilityJamoIsNotAMidWordCut() {
        for text in ["ㅋㅋㅋ", "ㅠㅠ", "ㅎㅎ"] {
            let findings = Policy.findings(
                text: text,
                nextText: nil,
                rules: [.truncatedEnding]
            )
            #expect(findings.isEmpty, "false positive on \(text): \(findings)")
        }
    }

    @Test func captionEndingOnAHyphenatedFragmentIsAMidWordCut() {
        #expect(evidence("the impor-", next: "tant part is here").contains(.midWordCut))
    }

    @Test func captionEndingOnABareParticleIsAnAwkwardSplit() {
        let findings = Policy.findings(text: "그 사람의 이야기 를", nextText: "들었어요")
        #expect(findings.contains { $0.evidence == .hangingParticle && $0.sample == "를" })
    }

    @Test func nextCaptionOpeningOnABareParticleIsAnAwkwardSplit() {
        let findings = Policy.findings(text: "그 사람의 이야기", nextText: "를 들었어요")
        #expect(findings.contains { $0.evidence == .hangingParticle && $0.sample == "를" })
    }

    @Test func finishedSentenceIsNotBlamedForTheNextCaptionsOpening() {
        // The blame for a caption that opens on a bare particle belongs to the
        // row that was cut, and this row was not cut — it ended a sentence.
        #expect(evidence("그 사람의 이야기를 들었어요.", next: "를 들었어요").isEmpty)
    }

    @Test func standaloneSpeakerDashIsNotAMidWordCut() {
        #expect(evidence("Well - I think so", next: "- Me too").isEmpty)
    }

    @Test func naturalCaptionPairsAreNotFlaggedAsTruncated() {
        let pairs = [
            ("오늘 회의는 오후 세 시에 시작합니다.", "모두 참석해 주세요."),
            ("그 사람의 이야기를 들었어요", "정말 놀라웠습니다."),
            ("나는 어제 학교에 갔습니다", "친구를 만났어요"),
            ("이 사람은 정말 대단해요", "그렇죠?"),
            ("와 정말 대단하네요", "그러게요"),
            ("우리 팀은 이번 주에", "새 기능을 배포합니다"),
            ("자막을 편집하고", "타이밍을 맞춥니다"),
            ("영상이 준비되면 알려 드릴게요", "감사합니다"),
            ("This is a perfectly ordinary caption", "that continues on the next line."),
            ("Vitamin C is important", "for your health."),
            ("The committee agreed", "unanimously."),
            ("We shipped the update yesterday.", "Everything went fine."),
            ("Call me at 010-1234-5678", "tomorrow")
        ]
        for pair in pairs {
            let findings = Policy.findings(
                text: pair.0,
                nextText: pair.1,
                rules: [.truncatedEnding]
            )
            #expect(findings.isEmpty, "false positive on \"\(pair.0)\" -> \(findings)")
        }
    }

    // MARK: - 단어 이상

    @Test func jamoWeldedOntoASyllableIsABrokenSyllable() {
        let findings = Policy.findings(text: "안녕ㅎ세요 반갑습니다", nextText: nil)
        #expect(findings.contains { $0.evidence == .brokenSyllable && $0.sample == "안녕ㅎ세요" })
    }

    @Test func decomposedJamoThatCannotComposeIsABrokenSyllable() {
        // A conjoining choseong with no vowel of its own survives NFC
        // composition, so it is a genuinely orphaned letter rather than a
        // decomposed-but-valid string.
        #expect(evidence("\u{1100}녕하세요 여러분").contains(.brokenSyllable))
    }

    @Test func fourRepeatsOfOneCharacterInsideAWordIsAStutter() {
        #expect(evidence("반가워워워워 정말").contains(.repeatedCharacters))
        #expect(evidence("that was sooooo good").contains(.repeatedCharacters))
    }

    @Test func homoglyphScriptMixIsAnomalous() {
        // Cyrillic Р and а inside an otherwise Latin word.
        #expect(evidence("Раssword 입력하세요").contains(.mixedScript))
    }

    @Test func vowellessLatinRunIsNotAWord() {
        #expect(evidence("그건 sdfghk 입니다").contains(.nonwordRun))
    }

    @Test func replacementCharacterIsNotAWord() {
        #expect(evidence("encoding \u{FFFD}error here").contains(.nonwordRun))
    }

    @Test func naturalCaptionsAreNotFlaggedAsAnomalousWords() {
        let texts = [
            "ㅋㅋㅋ 진짜 웃겨요",
            "ㅠㅠ 너무 슬퍼요",
            "아아아아",
            "iOS를 업데이트했어요",
            "AI가 정말 좋아졌네요",
            "한자漢字 표기도 씁니다",
            "영상이 준비되면 알려 드릴게요",
            "회의는 3시에 시작하고 5시에 끝나요",
            "hmm, I am not sure about that",
            "brrr it is cold outside today",
            "Rhythms and strengths are tricky words",
            "NASA and the FBI confirmed it.",
            "It costs $19.99 — a bargain, really"
        ]
        for text in texts {
            let findings = Policy.findings(text: text, nextText: nil, rules: [.anomalousWord])
            #expect(findings.isEmpty, "false positive on \"\(text)\" -> \(findings)")
        }
    }

    // MARK: - 맞춤법

    @Test func koreanConfusableFormsAreFlagged() {
        let fixtures = [
            ("이거 정말 됬어요", "됬 → 됐"),
            ("그렇게 하면 되요", "되요 → 돼요"),
            ("제가 할께요", "할께 → 할게"),
            ("몇일 걸릴까요", "몇일 → 며칠"),
            ("오랫만에 만났어요", "오랫만 → 오랜만"),
            ("역활 분담이 필요합니다", "역활 → 역할")
        ]
        for fixture in fixtures {
            let findings = Policy.findings(
                text: fixture.0,
                nextText: nil,
                rules: [.spellingError]
            )
            #expect(
                findings.contains { $0.evidence == .koreanConfusable && $0.sample == fixture.1 },
                "missed \(fixture.1) in \"\(fixture.0)\""
            )
        }
    }

    @Test func correctSpellingIsNotFlagged() {
        let texts = [
            "이거 정말 됐어요",
            "그렇게 하면 돼요",
            "제가 할게요",
            "며칠 걸릴까요",
            "오랜만에 만났어요",
            "역할 분담이 필요합니다",
            "깨끗이 정리했습니다",
            "설거지를 끝냈습니다",
            "This caption has no Korean at all."
        ]
        for text in texts {
            let findings = Policy.findings(text: text, nextText: nil, rules: [.spellingError])
            #expect(findings.isEmpty, "false positive on \"\(text)\" -> \(findings)")
        }
    }

    @Test func dictionarySuspectsDropNamesAcronymsAndShortTokens() {
        let text = "Taption on iPhone with NASA and abc."
        #expect(Policy.dictionarySpellingSuspects(["NASA", "abc", "Kwon"], in: text).isEmpty)
    }

    @Test func dictionarySuspectsKeepOrdinaryMisspellings() {
        let text = "This is a corect sentense."
        #expect(
            Policy.dictionarySpellingSuspects(["corect", "sentense"], in: text)
                == ["corect", "sentense"]
        )
    }

    @Test func dictionarySuspectsKeepASentenceInitialMisspelling() {
        // Capitalization carries no proper-noun information at a sentence start.
        #expect(
            Policy.dictionarySpellingSuspects(["Recieve"], in: "Recieve the package today.")
                == ["Recieve"]
        )
    }

    // MARK: - Korean dictionary gate (pure, OS-independent)

    @Test func hangulDictionarySuspectSurvivesOnlyAsAWholeSyllableWord() {
        let text = "학꾜 갔슴니다 ㅋㅋ 가"
        #expect(
            Policy.dictionarySpellingSuspects(["학꾜", "갔슴니다", "ㅋㅋ", "가"], in: text)
                == ["학꾜", "갔슴니다"]
        )
    }

    @Test func hangulDictionarySuspectEndingInAParticleIsNotAVerdict() {
        // Rule 4: an unknown stem plus a valid particle is an inflected form.
        let text = "학꾜에서 학꾜를 학꾜 왔어요"
        #expect(Policy.dictionarySpellingSuspects(["학꾜에서", "학꾜를"], in: text).isEmpty)
        #expect(Policy.dictionarySpellingSuspects(["학꾜"], in: text) == ["학꾜"])
        // A word that *is* a particle never counts as a misspelling either.
        #expect(Policy.dictionarySpellingSuspects(["에서"], in: "에서 왔어요").isEmpty)
    }

    @Test func hangulDictionarySuspectMustBeAWholeEojeol() {
        // Rule 3: a checker range covering only part of an 어절 is ignored.
        #expect(Policy.dictionarySpellingSuspects(["갔슴"], in: "갔슴니다").isEmpty)
        #expect(Policy.dictionarySpellingSuspects(["갔슴니다"], in: "갔슴니다.") == ["갔슴니다"])
    }

    @Test func hangulDictionarySuspectDoesNotDuplicateAConfusable() {
        // Rule 5: `.koreanConfusable` already reports this on the same row.
        #expect(Policy.dictionarySpellingSuspects(["됬어요"], in: "됬어요").isEmpty)
    }

    @Test func hangulDictionarySuspectRespectsTheSyllableWindowAndScript() {
        let long = String(repeating: "가", count: 8)
        let text = "\(long) 가나다라마바사 학꾜1 학꾜abc"
        #expect(Policy.dictionarySpellingSuspects([long, "학꾜1", "학꾜abc"], in: text).isEmpty)
        #expect(Policy.dictionarySpellingSuspects(["가나다라마바사"], in: text) == ["가나다라마바사"])
    }

    @Test func hangulDictionarySuspectIsComposedBeforeGating() {
        // Conjoining jamo (NFD) in the checker's word and in the caption both
        // collapse to the same precomposed syllables.
        let decomposed = "학꾜".decomposedStringWithCanonicalMapping
        // `String ==` is canonically equivalent, so prove the fixture is NFD by
        // scalar count (2 syllables -> 5 conjoining jamo).
        #expect(decomposed.unicodeScalars.count == 5)
        #expect(Policy.dictionarySpellingSuspects([decomposed], in: decomposed).first?.unicodeScalars.count == 2)
        #expect(Policy.dictionarySpellingSuspects([decomposed], in: decomposed) == ["학꾜"])
        #expect(Policy.dictionarySpellingSuspects([decomposed], in: "학꾜") == ["학꾜"])
    }

    // MARK: - Rule isolation

    @Test func eachRuleOnlyProducesItsOwnFamily() {
        let text = "안녕ㅎ세요 됬어요"
        let next = "를 들었어요"
        #expect(Policy.findings(text: text, nextText: next, rules: []).isEmpty)
        for rule in Policy.Rule.allCases {
            let findings = Policy.findings(text: text, nextText: next, rules: [rule])
            #expect(!findings.isEmpty, "rule \(rule) produced nothing for the combined fixture")
            #expect(findings.allSatisfy { $0.rule == rule })
        }
    }

    @Test func aTrailingJamoIsReportedOnceAsATruncation() {
        // The same stray jamo must not also be reported as an anomalous word.
        let findings = Policy.findings(text: "안녕하세ㅇ", nextText: "요 반갑습니다")
        #expect(findings.count == 1)
        #expect(findings.first?.evidence == .midWordCut)
    }

    // MARK: - Document wiring

    private let packagingPolicy = FittedPackagingPolicy(
        targetCompactCharsMin: 16,
        targetCompactCharsMax: 20,
        hardMaxCompactChars: 240,
        minDurationSec: 0.1,
        hardMaxDurationSec: 30,
        maxCPS: 100,
        maxDisplayLines: 4,
        orphanLineMaxChars: 4,
        wordGapBreakSec: 0.65,
        sampleCount: 40
    )

    @Test func documentLintBlamesTheRowThatWasCut() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "그 사람의 이야기"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "를 들었어요")
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: packagingPolicy)
        #expect(report[segments[0].id]?.contains { $0.kind == .truncatedEnding } == true)
        #expect(report[segments[1].id]?.contains { $0.kind == .truncatedEnding } != true)
    }

    @Test func documentLintLooksPastAGapForTheNextCaption() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "그 사람의 이야기"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 3, end: 5, text: "를 들었어요")
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: packagingPolicy)
        #expect(report[segments[0].id]?.contains { $0.kind == .truncatedEnding } == true)
        #expect(report[segments[1].id] == nil)
    }

    @Test func documentLintCarriesTheEvidenceAndSampleOntoTheFinding() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "이거 정말 됬어요")
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: packagingPolicy)
        let finding = report[segments[0].id]?.first { $0.kind == .spellingError }
        #expect(finding?.evidence == .koreanConfusable)
        #expect(finding?.detail == "됬 → 됐")
    }

    @Test func documentLintLeavesNaturalCaptionsAlone() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "오늘 회의는 오후 세 시에 시작합니다."),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "모두 참석해 주세요."),
            SubtitleSegment(index: 3, start: 4, end: 6, text: "This is an ordinary English caption.")
        ]
        #expect(SubtitleLintEngine.lintDocument(segments, policy: packagingPolicy).isEmpty)
    }

    // MARK: - Reason text

    private func kind(for evidence: Policy.Evidence) -> SubtitleLintFinding.Kind {
        switch evidence.rule {
        case .truncatedEnding: return .truncatedEnding
        case .anomalousWord: return .anomalousWord
        case .spellingError: return .spellingError
        }
    }

    @Test func everyEvidenceHasItsOwnReasonCarryingTheSample() {
        for evidence in Policy.Evidence.allCases {
            let detail = SubtitleWarningDetailFactory.detail(
                for: SubtitleLintFinding(
                    kind: kind(for: evidence),
                    observed: 1,
                    limit: 0,
                    detail: "샘플단어",
                    evidence: evidence
                )
            )
            #expect(!detail.titleSource.isEmpty, "\(evidence) has no title template")
            #expect(!detail.detailSource.isEmpty, "\(evidence) has no reason template")
            #expect(
                !detail.detailSource.contains("샘플단어"),
                "\(evidence) baked the sample into the template instead of substituting it"
            )
            #expect(detail.englishText.contains("샘플단어"), "\(evidence) dropped the sample")
        }
    }

    @Test func reasonTextIsDistinctForEveryEvidence() {
        let sources = Policy.Evidence.allCases.map { evidence in
            SubtitleWarningDetailFactory.detail(
                for: SubtitleLintFinding(
                    kind: kind(for: evidence),
                    observed: 1,
                    limit: 0,
                    detail: "x",
                    evidence: evidence
                )
            ).detailSource
        }
        #expect(Set(sources).count == sources.count)
    }

    // MARK: - Capability and cost

    /// Capability is read from the OS, never pinned: Korean is absent from
    /// `UITextChecker.availableLanguages` up to iOS 26 and present from iOS 27.
    /// Both branches are legitimate on a simulator, so every assertion below
    /// is conditioned on the runtime answer rather than on an OS version.
    @Test func koreanDictionaryAvailabilityFollowsTheOS() async {
        let korean = await SpellCheckStage.hasDictionary(for: "kor")
        let description = await SpellCheckStage.availabilityDescription(for: "kor")
        let listed = await MainActor.run {
            UITextChecker.availableLanguages.contains { language in
                language.replacingOccurrences(of: "_", with: "-")
                    .split(separator: "-", maxSplits: 1).first.map(String.init)?
                    .caseInsensitiveCompare("ko") == .orderedSame
            }
        }
        #expect(korean == listed)
        #expect(description.hasPrefix("available:") == listed)
    }

    /// Unavailable dictionary: no spell warnings and no crash; the rule set is
    /// the whole 맞춤법 coverage. Available dictionary: a misspelled Hangul
    /// fixture is flagged exactly when the dictionary says so, and the policy
    /// gate never adds a word the dictionary did not flag.
    @Test func koreanDictionaryIsUsedExactlyWhenTheOSHasOne() async {
        let text = "학꾜에 갔슴니다"
        let korean = await SpellCheckStage.hasDictionary(for: "kor")
        let raw = await SpellCheckStage.suspectedWords(in: text, language: "kor")
        let batch = await SpellCheckStage.suspectedWords(inBatch: [text, "오늘 회의는 오후 세 시에 시작합니다."], language: "kor")
        let suspects = Policy.dictionarySpellingSuspects(raw, in: text)
        guard korean else {
            #expect(raw.isEmpty)
            #expect(batch == [[], []])
            #expect(suspects.isEmpty)
            return
        }
        #expect(batch.count == 2)
        #expect(Set(suspects).isSubset(of: Set(raw.map { $0.precomposedStringWithCanonicalMapping })))
        // `학꾜에` ends in a particle, so the gate drops it whatever the
        // dictionary said; `갔슴니다` is the discriminating fixture.
        #expect(!suspects.contains("학꾜에"))
        #expect(suspects.contains("갔슴니다") == raw.contains("갔슴니다"))
    }

    /// Precision guard with the real dictionary: ordinary correct Korean must
    /// not acquire a `.dictionary` warning once Korean becomes available.
    @Test func koreanDictionaryStaysQuietOnCorrectCaptions() async {
        guard await SpellCheckStage.hasDictionary(for: "kor") else { return }
        let texts = [
            "오늘 회의는 오후 세 시에 시작합니다.",
            "그 사람의 이야기를 들었어요",
            "자막 편집기는 경고 삼각형을 표시합니다",
            "제가 할게요",
            "며칠 걸릴까요",
            "오랜만에 만났어요",
            "깨끗이 정리했습니다",
            "설거지를 끝냈습니다"
        ]
        let scanned = await SpellCheckStage.suspectedWords(inBatch: texts, language: "kor")
        #expect(scanned.count == texts.count)
        for (offset, words) in scanned.enumerated() {
            let suspects = Policy.dictionarySpellingSuspects(words, in: texts[offset])
            #expect(suspects.isEmpty, "false positive on \"\(texts[offset])\": raw \(words) -> \(suspects)")
        }
    }

    @Test func englishDictionaryScanStillFindsOrdinaryMisspellings() async {
        let scanned = await SpellCheckStage.suspectedWords(
            inBatch: ["This is a corect sentense.", "This one is fine."],
            language: "eng"
        )
        #expect(scanned.count == 2)
        #expect(Policy.dictionarySpellingSuspects(scanned[0], in: "This is a corect sentense.")
            == ["corect", "sentense"])
        #expect(scanned[1].isEmpty)
    }

    /// The linguistic pass runs on every text change and on every import, so it
    /// has to stay linear. The bound is deliberately loose against machine
    /// noise; the measured debug cost of this input is ~0.1 s, and a quadratic
    /// regression would blow straight past 1.5 s.
    @Test func thousandRowDocumentStaysWithinItsCostBound() {
        let corpus = [
            "오늘 회의는 오후 세 시에 시작합니다.",
            "This is a perfectly ordinary caption line.",
            "그 사람의 이야기를 들었어요",
            "We measured the recognition latency across the batch.",
            "자막 편집기는 경고 삼각형을 표시합니다",
            "Nothing unusual is happening here at all."
        ]
        let segments = (0..<1000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index) * 2,
                end: Double(index) * 2 + 1.8,
                text: corpus[index % corpus.count]
            )
        }
        let started = Date()
        let report = SubtitleLintEngine.lintDocument(segments, policy: packagingPolicy)
        let elapsed = Date().timeIntervalSince(started)
        #expect(report.isEmpty)
        #expect(elapsed < 1.5, "1000-row linguistic lint took \(elapsed)s")
    }
}
