import Foundation
import Testing
@testable import Taption

struct ProjectPhotoLibraryIdentifierPolicyTests {
    @Test func normalizesEncodedAndPhotosURLIdentifierForms() throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = try #require(
            identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )

        #expect(ProjectPhotoLibraryIdentifierPolicy.normalizedIdentifier(encodedIdentifier) == identifier)
        #expect(ProjectPhotoLibraryIdentifierPolicy.identifiersMatch("ph://\(encodedIdentifier)", identifier))
        #expect(!ProjectPhotoLibraryIdentifierPolicy.identifiersMatch(nil, identifier))
    }

    @Test func parsesPhotosURLWithoutTreatingPathSeparatorAsIdentifierContent() throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = try #require(
            identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let url = try #require(URL(string: "ph:///\(encodedIdentifier)"))

        #expect(ProjectPhotoLibraryIdentifierPolicy.identifier(from: url) == identifier)
    }

    @Test func collapsesRepeatedCutSuffixesWhilePreservingExtension() {
        #expect(
            ProjectPhotoLibraryIdentifierPolicy.runtimeSplitRootIdentity(
                for: "clip_12_cut_1_cut_27.mov"
            ) == "clip_12.mov"
        )
        #expect(
            ProjectPhotoLibraryIdentifierPolicy.projectLocalIdentifierRoot(
                for: "clip_12_cut_1_cut_27.mov"
            ) == "clip_12.mov"
        )
        #expect(ProjectPhotoLibraryIdentifierPolicy.projectLocalIdentifierRoot(for: "asset.mov") == nil)
    }
}
