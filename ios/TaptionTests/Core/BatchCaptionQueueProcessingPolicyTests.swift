import AVFoundation
import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueProcessingPolicyTests {
    @Test func onlyConfirmedEmptyAudioOrSuccessfulVADCanSkipRecognition() {
        let empty = WaveformSpeechRegionLoadState.empty(requestID: UUID(), detectorLabel: "VAD")
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: true,
            completedStages: [], vadState: .idle) == .noAudioTrack)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [.vad], vadState: empty) == .emptyVAD)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [], vadState: empty) == nil)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [.vad], vadState: .idle) == nil)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [.vad], vadState: .idle, hasVerifiedEmptyVADCheckpoint: true) == .emptyVAD)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [], vadState: .idle, hasVerifiedEmptyVADCheckpoint: true) == nil)
        #expect(BatchCaptionQueueProcessingPolicy.noSpeechReason(hasNoAudioTrack: false,
            completedStages: [.vad], vadState: .loaded(requestID: UUID(), rangeCount: 1, detectorLabel: "VAD")) == nil)
    }

    @Test func realVideoWithoutAudioIsDistinguishedFromAnAudioTrack() async throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        #expect(try await BatchCaptionQueueProcessingPolicy.hasNoAudioTrack(in: AVURLAsset(url: fixture)))
        let withAudio = AVMutableComposition()
        #expect(withAudio.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) != nil)
        #expect(!(try await BatchCaptionQueueProcessingPolicy.hasNoAudioTrack(in: withAudio)))
    }

    @Test func unchangedNoSpeechCheckpointReuseNeverHidesAnActualCutResult() {
        var item = BatchCaptionQueueItem(source: .photos("fixture"), displayName: "fixture.mov")
        item.hasProjectSnapshot = true
        item.projectProofs = [:]
        item.subtitleCount = 0
        item.completedStages = [.autoCaption]
        #expect(!BatchCaptionQueueProcessingPolicy.canReuseUnchangedNoSpeechCheckpoint(item: item, stage: .cutAnalysis))
        item.noSpeechReason = .emptyVAD
        #expect(BatchCaptionQueueProcessingPolicy.canReuseUnchangedNoSpeechCheckpoint(item: item, stage: .cutAnalysis))
        #expect(!BatchCaptionQueueProcessingPolicy.canReuseUnchangedNoSpeechCheckpoint(item: item, stage: .vad))
        item.projectProofs = nil
        #expect(!BatchCaptionQueueProcessingPolicy.canReuseUnchangedNoSpeechCheckpoint(item: item, stage: .autoCaption))
    }
}
