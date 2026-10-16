import Foundation

enum PrivacyPermissionCopy {
    nonisolated static let speechRecognitionUsageDescription = "FINALiER uses Apple Speech to turn selected audio into editable subtitle text."
    nonisolated static let microphoneUsageDescription = "FINALiER uses the microphone only when you choose voice input, live dictation, or script recording."
    nonisolated static let photoLibraryUsageDescription = "FINALiER lets you choose and play videos from your Photos library for subtitle editing, and save exported videos back to it."
    nonisolated static let photoLibraryAddUsageDescription = "FINALiER saves exported videos and subtitle files to your Photos library when you choose Save to Photos."

    nonisolated static let speechReviewNote = "Apple Speech auto-caption requests Speech Recognition permission only when the user starts an auto-caption or speech-to-text flow."
    nonisolated static let microphoneReviewNote = "Microphone permission is requested only for user-initiated voice input or live dictation, not for opening existing video files."
    nonisolated static let photoLibraryReviewNote = "Photos access is user-initiated from Open Video, limited to the selected video, and not used to copy the video into app storage."

    nonisolated static let speechPrivacyDisclosure = "When Apple Speech is enabled, selected speech audio may be processed by Apple speech recognition services unless an on-device recognition path is available and selected."
    nonisolated static let photoLibraryPrivacyDisclosure = "Open Video uses the system Photos picker and plays the selected video through PhotoKit without copying it into app storage."
    nonisolated static let noCurrentPermissionUseDisclosure = "The current editor build requests Speech Recognition and Microphone permission only after the user starts live voice input for a selected placeholder segment."
}
