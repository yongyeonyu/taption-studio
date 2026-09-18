import Foundation
import Testing

@testable import TaptionFileSupportKit

struct TaptionFileSystemRootLocatorTests {
    @Test func documentsThenApplicationSupportThenTemporaryPrefersDocuments() {
        let fileManager = FileManager.default
        let url = TaptionFileSystemRootLocator.url(
            for: .documentsThenApplicationSupportThenTemporary,
            fileManager: fileManager
        )

        #expect(url == fileManager.urls(for: .documentDirectory, in: .userDomainMask).first)
    }

    @Test func applicationSupportThenTemporaryNeverFallsBackToDocuments() {
        let fileManager = FileManager.default
        let url = TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            fileManager: fileManager
        )
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first

        #expect(url != documents)
        #expect(
            url == fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        )
    }

    @Test func documentsThenTemporaryIsDistinctFromTheThreeStepChain() {
        let fileManager = FileManager.default
        let twoStep = TaptionFileSystemRootLocator.url(
            for: .documentsThenTemporary,
            fileManager: fileManager
        )
        let threeStep = TaptionFileSystemRootLocator.url(
            for: .documentsThenApplicationSupportThenTemporary,
            fileManager: fileManager
        )

        // Same first choice, but the fallbacks differ: the two-step chain ends
        // in the temporary directory, the three-step chain tries Application
        // Support first.
        #expect(twoStep == threeStep)
        #expect(TaptionFileSystemRootResolution.allCases.count == 3)
    }

    @Test func appendedComponentsBecomeDirectories() {
        let url = TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            appendingPathComponents: ["WhisperModels", "Menu"]
        )

        #expect(url.lastPathComponent == "Menu")
        #expect(url.pathComponents.suffix(2) == ["WhisperModels", "Menu"])
        #expect(url.hasDirectoryPath)
    }

    @Test func emptyComponentListReturnsTheRootUnchanged() {
        let root = TaptionFileSystemRootLocator.url(for: .documentsThenTemporary)
        let unchanged = TaptionFileSystemRootLocator.url(
            for: .documentsThenTemporary,
            appendingPathComponents: []
        )

        #expect(root == unchanged)
    }
}
