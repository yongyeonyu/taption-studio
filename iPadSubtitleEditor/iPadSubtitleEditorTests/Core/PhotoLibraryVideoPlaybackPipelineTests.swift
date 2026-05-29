import Testing
@testable import iPadSubtitleEditor

struct PhotoLibraryVideoPlaybackPipelineTests {
    @Test func missingIdentifierFailsBeforePhotoLibraryLookup() async {
        await expectMissingIdentifier(nil)
        await expectMissingIdentifier("")
    }

    private func expectMissingIdentifier(_ localIdentifier: String?) async {
        do {
            _ = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            Issue.record("Expected missing Photos identifier to fail before playback pipeline load.")
        } catch let error as PhotoLibraryVideoPlaybackPipelineError {
            #expect(error == .missingIdentifier)
            #expect(error.localizedDescription == "Photos video identifier is unavailable.")
        } catch {
            Issue.record("Unexpected error: \(error.localizedDescription)")
        }
    }
}
