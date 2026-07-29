import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Source → timeline caption projection. The clip in/out list is the only truth
/// about the edit; everything on the subtitle lane is composed here from raw
/// source captions. These tests pin the frame-exact mapping, the owner's
/// priority rule under every clip operation, and each fail-closed guard.
struct NLESourceSubtitleProjectionTests {
    private static let sourcePath = "/tmp/nle-source-subtitles/source.mov"
    private static let otherSourcePath = "/tmp/nle-source-subtitles/other.mov"
    private static let sourceKey = "canonical|source.mov|1|2"
    private static let otherSourceKey = "canonical|other.mov|3|4"
    private static let mediaFrameCount = 900
    private static let fps: Double = 30

    private static func entry(
        id: UUID = UUID(),
        _ startFrame: Int,
        _ endFrame: Int,
        _ text: String,
        origin: NLESourceSubtitleOrigin = .automaticRecognition,
        recognitionSource: String? = nil
    ) -> NLESourceSubtitleEntry {
        NLESourceSubtitleEntry(
            id: id,
            startFrame: startFrame,
            endFrame: endFrame,
            text: text,
            origin: origin,
            recognitionSource: recognitionSource
        )
    }

    private static func domain(
        _ entries: [NLESourceSubtitleEntry],
        mediaFrameCount: Int = mediaFrameCount,
        recognizedRanges: [Range<Int>]? = nil
    ) throws -> NLESourceSubtitleDomain {
        try #require(
            NLESourceSubtitleDomain(
                fps: fps,
                mediaFrameCount: mediaFrameCount,
                entries: entries,
                recognizedRanges: recognizedRanges ?? [0..<mediaFrameCount]
            )
        )
    }

    private static func clip(
        id: String,
        order: Int,
        timeline: Range<Int>,
        source: Range<Int>,
        path: String = sourcePath,
        timelineTrackOrder: Int = 0
    ) -> AISSProjectMappedClip {
        makeNLESaveClip(
            id: id,
            order: order,
            sourcePath: path,
            timelineTrackOrder: timelineTrackOrder,
            startFrame: timeline.lowerBound,
            endFrame: timeline.upperBound,
            sourceStartFrame: source.lowerBound,
            sourceEndFrame: source.upperBound,
            sourceMediaFrameCount: mediaFrameCount
        )
    }

    private static func projected(
        clips: [AISSProjectMappedClip],
        domains: [String: NLESourceSubtitleDomain],
        overlays: [String: NLESourceSubtitleOverlay] = [:],
        timelineFPS: Double = fps,
        sourceKeyByClipID: [String: String]? = nil,
        coalesces: Bool = true
    ) throws -> NLESourceSubtitleProjection.Projection {
        let keys = sourceKeyByClipID
            ?? Dictionary(uniqueKeysWithValues: clips.map { ($0.id, sourceKey) })
        let outcome = NLESourceSubtitleProjection.project(
            clips: clips,
            timelineFPS: timelineFPS,
            sourceKeyByClipID: keys,
            domains: domains,
            overlays: overlays,
            coalescesContiguousPlacements: coalesces
        )
        guard case .projected(let projection) = outcome else {
            Issue.record("Expected a projection, got \(outcome)")
            throw ProjectionTestError.notProjected
        }
        return projection
    }

    private enum ProjectionTestError: Error {
        case notProjected
    }

    private static func spans(
        _ projection: NLESourceSubtitleProjection.Projection
    ) -> [(String, Range<Int>)] {
        projection.subtitles.map { ($0.text, $0.timelineFrameRange) }
    }

    // MARK: - Baseline placement

    @Test("An untrimmed clip shows its source captions at their source frames")
    func untrimmedClipProjectsSourceFrames() throws {
        let domain = try Self.domain([
            Self.entry(30, 60, "one"),
            Self.entry(120, 150, "two")
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain]
        )
        #expect(Self.spans(projection).map(\.0) == ["one", "two"])
        #expect(Self.spans(projection).map(\.1) == [30..<60, 120..<150])
        #expect(projection.subtitles.allSatisfy { $0.provenance == .source })
        #expect(projection.subtitles.map(\.clipIDs) == [["c1"], ["c1"]])
    }

    @Test("Half-open frame boundaries are exact at a clip edge")
    func frameBoundariesAreExactAtClipEdges() throws {
        let domain = try Self.domain([
            Self.entry(70, 100, "ends at edge"),
            Self.entry(100, 130, "starts at edge"),
            Self.entry(90, 110, "straddles edge")
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100)],
            domains: [Self.sourceKey: domain]
        )
        // `[start, end)`: a caption ending exactly at the cut stays whole, one
        // starting exactly at the cut is outside, and a straddler is shortened.
        #expect(Self.spans(projection).map(\.0) == ["ends at edge", "straddles edge"])
        #expect(Self.spans(projection).map(\.1) == [70..<100, 90..<100])
    }

    // MARK: - Trim / extend

    @Test("Trimming a clip shortens the straddling caption and hides the ones outside")
    func trimmingShortensAndHides() throws {
        let domain = try Self.domain([
            Self.entry(0, 30, "before"),
            Self.entry(80, 140, "straddling"),
            Self.entry(400, 430, "after")
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 100..<200)],
            domains: [Self.sourceKey: domain]
        )
        #expect(Self.spans(projection).map(\.0) == ["straddling"])
        #expect(Self.spans(projection).map(\.1) == [0..<40])
    }

    @Test("Extending a clip back into untouched media brings that media's caption back")
    func extendingRevealsSourceCaptions() throws {
        let domain = try Self.domain([
            Self.entry(0, 30, "before"),
            Self.entry(80, 140, "straddling"),
            Self.entry(400, 430, "after")
        ])
        let trimmed = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 100..<200)],
            domains: [Self.sourceKey: domain]
        )
        #expect(trimmed.subtitles.count == 1)

        // The raw layer was never touched by the trim, so extending both edges
        // re-reveals the captions the trim had hidden — the owner's
        // "클립을 늘렸는데 원본 자막이 있으면 그게 나와서 보이게".
        let extended = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<500, source: 0..<500)],
            domains: [Self.sourceKey: domain]
        )
        #expect(Self.spans(extended).map(\.0) == ["before", "straddling", "after"])
        #expect(Self.spans(extended).map(\.1) == [0..<30, 80..<140, 400..<430])
    }

    // MARK: - Cut / move / reorder

    @Test("A cut shifts later captions by exactly the removed frame count")
    func cutShiftsLaterCaptions() throws {
        let domain = try Self.domain([
            Self.entry(30, 60, "kept"),
            Self.entry(120, 150, "removed"),
            Self.entry(250, 270, "after cut")
        ])
        let projection = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 200..<300)
            ],
            domains: [Self.sourceKey: domain]
        )
        #expect(Self.spans(projection).map(\.0) == ["kept", "after cut"])
        #expect(Self.spans(projection).map(\.1) == [30..<60, 150..<170])
    }

    @Test("Reordering clips carries their captions and keeps caption identity")
    func reorderCarriesCaptionsWithStableIdentity() throws {
        let firstID = UUID()
        let secondID = UUID()
        let domain = try Self.domain([
            Self.entry(id: firstID, 10, 40, "A"),
            Self.entry(id: secondID, 210, 240, "B")
        ])
        let original = [
            Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
            Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 200..<300)
        ]
        let swapped = [
            Self.clip(id: "c2", order: 0, timeline: 0..<100, source: 200..<300),
            Self.clip(id: "c1", order: 1, timeline: 100..<200, source: 0..<100)
        ]
        let before = try Self.projected(clips: original, domains: [Self.sourceKey: domain])
        let after = try Self.projected(clips: swapped, domains: [Self.sourceKey: domain])

        #expect(Self.spans(before).map(\.0) == ["A", "B"])
        #expect(Self.spans(before).map(\.1) == [10..<40, 110..<140])
        #expect(Self.spans(after).map(\.0) == ["B", "A"])
        #expect(Self.spans(after).map(\.1) == [10..<40, 110..<140])
        // Identity follows the caption, not the timeline position.
        #expect(before.subtitles.map(\.id) == [firstID, secondID])
        #expect(after.subtitles.map(\.id) == [secondID, firstID])

        // Undo = restore the previous clip list. Projection is a pure function
        // of it, so the result must be identical, not merely equivalent.
        let undone = try Self.projected(clips: original, domains: [Self.sourceKey: domain])
        #expect(undone == before)
    }

    @Test("A caption split by a gapless cut rejoins; a real cut leaves two pieces")
    func contiguousSplitCoalescesButRealCutDoesNot() throws {
        let captionID = UUID()
        let domain = try Self.domain([Self.entry(id: captionID, 40, 160, "long caption")])

        let gapless = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 100..<200)
            ],
            domains: [Self.sourceKey: domain]
        )
        #expect(gapless.subtitles.count == 1)
        #expect(gapless.subtitles.first?.timelineFrameRange == 40..<160)
        #expect(gapless.subtitles.first?.clipIDs == ["c1", "c2"])
        #expect(gapless.subtitles.first?.id == captionID)

        let realCut = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 300..<400)
            ],
            domains: [Self.sourceKey: domain]
        )
        #expect(realCut.subtitles.count == 1)
        #expect(realCut.subtitles.first?.timelineFrameRange == 40..<100)

        let uncoalesced = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 100..<200)
            ],
            domains: [Self.sourceKey: domain],
            coalesces: false
        )
        #expect(uncoalesced.subtitles.map(\.timelineFrameRange) == [40..<100, 100..<160])
        // Piece 0 keeps the caption's own id; later pieces get a stable derived id.
        #expect(uncoalesced.subtitles.map(\.id) == [
            captionID,
            NLESourceSubtitleProjection.projectedID(sourceEntryID: captionID, ordinal: 1)
        ])
        #expect(uncoalesced.subtitles[1].id != captionID)
    }

    // MARK: - Owner priority rule under editing

    @Test("A revised caption keeps its text through trim, cut and re-extend")
    func revisedCaptionSurvivesEveryClipOperation() throws {
        let revisedID = UUID()
        let domain = try Self.domain([
            Self.entry(id: revisedID, 100, 160, "machine text"),
            Self.entry(400, 430, "untouched")
        ])
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: revisedID, 100, 160, "사람이 고친 자막"))
        let overlays = [Self.sourceKey: overlay]

        let full = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<500, source: 0..<500)],
            domains: [Self.sourceKey: domain],
            overlays: overlays
        )
        #expect(Self.spans(full).map(\.0) == ["사람이 고친 자막", "untouched"])
        #expect(full.subtitles.map(\.provenance) == [.revised, .source])

        // Trimmed so only part of the revised caption is visible.
        let trimmed = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<80, source: 120..<200)],
            domains: [Self.sourceKey: domain],
            overlays: overlays
        )
        #expect(Self.spans(trimmed).map(\.0) == ["사람이 고친 자막"])
        #expect(Self.spans(trimmed).map(\.1) == [0..<40])
        #expect(trimmed.subtitles.first?.provenance == .revised)

        // Extended again: still the edit, never the machine text.
        let reExtended = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<500, source: 0..<500)],
            domains: [Self.sourceKey: domain],
            overlays: overlays
        )
        #expect(reExtended == full)
    }

    @Test("Untouched regions still show the original after another caption is edited")
    func untouchedRegionsKeepTheOriginal() throws {
        let revisedID = UUID()
        let domain = try Self.domain([
            Self.entry(0, 30, "original A"),
            Self.entry(id: revisedID, 60, 90, "original B"),
            Self.entry(120, 150, "original C")
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain],
            overlays: [
                Self.sourceKey: NLESourceSubtitleOverlay.empty
                    .applyingEdit(Self.entry(id: revisedID, 60, 90, "고침"))
            ]
        )
        #expect(Self.spans(projection).map(\.0) == ["original A", "고침", "original C"])
        #expect(projection.subtitles.map(\.provenance) == [.source, .revised, .source])
    }

    @Test("A user insertion is anchored in source frames and moves with its clip")
    func insertionsFollowTheClip() throws {
        let insertedID = UUID()
        let domain = try Self.domain([Self.entry(0, 30, "raw")])
        let overlays = [
            Self.sourceKey: NLESourceSubtitleOverlay.empty.applyingInsertion(
                Self.entry(id: insertedID, 220, 260, "typed", origin: .userInserted)
            )
        ]
        let projection = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 200..<300)
            ],
            domains: [Self.sourceKey: domain],
            overlays: overlays
        )
        #expect(Self.spans(projection).map(\.0) == ["raw", "typed"])
        #expect(Self.spans(projection).map(\.1) == [0..<30, 120..<160])
        #expect(projection.subtitles.last?.provenance == .inserted)
        #expect(projection.subtitles.last?.id == insertedID)
    }

    // MARK: - Multi-source

    @Test("Each source projects through its own clips only")
    func multiSourceProjectsIndependently() throws {
        let first = try Self.domain([Self.entry(10, 40, "from source A")])
        let second = try Self.domain([Self.entry(10, 40, "from source B")])
        let clips = [
            Self.clip(id: "a1", order: 0, timeline: 0..<100, source: 0..<100),
            Self.clip(id: "b1", order: 1, timeline: 100..<200, source: 0..<100, path: Self.otherSourcePath)
        ]
        let projection = try Self.projected(
            clips: clips,
            domains: [Self.sourceKey: first, Self.otherSourceKey: second],
            sourceKeyByClipID: ["a1": Self.sourceKey, "b1": Self.otherSourceKey]
        )
        #expect(Self.spans(projection).map(\.0) == ["from source A", "from source B"])
        #expect(Self.spans(projection).map(\.1) == [10..<40, 110..<140])
        #expect(projection.subtitles.map(\.sourceKey) == [Self.sourceKey, Self.otherSourceKey])
        #expect(projection.sourceKeys == [Self.sourceKey, Self.otherSourceKey])
    }

    @Test("A source with no captions yet contributes nothing and is not a failure")
    func missingDomainIsNotAFailure() throws {
        let first = try Self.domain([Self.entry(10, 40, "known")])
        let projection = try Self.projected(
            clips: [
                Self.clip(id: "a1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "b1", order: 1, timeline: 100..<200, source: 0..<100, path: Self.otherSourcePath)
            ],
            domains: [Self.sourceKey: first],
            sourceKeyByClipID: ["a1": Self.sourceKey, "b1": Self.otherSourceKey]
        )
        #expect(Self.spans(projection).map(\.0) == ["known"])
        let pending = try #require(
            projection.pendingRecognition.first { $0.sourceKey == Self.otherSourceKey }
        )
        #expect(pending.visibleRanges == [0..<100])
    }

    // MARK: - Recognition backlog

    @Test("Pending recognition puts the visible cut first and the rest in the background")
    func pendingRecognitionPrioritizesVisibleRanges() throws {
        let domain = try Self.domain(
            [Self.entry(10, 40, "known")],
            recognizedRanges: [0..<50]
        )
        let projection = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
                Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 400..<500)
            ],
            domains: [Self.sourceKey: domain]
        )
        let pending = try #require(projection.pendingRecognition.first)
        #expect(pending.sourceKey == Self.sourceKey)
        #expect(pending.mediaFrameCount == Self.mediaFrameCount)
        // Visible-but-unrecognized: the tail of clip 1 plus all of clip 2.
        #expect(pending.visibleRanges == [50..<100, 400..<500])
        // Everything else in the source, for the background pass.
        #expect(pending.remainderRanges == [100..<400, 500..<900])
        #expect(pending.visibleFrameCount == 150)
        #expect(pending.remainderFrameCount == 700)
    }

    @Test("A fully recognized source owes nothing")
    func fullyRecognizedSourceHasNoBacklog() throws {
        let domain = try Self.domain([Self.entry(10, 40, "known")])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100)],
            domains: [Self.sourceKey: domain]
        )
        #expect(projection.pendingRecognition.allSatisfy { $0.isEmpty })
    }

    // MARK: - Mixed frame rates

    @Test("A 30 fps source on a 60 fps timeline maps through exact rational frames")
    func mixedFrameRatesMapExactly() throws {
        let sourceClip = AISSProjectMappedClip(
            id: "c1",
            order: 0,
            kind: .video,
            sourceURL: URL(fileURLWithPath: Self.sourcePath),
            displayName: "source.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 600,
            timelineStart: 0,
            timelineEnd: 10,
            sourceFrameCount: 300,
            sourceDuration: 10,
            sourceStartFrame: 0,
            sourceEndFrame: 300,
            sourceMediaFrameCount: 300,
            sourceMediaDuration: 10,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080),
            sourceInstanceID: "instance-1"
        )
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: 30,
                mediaFrameCount: 300,
                entries: [Self.entry(30, 60, "one second in")]
            )
        )
        let projection = try Self.projected(
            clips: [sourceClip],
            domains: [Self.sourceKey: domain],
            timelineFPS: 60
        )
        // 1 s .. 2 s of a 30 fps source is frames 60..120 of a 60 fps timeline.
        #expect(Self.spans(projection).map(\.1) == [60..<120])
        #expect(projection.timelineFPS == 60)
    }

    // MARK: - Fail-closed guards

    @Test("Unprovable topologies fail closed with a reason instead of guessing")
    func failsClosedOnUnprovableTopologies() throws {
        let domain = try Self.domain([Self.entry(10, 40, "x")])
        let clip = Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100)

        #expect(
            NLESourceSubtitleProjection.project(
                clips: [],
                timelineFPS: Self.fps,
                sourceKeyByClipID: [:],
                domains: [Self.sourceKey: domain]
            ) == .unavailable(reason: "no_video_clips")
        )
        #expect(
            NLESourceSubtitleProjection.project(
                clips: [clip],
                timelineFPS: Self.fps,
                sourceKeyByClipID: ["c1": ""],
                domains: [Self.sourceKey: domain]
            ) == .unavailable(reason: "source_identity_missing")
        )
        #expect(
            NLESourceSubtitleProjection.project(
                clips: [
                    clip,
                    Self.clip(id: "c2", order: 1, timeline: 0..<100, source: 200..<300, timelineTrackOrder: 1)
                ],
                timelineFPS: Self.fps,
                sourceKeyByClipID: ["c1": Self.sourceKey, "c2": Self.sourceKey],
                domains: [Self.sourceKey: domain]
            ) == .unavailable(reason: "multi_track_timeline")
        )
        #expect(
            NLESourceSubtitleProjection.project(
                clips: [
                    clip,
                    Self.clip(id: "c2", order: 1, timeline: 50..<150, source: 200..<300)
                ],
                timelineFPS: Self.fps,
                sourceKeyByClipID: ["c1": Self.sourceKey, "c2": Self.sourceKey],
                domains: [Self.sourceKey: domain]
            ) == .unavailable(reason: "overlapping_clips")
        )
        // A clip whose source span disagrees with its timeline span is retimed;
        // slicing captions onto it would place them on the wrong words.
        #expect(
            NLESourceSubtitleProjection.project(
                clips: [Self.clip(id: "c1", order: 0, timeline: 0..<200, source: 0..<100)],
                timelineFPS: Self.fps,
                sourceKeyByClipID: ["c1": Self.sourceKey],
                domains: [Self.sourceKey: domain]
            ) == .unavailable(reason: "time_scaled_clip")
        )
    }

    // MARK: - Parity with the established placement primitive

    @Test("Uncoalesced placement matches NLESubtitleClipSync exactly")
    func matchesEstablishedPlacementPrimitive() throws {
        let captionID = UUID()
        let domain = try Self.domain([
            Self.entry(id: captionID, 40, 160, "long"),
            Self.entry(250, 270, "later")
        ])
        let clips = [
            Self.clip(id: "c1", order: 0, timeline: 0..<100, source: 0..<100),
            Self.clip(id: "c2", order: 1, timeline: 100..<200, source: 100..<200),
            Self.clip(id: "c3", order: 2, timeline: 200..<300, source: 200..<300)
        ]
        let projection = try Self.projected(
            clips: clips,
            domains: [Self.sourceKey: domain],
            coalesces: false
        )
        let reference = NLESubtitleClipSync.placements(
            for: domain.entries.map {
                NLESubtitleClipSync.SubtitleAnchor(
                    id: $0.id.uuidString,
                    sourceStartFrame: $0.startFrame,
                    sourceEndFrameExclusive: $0.endFrame
                )
            },
            across: clips.map {
                NLESubtitleClipSync.Clip(
                    id: $0.id,
                    timelineStartFrame: $0.timelineStartFrame,
                    sourceStartFrame: $0.sourceStartFrame,
                    sourceEndFrameExclusive: $0.sourceEndFrame
                )
            }
        )
        #expect(
            projection.subtitles.map { ($0.timelineStartFrame, $0.timelineEndFrame - $0.timelineStartFrame) }
                .map { "\($0.0)+\($0.1)" }
                == reference.map { "\($0.timelineStartFrame)+\($0.durationFrame)" }
        )
        #expect(
            projection.subtitles.map(\.clipIDs.first) == reference.map { Optional($0.clipID) }
        )
    }

    // MARK: - Presentation bridge

    @Test("Seconds are derived once, from timeline frames, at the presentation edge")
    func presentationSecondsComeFromFrames() throws {
        let domain = try Self.domain([
            Self.entry(30, 60, "one"),
            Self.entry(120, 150, "two")
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain]
        )
        let segments = NLESourceSubtitleProjection.subtitleSegments(for: projection)
        #expect(segments.map(\.index) == [1, 2])
        #expect(segments.map(\.text) == ["one", "two"])
        #expect(segments.map(\.id) == projection.subtitles.map(\.id))
        for (segment, subtitle) in zip(segments, projection.subtitles) {
            #expect(
                FrameClockSync.frame(for: segment.start, fps: projection.timelineFPS)
                    == subtitle.timelineStartFrame
            )
            #expect(
                FrameClockSync.frame(for: segment.end, fps: projection.timelineFPS)
                    == subtitle.timelineEndFrame
            )
        }
        // The frame index the editor builds from these segments must agree with
        // the projection's own frame ranges.
        let index = FrameClockSegmentIndex(subtitles: segments, fps: projection.timelineFPS)
        #expect(index.activeSegmentID(currentFrame: 45) == projection.subtitles.first?.id)
        #expect(index.activeSegmentID(currentFrame: 130) == projection.subtitles.last?.id)
    }

    // MARK: - Recognizer label (엔진 라벨) survives projection

    @Test("Projection emits the source entry's recognizer label as SubtitleSegment.source")
    func projectionEmitsRecognizerLabelOnSegments() throws {
        // Regression pin for the 664 Apple lane: the lane recognized 4 real
        // rows, the post-recognition promotion reprojected, and every row came
        // back with `source == nil` because `subtitleSegments(for:)` hardcoded
        // it. The label is the data source for the editor's per-row engine
        // column, so it must survive source truth → projection → display.
        let label = "Apple Speech (ko-KR)"
        let domain = try Self.domain([
            Self.entry(30, 60, "one", recognitionSource: label),
            Self.entry(120, 150, "two", recognitionSource: label)
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain]
        )
        #expect(projection.subtitles.allSatisfy { $0.recognitionSource == label })
        let segments = NLESourceSubtitleProjection.subtitleSegments(for: projection)
        #expect(segments.count == 2)
        #expect(segments.allSatisfy { $0.source == label })
    }

    @Test("A caption with no recognizer keeps a nil label instead of inventing one")
    func projectionKeepsNilLabelForUnlabelledCaptions() throws {
        let domain = try Self.domain([
            Self.entry(30, 60, "imported", origin: .importedFile)
        ])
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain]
        )
        let segments = NLESourceSubtitleProjection.subtitleSegments(for: projection)
        #expect(segments.map(\.source) == [nil])
    }

    @Test("A trimmed and re-coalesced caption keeps its recognizer label")
    func recognizerLabelSurvivesTrimAndCoalescing() throws {
        // Trimming re-times the entry (`clamped`/`retimed`) and a cut that is
        // later re-joined coalesces two placements into one: neither path may
        // drop the engine label.
        let label = "WhisperKit Progressive Draft"
        let entryID = UUID()
        let domain = try Self.domain([
            Self.entry(id: entryID, 30, 150, "spanning", recognitionSource: label)
        ])
        let projection = try Self.projected(
            clips: [
                Self.clip(id: "c1", order: 0, timeline: 0..<60, source: 0..<60),
                Self.clip(id: "c2", order: 1, timeline: 60..<300, source: 60..<300)
            ],
            domains: [Self.sourceKey: domain]
        )
        #expect(projection.subtitles.allSatisfy { $0.recognitionSource == label })
        let segments = NLESourceSubtitleProjection.subtitleSegments(for: projection)
        #expect(!segments.isEmpty)
        #expect(segments.allSatisfy { $0.source == label })
    }

    @Test("A user text edit through the overlay keeps the recognizer label")
    func recognizerLabelSurvivesOverlayEdit() throws {
        let label = "Apple Speech (ko-KR)"
        let entryID = UUID()
        let raw = Self.entry(id: entryID, 30, 60, "raw", recognitionSource: label)
        let domain = try Self.domain([raw])
        let overlay = NLESourceSubtitleOverlay()
            .applyingEdit(raw.updatingText("edited by hand"))
        let projection = try Self.projected(
            clips: [Self.clip(id: "c1", order: 0, timeline: 0..<300, source: 0..<300)],
            domains: [Self.sourceKey: domain],
            overlays: [Self.sourceKey: overlay]
        )
        let segments = NLESourceSubtitleProjection.subtitleSegments(for: projection)
        #expect(segments.map(\.text) == ["edited by hand"])
        #expect(segments.map(\.source) == [label])
    }

    @Test("The recognizer label round-trips through the persisted asset encoding")
    func recognizerLabelRoundTripsThroughCoding() throws {
        let label = "Apple Speech (ko-KR)"
        let original = Self.entry(30, 60, "one", recognitionSource: label)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(NLESourceSubtitleEntry.self, from: data)
        #expect(decoded.recognitionSource == label)
        #expect(decoded == original)
        // An asset written before the field existed still decodes.
        var object = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        object.removeValue(forKey: "recognition_source")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let legacy = try JSONDecoder().decode(NLESourceSubtitleEntry.self, from: legacyData)
        #expect(legacy.recognitionSource == nil)
    }
}
