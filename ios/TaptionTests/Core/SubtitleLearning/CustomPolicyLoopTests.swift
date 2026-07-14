import Foundation
import Testing
@testable import Taption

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
