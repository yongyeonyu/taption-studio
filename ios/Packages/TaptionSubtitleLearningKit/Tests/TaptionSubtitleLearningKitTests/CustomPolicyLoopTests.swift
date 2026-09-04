import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct CustomPolicyLoopTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cp-\(UUID().uuidString)", isDirectory: true)
    }
    private func caps(_ n: Int, _ chars: Int, _ dur: Double) -> [TimedText] {
        (0..<n).map { i in
            TimedText(text: String(repeating: "가", count: chars), start: Double(i) * dur, end: Double(i) * dur + dur)
        }
    }

    @Test func consistentUserTrainsValidatedActiveCustom() {
        let bundle = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "KOR")
        #expect(bundle != nil)
        #expect(bundle?.validated == true)
        #expect(bundle?.isActive == true)
        #expect(bundle?.language == "kor")
        #expect(bundle?.packaging?.targetCompactCharsMin == 18)
    }

    @Test func tooFewSamplesTrainsNothing() {
        #expect(CustomPolicyTrainer.trainLora(from: caps(5, 18, 2.0), language: "kor") == nil)
    }

    @Test func lastEojeolHandlesSpaceAndSpacelessText() {
        #expect(SplitMergeLearner.lastEojeol("밤이 고요하다") == "고요하다")
        #expect(SplitMergeLearner.lastEojeol("hello world!") == "world")
        #expect(SplitMergeLearner.lastEojeol("고요") == "고요")
        #expect(SplitMergeLearner.lastEojeol("   ") == nil)
    }

    @Test func unvalidatedCustomIsNotActive() {
        var targets = caps(48, 12, 2.0)
        for i in targets.indices where i % 5 == 4 {
            targets[i] = TimedText(text: String(repeating: "가", count: 45), start: targets[i].start, end: targets[i].end)
        }
        let bundle = CustomPolicyTrainer.trainLora(from: targets, language: "kor")
        #expect(bundle?.validated == false)
        #expect(bundle?.isActive == false)
    }

    @Test func missingOrStalePythonSwiftParityReceiptIsNotActive() {
        var bundle = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!
        #expect(bundle.isActive == true)

        bundle.pythonSwiftParityContract = nil
        #expect(bundle.isActive == false)

        bundle.pythonSwiftParityContract = "taption.subtitle_learning_parity.v0:stale"
        #expect(bundle.isActive == false)

        bundle.pythonSwiftParityContract = SubtitleLearningParityContract.current
        #expect(bundle.isActive == true)
    }

    @Test func missingPayloadAndDLPlaceholderStayInactive() {
        let lora = CustomSubtitlePolicyBundle(
            language: "kor", kind: .lora, validated: true,
            coverage: 1, sampleCount: 40
        )
        #expect(!lora.isActive)

        var dl = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!
        dl.kind = .dl
        #expect(!dl.isActive)
    }

    @Test func validatedCustomDLTimingRoundTripsAndActivates() throws {
        let timing = FittedDLTimingPolicy(
            hardMaxDurationMinSec: 2.8,
            hardMaxDurationSec: 3.2,
            minDurationSec: 0.3,
            maxCPS: 8,
            wordGapBreakSec: 0.65,
            sampleCount: 40
        )
        let bundle = CustomSubtitlePolicyBundle(
            language: "kor",
            kind: .dl,
            timing: timing,
            validated: true,
            coverage: 1,
            sampleCount: 40
        )
        #expect(bundle.isActive)

        let store = CustomSubtitlePolicyStore(directory: tempDir())
        try store.store(bundle)
        #expect(store.load(language: "kor").dl == bundle)
        #expect(
            store.availability(
                language: "kor",
                builtinLoraPresent: true,
                builtinDLPresent: true
            ).hasCustomDL
        )
    }

    @Test func invalidLanguageCannotEscapeCustomDirectory() throws {
        let dir = tempDir()
        let store = CustomSubtitlePolicyStore(directory: dir)
        var bundle = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!
        bundle.language = "../escape"
        #expect(throws: CustomSubtitlePolicyStoreError.self) {
            try store.store(bundle)
        }
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("escape.json").path))
    }

    @Test func mismatchedLanguageAndKindSetFailsSchemaValidation() {
        let bundle = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!
        let wrongLanguage = CustomLanguagePolicySet(language: "eng", lora: bundle)
        #expect(!wrongLanguage.isSchemaValid)

        var wrongKindBundle = bundle
        wrongKindBundle.kind = .dl
        let wrongKind = CustomLanguagePolicySet(language: "kor", lora: wrongKindBundle)
        #expect(!wrongKind.isSchemaValid)
    }

    @Test func invalidNumericPayloadStaysInactive() {
        let policy = FittedPackagingPolicy(
            targetCompactCharsMin: 20, targetCompactCharsMax: 10,
            hardMaxCompactChars: 5, minDurationSec: 1,
            hardMaxDurationSec: 0.5, maxCPS: .nan, maxDisplayLines: 0,
            orphanLineMaxChars: -1, wordGapBreakSec: -1, sampleCount: 40
        )
        let bundle = CustomSubtitlePolicyBundle(
            language: "kor", kind: .lora, packaging: policy,
            validated: true, coverage: 1, sampleCount: 40
        )
        #expect(!bundle.isActive)
    }

    @Test func storeRoundTripsAndBuildsAvailability() throws {
        let store = CustomSubtitlePolicyStore(directory: tempDir())
        let bundle = CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!
        try store.store(bundle)
        // A validated+enabled custom lora is present; no custom dl.
        let a = store.availability(language: "kor", builtinLoraPresent: true, builtinDLPresent: true)
        #expect(a.hasCustomLora == true)
        #expect(a.hasCustomDL == false)
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .custom(language: "kor", kind: .lora))
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .builtin(language: "kor", kind: .dl))
    }

    @Test func disablingCustomFallsBackToBuiltin() throws {
        let store = CustomSubtitlePolicyStore(directory: tempDir())
        try store.store(CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!)
        _ = try store.setEnabled(false, language: "kor", kind: .lora)
        let a = store.availability(language: "kor", builtinLoraPresent: true, builtinDLPresent: false)
        #expect(a.hasCustomLora == false)
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .builtin(language: "kor", kind: .lora))
    }

    @Test func perKindBuiltinDisablePersists() throws {
        let dir = tempDir()
        let store = CustomSubtitlePolicyStore(directory: dir)
        _ = try store.setUseBuiltin(false, language: "kor", kind: .dl)
        // Reload from a fresh store: the toggle persisted.
        let a = CustomSubtitlePolicyStore(directory: dir)
            .availability(language: "kor", builtinLoraPresent: true, builtinDLPresent: true)
        #expect(a.useBuiltinDL == false)
        #expect(LanguagePolicyResolver.resolve(.dl, availability: a) == .generic)
        #expect(LanguagePolicyResolver.resolve(.lora, availability: a) == .builtin(language: "kor", kind: .lora))
    }
}
