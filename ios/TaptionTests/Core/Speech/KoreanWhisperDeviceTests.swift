import CryptoKit
import Foundation
import XCTest
@testable import Taption

/// Explicit opt-in. Read only installed models and the known public Help audio.
final class KoreanWhisperDeviceTests: XCTestCase {
    func testLargeKorean() async throws { try await benchmark("626MB") }
    func testTurboKorean() async throws { try await benchmark("turbo_632MB") }

    private func benchmark(_ variant: String) async throws {
        let files = FileManager.default
        let audio = try files.url(for: .cachesDirectory, in: .userDomainMask,
                                  appropriateFor: nil, create: false)
            .appendingPathComponent("KOVER1218B/k.wav")
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TAPTION_KOREAN_BENCH"] == "1")
        let hash = SHA256.hash(data: try Data(contentsOf: audio))
            .map { String(format: "%02x", $0) }.joined()
        guard hash == "a2a7ed5711e7190e9c0849807a6650dac8d81d82d62ad29f64510e633ece44e7" else {
            return XCTFail("Expected the public Korean Help fixture")
        }
        let model = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                  appropriateFor: nil, create: false)
            .appendingPathComponent("WhisperModels/Menu/models/argmaxinc/whisperkit-coreml")
            .appendingPathComponent("openai_whisper-large-v3-v20240930_\(variant)")
        let runtime = WhisperKitRecognitionRuntime()
        for trial in 0..<4 {
            let start = ProcessInfo.processInfo.systemUptime
            let result = try await runtime.transcribeSmallModelAudio(
                audioURL: audio, modelFolder: model, localeIdentifier: "ko-KR", sourceLabel: variant
            )
            let seconds = ProcessInfo.processInfo.systemUptime - start
            let text = result.draftPackets.map(\.text).joined(separator: " ")
            XCTAssertFalse(text.isEmpty)
            let encoded = Data(text.utf8).base64EncodedString()
            print("KOREAN_BENCH \(variant) \(trial) \(seconds) \(encoded)")
        }
        await runtime.clearCachedModel(at: model)
    }
}
