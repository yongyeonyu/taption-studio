import Foundation

/// A failed ANE plan for this exact encoder can be retried without changing weights,
/// prompts, decoding or background GPU policy. Never retry arbitrary model failures.
public enum WhisperEncoderRecovery {
    public static func shouldRetry(_ folder: URL, error: Error) -> Bool {
        guard folder.lastPathComponent == "openai_whisper-large-v3-v20240930_626MB",
              !(error is CancellationError) else { return false }
        var cause: NSError? = error as NSError
        var encoder = false
        var plan = false
        for _ in 0..<6 {
            guard let current = cause else { break }
            let detail = (current.localizedDescription + " " + current.userInfo.description).lowercased()
            encoder = encoder || detail.contains("audioencoder")
            plan = plan || detail.contains("aneccompile failed") ||
                (current.code == -14 && current.domain.lowercased().contains("coreml"))
            cause = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return encoder && plan
    }
}
