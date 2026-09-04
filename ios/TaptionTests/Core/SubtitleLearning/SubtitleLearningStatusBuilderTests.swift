import Foundation
import TaptionSubtitleLearningKit
import Testing
@testable import Taption

struct SubtitleLearningStatusBuilderTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("sls-\(UUID().uuidString)", isDirectory: true)
    }
    private func caps(_ n: Int, _ chars: Int, _ dur: Double) -> [TimedText] {
        (0..<n).map { i in
            TimedText(text: String(repeating: "가", count: chars), start: Double(i) * dur, end: Double(i) * dur + dur)
        }
    }

    @Test func freshLanguageResolvesToBuiltin() {
        let store = CustomSubtitlePolicyStore(directory: tempDir())
        let status = SubtitleLearningStatusBuilder.status(
            language: "KOR", store: store, builtinLoraPresent: true, builtinDLPresent: true
        )
        #expect(status.language == "kor")
        #expect(!status.customLoraTrained)
        #expect(!status.canDisableBuiltinLora)
        #expect(status.resolvedLora == .builtin(language: "kor", kind: .lora))
    }

    @Test func trainedValidatedCustomShowsActiveAndResolvesCustom() throws {
        let store = CustomSubtitlePolicyStore(directory: tempDir())
        try store.store(CustomPolicyTrainer.trainLora(from: caps(60, 18, 2.0), language: "kor")!)
        let status = SubtitleLearningStatusBuilder.status(
            language: "kor", store: store, builtinLoraPresent: true, builtinDLPresent: true
        )
        #expect(status.customLoraTrained)
        #expect(status.customLoraActive)
        #expect(status.canDisableBuiltinLora)
        #expect(status.customLoraCoverage >= 0.85)
        #expect(status.resolvedLora == .custom(language: "kor", kind: .lora))
        #expect(status.resolvedDL == .builtin(language: "kor", kind: .dl))
    }

    @Test func disabledBuiltinKeepsRecoveryToggleVisibleWithoutActiveCustom() throws {
        let store = CustomSubtitlePolicyStore(directory: tempDir())
        _ = try store.setUseBuiltin(false, language: "kor", kind: .lora)
        let status = SubtitleLearningStatusBuilder.status(
            language: "kor", store: store, builtinLoraPresent: true, builtinDLPresent: false
        )
        #expect(!status.useBuiltinLora)
        #expect(status.canDisableBuiltinLora)
        #expect(status.resolvedLora == .generic)
    }
}
