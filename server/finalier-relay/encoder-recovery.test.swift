import Foundation
@main enum EncoderRecoveryTest {
    static func main() {
        let folder = URL(fileURLWithPath: "/fixture/openai_whisper-large-v3-v20240930_626MB")
        let cause = NSError(domain: "com.apple.CoreML", code: -14)
        let error = NSError(domain: "fixture", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "AudioEncoder.mlmodelc", NSUnderlyingErrorKey: cause])
        precondition(WhisperEncoderRecovery.shouldRetry(folder, error: error))
        precondition(!WhisperEncoderRecovery.shouldRetry(folder, error: cause))
        precondition(!WhisperEncoderRecovery.shouldRetry(folder, error: CancellationError()))
        precondition(!WhisperEncoderRecovery.shouldRetry(folder.appendingPathComponent("turbo"), error: error))
        print("Encoder recovery OK")
    }
}
