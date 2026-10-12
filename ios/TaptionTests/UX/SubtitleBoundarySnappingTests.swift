import Foundation
import Testing
@testable import Taption

struct SubtitleBoundarySnappingTests {
    @Test func cutBoundaryCandidateStoreSortsDeduplicatesAndFindsNearestByBinarySearch() {
        let store = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 90, kind: .detected),
                TimelineCutBoundaryCandidate(frame: 45, kind: .detected),
                TimelineCutBoundaryCandidate(frame: 45, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 180, kind: .exact)
            ],
            totalFrames: 120
        )

        #expect(store.candidates.map(\.frame) == [45, 90, 120])
        #expect(store.candidates[0].kind == .exact)
        #expect(store.exactCount == 2)
        #expect(store.detectedCount == 1)
        #expect(store.nearestCandidate(to: 47)?.frame == 45)
        #expect(store.nearestCandidate(to: 80, maximumDistance: 5) == nil)
    }

    @Test func snapCandidateCacheMemoizesCutCandidateCountMatchingPerTickFilter() {
        let cache = SubtitleBoundarySnapCandidateCache(
            candidates: [
                SubtitleBoundarySnapCandidate(frame: 10, segmentID: nil, kind: "subtitle"),
                SubtitleBoundarySnapCandidate(frame: 20, segmentID: nil, kind: "cut_exact"),
                SubtitleBoundarySnapCandidate(frame: 30, segmentID: nil, kind: "cut_detected"),
                SubtitleBoundarySnapCandidate(frame: 40, segmentID: nil, kind: "gap"),
                SubtitleBoundarySnapCandidate(frame: 50, segmentID: nil, kind: "cut_exact")
            ]
        )

        // The memoized count must equal the per-tick `filter { … }.count` it
        // replaced, computed over the cache's (deduplicated) candidates and
        // counting only `cut_`-prefixed kinds.
        let filterCount = cache.candidates.filter { $0.kind.hasPrefix("cut_") }.count
        #expect(cache.cutCandidateCount == filterCount)
        #expect(cache.cutCandidateCount == 3)
    }

    @Test func cutBoundaryCandidateStoreMergesDetectedFramesWithoutReplacingExactBoundaries() {
        let store = TimelineCutBoundaryCandidateStore.exact(frames: [45], totalFrames: 120)
            .mergingDetected(frames: [45, 90])

        #expect(store.candidates.map(\.frame) == [45, 90])
        #expect(store.candidates.map(\.kind) == [.exact, .detected])
        #expect(store.exactCount == 1)
        #expect(store.detectedCount == 1)
    }

    @Test func emptyCutBoundaryCandidateStoreCanMergeManualVADDetectedFramesWithTimelineFrameCount() {
        let store = TimelineCutBoundaryCandidateStore.empty
            .mergingDetected(frames: [45, 90], totalFrames: 120)

        #expect(store.totalFrames == 120)
        #expect(store.candidates.map(\.frame) == [45, 90])
        #expect(store.candidates.map(\.kind) == [.detected, .detected])
    }

    @Test func cutBoundaryCandidateStoreMergesVerifiedExactAndPendingDetectedFrames() {
        let store = TimelineCutBoundaryCandidateStore.exact(frames: [45], totalFrames: 120)
            .merging(
                [
                    TimelineCutBoundaryCandidate(frame: 45, kind: .detected),
                    TimelineCutBoundaryCandidate(frame: 90, kind: .exact),
                    TimelineCutBoundaryCandidate(frame: 135, kind: .detected)
                ],
                totalFrames: 180
            )

        #expect(store.totalFrames == 180)
        #expect(store.candidates.map(\.frame) == [45, 90, 135])
        #expect(store.candidates.map(\.kind) == [.exact, .exact, .detected])
        #expect(store.exactCount == 2)
        #expect(store.exactFrames == Set([45, 90]))
        #expect(store.detectedCount == 1)
    }

    @Test func projectMetadataCandidateStoreMergesClipAndSidecarCutBoundaries() {
        let clips = [
            AISSProjectMappedClip(
                id: "clip_1",
                order: 0,
                kind: .video,
                sourceURL: nil,
                displayName: "Clip 1.mov",
                timelineStartFrame: 0,
                timelineEndFrame: 120,
                timelineStart: 0,
                timelineEnd: 4,
                sourceFrameCount: 120,
                sourceDuration: 4,
                fps: 30,
                sourceSize: nil
            ),
            AISSProjectMappedClip(
                id: "clip_2",
                order: 1,
                kind: .video,
                sourceURL: nil,
                displayName: "Clip 2.mov",
                timelineStartFrame: 120,
                timelineEndFrame: 240,
                timelineStart: 4,
                timelineEnd: 8,
                sourceFrameCount: 120,
                sourceDuration: 4,
                fps: 30,
                sourceSize: nil
            )
        ]
        let boundaries = [
            AISSProjectCutBoundary(
                frame: 120,
                time: 4,
                fps: 30,
                kind: .detected,
                source: "opencv-gray-pyramid60",
                detector: "pioneer",
                status: "provisional"
            ),
            AISSProjectCutBoundary(
                frame: 180,
                time: 6,
                fps: 30,
                kind: .exact,
                source: "roughcut_sidecar",
                detector: "desktop_sidecar",
                status: "confirmed"
            )
        ]

        let store = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: clips,
            cutBoundaries: boundaries,
            totalFrames: 240
        )

        #expect(store.candidates.map(\.frame) == [120, 180])
        #expect(store.candidates.map(\.kind) == [.exact, .exact])
    }

    @Test func subtitleAutoSnapKeepsAnalysisAndManualButExcludesSilence() {
        let store = TimelineCutBoundaryCandidateStore(
            candidates: [
                .init(frame: 30, kind: .exact, origin: .analysis),
                .init(frame: 60, kind: .exact, origin: .manual),
                .init(frame: 90, kind: .exact, origin: .silence),
                .init(frame: 120, kind: .exact, origin: .legacy)
            ],
            totalFrames: 150
        )
        #expect(store.exactFrames == Set([30, 60, 90, 120]))
        #expect(store.subtitleAutoSnapFrames == Set([30, 60, 120]))

        let restored = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: [],
            cutBoundaries: [AISSProjectCutBoundary(
                frame: 90, time: 3, fps: 30, kind: .exact,
                source: TimelineCutBoundaryCandidate.Origin.silence.rawValue,
                detector: "", status: "confirmed"
            )],
            totalFrames: 150
        )
        #expect(restored.candidates.first?.origin == .silence)
        #expect(restored.subtitleAutoSnapFrames.isEmpty)
    }

    @Test func laterAnalysisDoesNotReclassifyManualOrSilenceCutsAtTheSameFrame() {
        let existing = TimelineCutBoundaryCandidateStore(
            candidates: [
                .init(frame: 30, kind: .exact, origin: .manual),
                .init(frame: 60, kind: .exact, origin: .silence)
            ],
            totalFrames: 120
        )
        let analyzed = existing.merging([
            .init(frame: 30, kind: .exact, origin: .analysis),
            .init(frame: 60, kind: .exact, origin: .analysis),
            .init(frame: 90, kind: .exact, origin: .analysis)
        ])
        #expect(analyzed.candidates.map(\.origin) == [.manual, .silence, .analysis])
        #expect(analyzed.subtitleAutoSnapFrames == Set([30, 90]))

        let userReplacedSilence = analyzed.merging([
            .init(frame: 60, kind: .exact, origin: .manual)
        ])
        #expect(userReplacedSilence.candidates[1].origin == .manual)
        #expect(userReplacedSilence.subtitleAutoSnapFrames == Set([30, 60, 90]))
    }

    @Test func cutEvidenceOriginJSONRoundTripsAndLegacyEvidenceStillDecodes() throws {
        let evidence = TaptionFCPXMLProjectAssetState.CutEvidence(
            frame: 90, kind: "cut_exact", origin: TimelineCutBoundaryCandidate.Origin.silence.rawValue
        )
        let decoded = try JSONDecoder().decode(
            TaptionFCPXMLProjectAssetState.CutEvidence.self,
            from: JSONEncoder().encode(evidence)
        )
        #expect(decoded == evidence)
        let legacy = try JSONDecoder().decode(
            TaptionFCPXMLProjectAssetState.CutEvidence.self,
            from: Data("{\"frame\":90,\"kind\":\"cut_exact\"}".utf8)
        )
        #expect(legacy.origin == nil)
    }

    @Test func cutExactCandidateOutranksSubtitleAtSameBoundaryFrame() throws {
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2, end: 3, text: "Next")
        let cutStore = TimelineCutBoundaryCandidateStore.exact(frames: [60], totalFrames: 120)

        let candidates = SubtitleBoundarySnapping.candidates(
            from: [current, next],
            fps: 30,
            totalFrames: 120,
            excluding: current.id,
            cutCandidates: cutStore
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 59,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 120
        )

        #expect(result.snappedFrame == 60)
        #expect(try #require(result.candidate).kind == "cut_exact")
    }

    @Test func cutDetectedCandidateOutranksVADAtSameFrame() throws {
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let cutStore = TimelineCutBoundaryCandidateStore.detected(frames: [60], totalFrames: 120)
        let speechRanges = [WaveformSpeechRange(start: 2, end: 2.5)]

        let candidates = SubtitleBoundarySnapping.candidates(
            from: [current],
            fps: 30,
            totalFrames: 120,
            excluding: current.id,
            speechRanges: speechRanges,
            cutCandidates: cutStore
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 59,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 120
        )

        #expect(result.snappedFrame == 60)
        #expect(try #require(result.candidate).kind == "cut_detected")
    }

    @Test func snapFeedbackCanResolveCutExactCandidate() throws {
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let next = SubtitleSegment(index: 2, start: 3, end: 4, text: "Next")
        let cutStore = TimelineCutBoundaryCandidateStore.exact(frames: [45], totalFrames: 120)

        let feedback = try #require(SubtitleBoundarySnapFeedback.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            requestedFrame: 44,
            fps: 30,
            totalFrames: 120,
            cutCandidates: cutStore
        ))

        #expect(feedback.snapFrame == 45)
        #expect(feedback.candidateKind == "cut_exact")
    }

    @Test func snapCandidateCacheSortsDeduplicatesAndPreservesPriority() {
        let cache = SubtitleBoundarySnapCandidateCache(
            candidates: [
                SubtitleBoundarySnapCandidate(frame: 90, segmentID: nil, kind: "vad"),
                SubtitleBoundarySnapCandidate(frame: 45, segmentID: nil, kind: "subtitle"),
                SubtitleBoundarySnapCandidate(frame: 45, segmentID: nil, kind: "cut_exact"),
                SubtitleBoundarySnapCandidate(frame: 120, segmentID: nil, kind: "timeline")
            ]
        )

        #expect(cache.candidates.map(\.frame) == [45, 90, 120])
        #expect(cache.candidates[0].kind == "cut_exact")
    }

    @Test func cachedSnapFeedbackMatchesDirectResolution() throws {
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let next = SubtitleSegment(index: 2, start: 3, end: 4, text: "Next")
        let cutStore = TimelineCutBoundaryCandidateStore.exact(frames: [45], totalFrames: 120)
        let cache = SubtitleBoundarySnapCandidateCache(
            subtitles: [current, next],
            fps: 30,
            totalFrames: 120,
            excluding: current.id,
            speechRanges: [WaveformSpeechRange(start: 2.0, end: 2.4)],
            cutCandidates: cutStore
        )

        let direct = try #require(SubtitleBoundarySnapFeedback.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            requestedFrame: 44,
            fps: 30,
            totalFrames: 120,
            speechRanges: [WaveformSpeechRange(start: 2.0, end: 2.4)],
            cutCandidates: cutStore
        ))
        let cached = try #require(SubtitleBoundarySnapFeedback.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            requestedFrame: 44,
            fps: 30,
            totalFrames: 120,
            speechRanges: [WaveformSpeechRange(start: 2.0, end: 2.4)],
            cutCandidates: cutStore,
            candidateCache: cache
        ))

        #expect(cached.segmentID == direct.segmentID)
        #expect(cached.edge == direct.edge)
        #expect(cached.behavior == direct.behavior)
        #expect(cached.snapFrame == direct.snapFrame)
        #expect(cached.candidateKind == direct.candidateKind)
    }

    @Test func snapFeedbackFallsBackWhenCacheTotalFramesDoNotMatch() throws {
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let staleCache = SubtitleBoundarySnapCandidateCache(
            subtitles: [current],
            fps: 30,
            totalFrames: 120,
            excluding: current.id
        )

        let feedback = try #require(SubtitleBoundarySnapFeedback.resolve(
            from: [current],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            requestedFrame: 238,
            fps: 30,
            totalFrames: 240,
            candidateCache: staleCache
        ))

        #expect(feedback.snapFrame == 240)
        #expect(feedback.candidateKind == "timeline")
    }

    @Test func weakerMagnetStrengthReducesBoundarySnapDistance() {
        let candidates = [
            SubtitleBoundarySnapCandidate(frame: 56, segmentID: nil, kind: "subtitle")
        ]

        let defaultSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: 0
        )
        let weakSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: -5
        )
        let strongSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: 5
        )

        #expect(defaultSnap == 56)
        #expect(weakSnap == 50)
        #expect(strongSnap == 56)
    }

    @Test func displayedMinusTenEquivalentKeepsThresholdAtOneFrameFloor() {
        let threshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: 30,
            magnetSnappingStrengthStep: -15
        )

        #expect(threshold >= 1)
        #expect(threshold <= SubtitleBoundarySnapping.snapThresholdFrames(fps: 30, magnetSnappingStrengthStep: -5))
    }

    @Test func playheadSnapThresholdScalesAcrossStrengthSteps() {
        let weak = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: -5
        )
        let baseline = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: 0
        )
        let strong = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: 5
        )

        #expect(weak < baseline)
        #expect(baseline < strong)
        #expect(weak >= 1)
    }
}
