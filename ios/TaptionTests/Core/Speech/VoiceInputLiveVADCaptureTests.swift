import AVFoundation
import Testing
@testable import Taption

struct VoiceInputLiveVADCaptureTests {
    #if targetEnvironment(simulator)
    @Test @MainActor func unsupportedCaptureDoesNotTakeOverPlaybackOnFailureOrRelease() async {
        var restorations = 0
        var failure: VoiceInputLiveVADFailure?
        weak var released: LiveVoiceInputLiveVADCapturer?
        do {
            let capturer = LiveVoiceInputLiveVADCapturer(restorePlaybackSession: { restorations += 1 })
            released = capturer
            capturer.start(localeIdentifier: nil, microphoneGainDecibels: 0) { event in
                if case let .failed(reason) = event { failure = reason }
            }
            capturer.cancel()
            #expect(failure == .notSupportedInSimulator)
            #expect(restorations == 0)
        }
        #expect(released == nil)
        await Task { @MainActor in }.value
        #expect(restorations == 0)
    }
    #endif

    @Test func speechDecisionSegmenterCreatesSegmentAfterSpeechThenSilence() {
        var segmenter = VoiceInputSpeechDecisionSegmenter(
            minimumSpeechDuration: 0.18,
            silenceHoldDuration: 0.28,
            leadingPadding: 0.05,
            trailingPadding: 0.10
        )

        #expect(segmenter.consume(isSpeechDetected: true, bufferStartTime: 0.00, bufferEndTime: 0.10, detectorSource: "webrtc") == nil)
        #expect(segmenter.consume(isSpeechDetected: true, bufferStartTime: 0.10, bufferEndTime: 0.22, detectorSource: "webrtc") == nil)
        #expect(segmenter.consume(isSpeechDetected: false, bufferStartTime: 0.22, bufferEndTime: 0.40, detectorSource: "webrtc") == nil)

        let segment = segmenter.consume(
            isSpeechDetected: false,
            bufferStartTime: 0.58,
            bufferEndTime: 0.70,
            detectorSource: "webrtc"
        )

        #expect(segment?.detectorSource == "webrtc")
        #expect(segment?.startTime == 0.0)
        #expect(segment?.endTime == 0.32)
    }

    @Test func speechDecisionSegmenterDropsShortNoiseAndFinalizesActiveSpeech() {
        var segmenter = VoiceInputSpeechDecisionSegmenter(
            minimumSpeechDuration: 0.18,
            silenceHoldDuration: 0.24,
            leadingPadding: 0.04,
            trailingPadding: 0.08
        )

        #expect(segmenter.consume(isSpeechDetected: true, bufferStartTime: 0.00, bufferEndTime: 0.08, detectorSource: "webrtc") == nil)
        #expect(segmenter.consume(isSpeechDetected: false, bufferStartTime: 0.08, bufferEndTime: 0.40, detectorSource: "webrtc") == nil)

        #expect(segmenter.consume(isSpeechDetected: true, bufferStartTime: 0.50, bufferEndTime: 0.64, detectorSource: "webrtc") == nil)
        #expect(segmenter.consume(isSpeechDetected: true, bufferStartTime: 0.64, bufferEndTime: 0.82, detectorSource: "webrtc") == nil)

        let segment = segmenter.finalize(at: 0.90, detectorSource: "webrtc")

        #expect(segment?.startTime == 0.46)
        #expect(segment?.endTime == 0.98)
    }

    @Test func webRTCDetectorFallsBackTo48kForUnsupportedInputRate() {
        #expect(VoiceInputWebRTCVADBackend.preferredSampleRate(for: 44_100) == 48_000)
        #expect(VoiceInputWebRTCVADBackend.preferredSampleRate(for: 48_000) == 48_000)
        #expect(VoiceInputWebRTCVADBackend.preferredSampleRate(for: 16_000) == 16_000)
    }

    @Test func webRTCDetectorReturnsNoSpeechForSilenceFrame() throws {
        let detector = try VoiceInputWebRTCVADStream(sampleRate: 48_000)
        let silence = Array(repeating: Int16(0), count: detector.frameSampleCount)

        let segments = try detector.consume(samples: silence)
        let finalized = try detector.finalize(at: 0.02)

        #expect(segments.isEmpty)
        #expect(finalized.isEmpty)
    }

    @Test func audioTapSnapshotOwnsBytesAfterSourceBufferIsReused() throws {
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 48_000,
            channels: 1,
            interleaved: false
        ))
        let source = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        source.frameLength = 4
        let sourceChannel = try #require(source.floatChannelData?.pointee)
        sourceChannel[0] = 0.1
        sourceChannel[1] = 0.2
        sourceChannel[2] = 0.3
        sourceChannel[3] = 0.4

        let snapshot = try #require(VoiceInputAudioBufferSnapshot.copy(source))
        sourceChannel[0] = 0.9

        let snapshotChannel = try #require(snapshot.floatChannelData?.pointee)
        #expect(snapshot.frameLength == 4)
        #expect(snapshotChannel[0] == 0.1)
        #expect(snapshotChannel[3] == 0.4)
    }

    @Test func liveVADAssemblerMatchesChunksToOverlappingSegments() {
        let segments = [
            VoiceInputVADSegment(startTime: 0.2, endTime: 1.0, detectorSource: "energy"),
            VoiceInputVADSegment(startTime: 1.4, endTime: 2.4, detectorSource: "energy")
        ]
        let chunks = [
            AppleSpeechTranscriptionChunk(
                startTime: 0.25,
                endTime: 0.60,
                text: "First",
                backend: .sfSpeechRecognizerOnDevice,
                localeIdentifier: "en-US"
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 0.60,
                endTime: 0.95,
                text: "segment",
                backend: .sfSpeechRecognizerOnDevice,
                localeIdentifier: "en-US"
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 1.55,
                endTime: 1.90,
                text: "Second",
                backend: .sfSpeechRecognizerOnDevice,
                localeIdentifier: "en-US"
            )
        ]

        let transcriptions = VoiceInputLiveVADTranscriptionAssembler.transcriptions(
            segments: segments,
            chunks: chunks
        )

        #expect(transcriptions.count == 2)
        #expect(transcriptions[0].chunks.map(\.text) == ["First", "segment"])
        #expect(transcriptions[1].chunks.map(\.text) == ["Second"])
    }
}
