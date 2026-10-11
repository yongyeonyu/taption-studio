import Foundation
import Testing
import TaptionFileSupportKit
@testable import Taption

/// Guards the extraction of the hand-rolled directory scaffolding into
/// `TaptionFileSupportKit`.
///
/// Each call site had its own fallback order, and that order is observable: a
/// proof run that wrote into Application Support must not start writing into
/// Documents, because Documents is user-visible in the Files app. These tests
/// pin the order per call site so a future "simplification" cannot move data.
struct TaptionFileSupportMigrationTests {
    private static let fileManager = FileManager.default

    @Test func menuModelStorageUsesPrivateApplicationSupport() throws {
        let url = ContentViewModel.whisperMenuModelBaseURL(fileManager: Self.fileManager)
        let documents = try #require(
            Self.fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        )

        #expect(url.pathComponents.suffix(2) == ["WhisperModels", "Menu"])
        #expect(!url.path.hasPrefix(documents.path))
        #expect(url.path.hasPrefix(Self.fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].path))
    }

    @Test func legacyMenuModelStorageFindsOldDocuments() throws {
        let url = ContentViewModel.legacyWhisperMenuModelBaseURL(fileManager: Self.fileManager)
        let documents = try #require(
            Self.fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        )
        let applicationSupport = try #require(
            Self.fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        )

        #expect(url.pathComponents.suffix(2) == ["WhisperModels", "Menu"])
        #expect(url.path.hasPrefix(documents.path))
        #expect(!url.path.hasPrefix(applicationSupport.path))
    }

    @Test func diarizationModelsKeepTheirOwnRoot() {
        let url = SpeakerDiarizationEngineModelInstaller.baseURL(fileManager: Self.fileManager)

        #expect(url.lastPathComponent == "SpeakerDiarizationModels")
        #expect(url.hasDirectoryPath)
        #expect(url.path.hasPrefix(Self.fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].path))
    }

    @Test func threeDistinctResolutionsRemainAvailable() {
        #expect(TaptionFileSystemRootResolution.allCases.count == 3)
        #expect(
            TaptionFileSystemRootResolution.allCases.contains(
                .documentsThenApplicationSupportThenTemporary
            )
        )
    }

    @Test func materializerReportsFailureWithoutThrowing() {
        let fileURL = Self.fileManager.temporaryDirectory
            .appendingPathComponent("TaptionFileSupport-\(UUID().uuidString)", isDirectory: false)
        try? Data("x".utf8).write(to: fileURL)
        defer { try? Self.fileManager.removeItem(at: fileURL) }

        // A regular file sits at the path, so it is not a directory.
        #expect(TaptionDirectoryMaterializer.createDirectoryIfNeeded(at: fileURL) == false)
    }
}
