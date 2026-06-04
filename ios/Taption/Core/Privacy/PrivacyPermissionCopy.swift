import Foundation

enum PrivacyPermissionCopy {
    static let speechRecognitionUsageDescription = "taption uses Apple Speech to turn selected audio into editable subtitle text."
    static let microphoneUsageDescription = "taption uses the microphone only when you choose voice input or live dictation for a subtitle segment."
    static let photoLibraryUsageDescription = "taption lets you choose and play a video from Photos for subtitle editing."

    static let speechReviewNote = "Apple Speech auto-caption requests Speech Recognition permission only when the user starts an auto-caption or speech-to-text flow."
    static let microphoneReviewNote = "Microphone permission is requested only for user-initiated voice input or live dictation, not for opening existing video files."
    static let photoLibraryReviewNote = "Photos access is user-initiated from Open Video, limited to the selected video, and not used to copy the video into app storage."

    static let speechPrivacyDisclosure = "When Apple Speech is enabled, selected speech audio may be processed by Apple speech recognition services unless an on-device recognition path is available and selected."
    static let photoLibraryPrivacyDisclosure = "Open Video uses the system Photos picker and plays the selected video through PhotoKit without copying it into app storage."
    static let noCurrentPermissionUseDisclosure = "The current editor build requests Speech Recognition and Microphone permission only after the user starts live voice input for a selected placeholder segment."
}
