import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Testing
@testable import Taption

@Suite
struct BatchCaptionQueueSubtitleRegenerationTests {
    @Test func generationKeepsOldReceiptsAndRejectsStaleOrDuplicateInputs() throws {
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("original"), displayName: "Clip.mov")
        item.phase = .completed; item.hasProjectSnapshot = true; item.subtitleCount = 2
        item.completedStages = [.vad, .autoCaption]
        let proof = BatchCaptionQueueFileProof(byteCount: 10, sha256: "saved")
        item.srtDelivered = true; item.srtProof = proof
        item.artifactRevisionID = UUID()
        job.items = [item]
        let input = BatchCaptionQueueSubtitleRegenerationInput(jobID: job.id, original: item,
            project: URL(fileURLWithPath: "/owned/snapshot/project.fcpxml"), proofs: ["project.fcpxml": proof])
        let result = try job.regeneratingSubtitles(from: [input])
        #expect(job.items[0] == item)
        #expect(result.items[0].phase == .ready && result.items[0].completedStages.isEmpty)
        #expect(result.items[0].replaceableSRTProof == proof && result.items[0].srtProof == nil)
        #expect(result.items[0].artifactRevisionID != item.artifactRevisionID)
        #expect(result.items[0].reanalysisProject?.url == input.project)
        #expect(throws: (any Error).self) { try job.regeneratingSubtitles(from: [input, input]) }
        job.items[0].subtitleCount = 3
        #expect(throws: (any Error).self) { try job.regeneratingSubtitles(from: [input]) }
    }

    @Test func knownSilenceSkipsChoiceButLegacyAndEditedCaptionsOfferIt() {
        var item = BatchCaptionQueueItem(source: .photos("original"), displayName: "Clip.mov")
        #expect(!item.offersExistingCaptions)
        item.phase = .completed; item.hasProjectSnapshot = true
        #expect(item.offersExistingCaptions)
        item.subtitleCount = 0; item.completedStages = [.autoCaption]
        #expect(!item.offersExistingCaptions)
        item.hasUserEdits = true
        #expect(item.offersExistingCaptions)
        item.phase = .ready
        #expect(!item.offersExistingCaptions)
    }
}
