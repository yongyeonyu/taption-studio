import TaptionSpeechPolicy

// Keep the app-facing names stable while microphone capture, Apple Speech, and
// UI publication stay in this target. The deterministic policy itself is owned
// by the UI-free TaptionSpeechPolicy package.
typealias VoiceInputRecordingQuality = TaptionSpeechPolicy.VoiceInputRecordingQuality
typealias VoiceInputRecordingQualityPolicy = TaptionSpeechPolicy.VoiceInputRecordingQualityPolicy
typealias VoiceInputRecordingQualityMonitor = TaptionSpeechPolicy.VoiceInputRecordingQualityMonitor
