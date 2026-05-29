import Foundation
import Testing
@testable import iPadSubtitleEditor

struct VoiceInputVADSegmentMapperTests {
    @Test func mapperUsesVADTimingAndSpeechSourceForSubtitleSegments() {
        let segments = VoiceInputVADSegmentMapper.subtitleSegments(
            from: [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(
                        startTime: 1.0,
                        endTime: 2.2,
                        detectorSource: "webrtc_vad"
                    ),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.1,
                            endTime: 2.0,
                            text: "  Hello there  ",
                            backend: .sfSpeechRecognizerOnDevice,
                            localeIdentifier: "ko-KR"
                        )
                    ]
                )
            ]
        )

        #expect(segments.count == 1)
        #expect(segments[0].start == 1.0)
        #expect(segments[0].end == 2.2)
        #expect(segments[0].text == "Hello there")
        #expect(segments[0].source == "Apple Speech Legacy (ko-KR)")
    }

    @Test func mapperPrefersLongestProgressiveFinalChunkAndDropsEmptyRows() {
        let segments = VoiceInputVADSegmentMapper.subtitleSegments(
            from: [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 0.0, endTime: 1.0),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.0,
                            endTime: 0.4,
                            text: "Hello",
                            backend: .speechTranscriber,
                            localeIdentifier: "en-US"
                        ),
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.0,
                            endTime: 0.8,
                            text: "Hello world",
                            backend: .speechTranscriber,
                            localeIdentifier: "en-US"
                        )
                    ]
                ),
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.0, endTime: 2.0),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.0,
                            endTime: 2.0,
                            text: "   ",
                            backend: .speechTranscriber,
                            localeIdentifier: "en-US"
                        )
                    ]
                )
            ]
        )

        #expect(segments.count == 1)
        #expect(segments[0].text == "Hello world")
        #expect(segments[0].source == "Apple Speech (en-US)")
    }

    @Test func mapperTrimsOverlappingVADRowsToStayNonOverlapping() {
        let segments = VoiceInputVADSegmentMapper.subtitleSegments(
            from: [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 0.0, endTime: 1.0),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.0,
                            endTime: 0.8,
                            text: "First",
                            backend: .speechTranscriber
                        )
                    ]
                ),
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 0.9, endTime: 2.0),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.9,
                            endTime: 1.9,
                            text: "Second",
                            backend: .speechTranscriber
                        )
                    ]
                )
            ]
        )

        #expect(segments.count == 2)
        #expect(segments[0].start == 0.0)
        #expect(segments[0].end == 1.0)
        #expect(segments[1].start == 1.0)
        #expect(segments[1].end == 2.0)
        #expect(segments[1].text == "Second")
    }
}
