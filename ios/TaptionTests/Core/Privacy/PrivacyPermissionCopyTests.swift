import Foundation
import Testing
@testable import Taption

struct PrivacyPermissionCopyTests {
    @Test func speechAndMicrophonePurposeStringsAreUserFacingAndSpecific() async throws {
        #expect(PrivacyPermissionCopy.speechRecognitionUsageDescription.contains("Apple Speech"))
        #expect(PrivacyPermissionCopy.speechRecognitionUsageDescription.contains("editable subtitle text"))
        #expect(PrivacyPermissionCopy.microphoneUsageDescription.contains("microphone"))
        #expect(PrivacyPermissionCopy.microphoneUsageDescription.contains("voice input"))
        #expect(PrivacyPermissionCopy.microphoneUsageDescription.contains("live dictation"))
        #expect(PrivacyPermissionCopy.microphoneUsageDescription.contains("script recording"))
        #expect(PrivacyPermissionCopy.photoLibraryUsageDescription.contains("Photos"))
        #expect(PrivacyPermissionCopy.photoLibraryUsageDescription.contains("subtitle editing"))
        #expect(PrivacyPermissionCopy.photoLibraryUsageDescription.contains("save exported videos"))
        #expect(PrivacyPermissionCopy.photoLibraryAddUsageDescription.contains("Save to Photos"))
    }

    /// `PrivacyPermissionCopy` is the source of the shipped purpose strings:
    /// `Info.plist` must carry exactly the same text, and the add-only Photos key
    /// must exist (a missing key can crash the add-only authorization request).
    @Test func infoPlistPurposeStringsEqualPrivacyPermissionCopy() async throws {
        let info = try #require(Bundle(for: ContentViewModel.self).infoDictionary)
        #expect(info["NSSpeechRecognitionUsageDescription"] as? String
            == PrivacyPermissionCopy.speechRecognitionUsageDescription)
        #expect(info["NSMicrophoneUsageDescription"] as? String
            == PrivacyPermissionCopy.microphoneUsageDescription)
        #expect(info["NSPhotoLibraryUsageDescription"] as? String
            == PrivacyPermissionCopy.photoLibraryUsageDescription)
        #expect(info["NSPhotoLibraryAddUsageDescription"] as? String
            == PrivacyPermissionCopy.photoLibraryAddUsageDescription)
    }

    @Test func permissionCopyAvoidsOverbroadOrMisleadingLanguage() async throws {
        let combined = [
            PrivacyPermissionCopy.speechRecognitionUsageDescription,
            PrivacyPermissionCopy.microphoneUsageDescription,
            PrivacyPermissionCopy.photoLibraryUsageDescription,
            PrivacyPermissionCopy.photoLibraryAddUsageDescription,
            PrivacyPermissionCopy.speechReviewNote,
            PrivacyPermissionCopy.microphoneReviewNote,
            PrivacyPermissionCopy.photoLibraryReviewNote
        ].joined(separator: " ")

        #expect(!combined.localizedCaseInsensitiveContains("always"))
        #expect(!combined.localizedCaseInsensitiveContains("background"))
        #expect(!combined.localizedCaseInsensitiveContains("tracking"))
        #expect(!combined.localizedCaseInsensitiveContains("advertising"))
        #expect(combined.contains("only when"))
    }

    @Test func reviewNotesSeparateExistingFilesFromLiveMicrophoneInput() async throws {
        #expect(PrivacyPermissionCopy.speechReviewNote.contains("only when the user starts"))
        #expect(PrivacyPermissionCopy.microphoneReviewNote.contains("not for opening existing video files"))
        #expect(PrivacyPermissionCopy.photoLibraryReviewNote.contains("Open Video"))
        #expect(PrivacyPermissionCopy.photoLibraryReviewNote.contains("selected video"))
        #expect(PrivacyPermissionCopy.photoLibraryReviewNote.contains("not used to copy"))
        #expect(PrivacyPermissionCopy.noCurrentPermissionUseDisclosure.contains("current editor build"))
        #expect(PrivacyPermissionCopy.noCurrentPermissionUseDisclosure.contains("requests Speech Recognition and Microphone permission only after"))
    }

    @Test func privacyDisclosureMentionsAppleProcessingAndOnDeviceOption() async throws {
        #expect(PrivacyPermissionCopy.speechPrivacyDisclosure.contains("Apple"))
        #expect(PrivacyPermissionCopy.speechPrivacyDisclosure.contains("on-device recognition"))
        #expect(PrivacyPermissionCopy.speechPrivacyDisclosure.contains("selected speech audio"))
        #expect(PrivacyPermissionCopy.photoLibraryPrivacyDisclosure.contains("system Photos picker"))
        #expect(PrivacyPermissionCopy.photoLibraryPrivacyDisclosure.contains("PhotoKit"))
        #expect(PrivacyPermissionCopy.photoLibraryPrivacyDisclosure.contains("without copying"))
    }
}
