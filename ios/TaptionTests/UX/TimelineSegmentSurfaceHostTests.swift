import CoreGraphics
import CoreText
import Foundation
import QuartzCore
import Testing
import UIKit

@testable import Taption

/// GPU vector subtitle pinch regressions. Segment bounds must be reprojected
/// live while glyph and arrow transforms remain fixed in screen space.
@MainActor
struct TimelineSegmentSurfaceHostTests {
    @Test func clipEditTopologyShowsSplitIDsAndSurvivesStaleReconciliationUntilCancel() {
        let original = SubtitleSegment(index: 1, start: 0, end: 2, text: "one two")
        let split = [SubtitleSegment(index: 1, start: 0, end: 1, text: "one"),
                     SubtitleSegment(index: 2, start: 1, end: 2, text: "two")]
        let canonical = TimelineSnapshot.build(documentVersion: 1, subtitles: [original],
                                               clips: [], totalFrames: 120, fps: 30)
        let topology = SubtitleTimelineClipEditTopology(
            id: UUID(), canonicalRevision: 1,
            snapshot: .build(documentVersion: 1, subtitles: split, clips: [], totalFrames: 120, fps: 30),
            subtitles: split,
            sourceSubtitleIDBySegmentID: Dictionary(uniqueKeysWithValues: split.map { ($0.id, original.id) }))
        let host = TimelineSegmentSurfaceHostUIView(frame: CGRect(x: 0, y: 0, width: 800, height: 80))
        host.configure(config(subtitleFill: .systemBlue))
        let input = TimelineFrameInput(playheadTime: 0, playheadFrame: 0,
                                       contentOffsetX: 400, contentWidth: 800,
                                       viewportWidth: 800, isPlaying: false)
        host.applyFrame(snapshot: canonical, frameInput: input,
                        committedSubtitleRevision: 1, canonicalSubtitleRevision: 1)
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(broker)
        let rejected = broker.publishLive(
            phase: .changed, replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topology.id,
            orderedFrameRangeSegmentIDs: split.map(\.id),
            orderedFrameRanges: [.init(startFrame: 30, endFrame: 60)],
            frameRanges: [:], clipEditTopology: topology)
        #expect(!rejected.allMountedConsumersApplied)
        #expect(host.frameRangeForTesting(segmentID: original.id) == .init(startFrame: 0, endFrame: 60))
        #expect(host.frameRangeForTesting(segmentID: split[0].id) == nil)
        // Neither an orphaned visible row nor an invisible extra owner may
        // replace the current packet. Multiple pieces sharing one owner are valid.
        for sourceMap in [
            [:],
            [split[0].id: original.id],
            [split[0].id: original.id, UUID(): original.id],
            [split[0].id: original.id, split[1].id: original.id, UUID(): original.id]
        ] as [[UUID: UUID]] {
            let invalidTopology = SubtitleTimelineClipEditTopology(
                id: topology.id, canonicalRevision: topology.canonicalRevision,
                snapshot: topology.snapshot, subtitles: split,
                sourceSubtitleIDBySegmentID: sourceMap)
            let receipt = broker.publishLive(
                phase: .changed, replacesAllFrameRanges: true,
                orderedFrameRangeTopologyID: topology.id,
                orderedFrameRangeSegmentIDs: split.map(\.id),
                orderedFrameRanges: [.init(startFrame: 30, endFrame: 60), .init(startFrame: 0, endFrame: 30)],
                presentationOrderRowOffsets: [1, 0], presentationPrefixMaximumEndFrames: [30, 60],
                presentationSubtitleFrameRuns: [0...60], frameRanges: [:], clipEditTopology: invalidTopology)
            #expect(!receipt.allMountedConsumersApplied)
            #expect(host.frameRangeForTesting(segmentID: original.id) == .init(startFrame: 0, endFrame: 60))
            #expect(host.frameRangeForTesting(segmentID: split[0].id) == nil)
        }
        let result = broker.publishLive(
            phase: .changed, replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topology.id,
            orderedFrameRangeSegmentIDs: split.map(\.id),
            orderedFrameRanges: [.init(startFrame: 30, endFrame: 60), .init(startFrame: 0, endFrame: 30)],
            presentationOrderRowOffsets: [1, 0], presentationPrefixMaximumEndFrames: [30, 60],
            presentationSubtitleFrameRuns: [0...60], frameRanges: [:], clipEditTopology: topology)
        #expect(result.allMountedConsumersApplied)
        #expect(host.frameRangeForTesting(segmentID: split[0].id) == .init(startFrame: 30, endFrame: 60))
        host.applyFrame(snapshot: canonical, frameInput: input,
                        committedSubtitleRevision: 1, canonicalSubtitleRevision: 1)
        #expect(host.frameRangeForTesting(segmentID: split[0].id) == .init(startFrame: 30, endFrame: 60))
        _ = broker.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(host.frameRangeForTesting(segmentID: original.id) == .init(startFrame: 0, endFrame: 60))
        #expect(host.frameRangeForTesting(segmentID: split[0].id) == nil)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @MainActor
    private final class RetainedSurfaceProbe:
        TimelinePinchRetainedSurfaceParticipant {
        let timelinePinchSurfaceRole: String
        private(set) var timelinePinchPresentedProjectFrame = -1
        private(set) var timelinePinchAppliedScaleX: CGFloat = 1
        private(set) var timelinePinchPreparedContentWidth: CGFloat = 1_000
        private(set) var timelinePinchPreparedTotalFrames = 1_000
        private(set) var timelinePinchIsCommitMaterializationReady = false
        private(set) var beginCount = 0
        private(set) var commitCount = 0

        init(role: String = "probe_retained") {
            timelinePinchSurfaceRole = role
        }

        func beginTimelinePinchPresentation() {
            beginCount += 1
            timelinePinchIsCommitMaterializationReady = false
        }

        func applyTimelinePinchPresentation(
            scaleX: CGFloat,
            projectFrame: Int
        ) {
            timelinePinchAppliedScaleX = scaleX
            timelinePinchPresentedProjectFrame = projectFrame
        }

        func finishTimelinePinchPresentation(
            scaleX: CGFloat,
            projectFrame: Int
        ) {
            applyTimelinePinchPresentation(
                scaleX: scaleX,
                projectFrame: projectFrame
            )
            timelinePinchIsCommitMaterializationReady = false
        }

        func materialize(
            projectFrame: Int,
            contentWidth: CGFloat,
            totalFrames: Int
        ) {
            timelinePinchPresentedProjectFrame = projectFrame
            timelinePinchPreparedContentWidth = contentWidth
            timelinePinchPreparedTotalFrames = totalFrames
            timelinePinchIsCommitMaterializationReady = true
        }

        func commitTimelinePinchMaterializedPresentation() {
            commitCount += 1
            timelinePinchAppliedScaleX = 1
            timelinePinchIsCommitMaterializationReady = false
        }

        func cancelTimelinePinchPresentation() {
            timelinePinchIsCommitMaterializationReady = false
        }
    }

    @MainActor
    private final class GeometrySurfaceProbe:
        TimelinePinchGeometrySurfaceParticipant {
        let timelinePinchGeometrySurfaceRole = "probe_geometry"
        let timelinePinchVisibleNodeCount = 1
        let timelinePinchFixedTextNodeCount = 1
        let timelinePinchFixedArrowNodeCount = 2
        private(set) var timelinePinchGeometryProjectFrame = -1
        private(set) var timelinePinchGeometryScaleX: CGFloat = 1
        private(set) var beginScales: [CGFloat] = []
        private(set) var resetCount = 0

        func beginTimelinePinchGeometry(
            scaleX: CGFloat,
            projectFrame: Int
        ) {
            beginScales.append(scaleX)
            applyTimelinePinchGeometry(
                scaleX: scaleX,
                projectFrame: projectFrame
            )
        }

        func applyTimelinePinchGeometry(
            scaleX: CGFloat,
            projectFrame: Int
        ) {
            timelinePinchGeometryScaleX = scaleX
            timelinePinchGeometryProjectFrame = projectFrame
        }

        func finishTimelinePinchGeometry(
            scaleX: CGFloat,
            projectFrame: Int
        ) {
            applyTimelinePinchGeometry(
                scaleX: scaleX,
                projectFrame: projectFrame
            )
        }

        func resetTimelinePinchGeometry() {
            resetCount += 1
            timelinePinchGeometryScaleX = 1
        }
    }

    /// Shipping canonical subtitle ink: `palette.primaryText` is never pure
    /// white (`0xF6F4EE`-class) and the retained node applies it at 0.90, so
    /// over the black whole-move replacement it composites to a light gray.
    /// That is the exact colour the owner reports on line 2.
    ///
    /// Any whole-move whiteness assertion made against a `.white` canonical
    /// colour is a tautology: the leaked value and the required value are the
    /// same pixel, so the test passes whether or not the live-move style was
    /// applied at all. Keep this distinct from white.
    static let canonicalGrayInk = UIColor(
        red: 0.965, green: 0.957, blue: 0.933, alpha: 0.90
    )
    static let subtitleMoveFill = UIColor(
        red: 0.060, green: 0.070, blue: 0.080, alpha: 1
    )
    static let subtitleMoveText = UIColor(
        red: 0.920, green: 0.940, blue: 0.960, alpha: 1
    )

    private func config(
        subtitleFill: UIColor,
        selectedSegmentID: UUID? = nil,
        sourceName: String = "",
        transitionGeneration: UInt64 = 0,
        textColor: UIColor = TimelineSegmentSurfaceHostTests.canonicalGrayInk,
        displayScale: CGFloat = 2,
        gapActiveTextColor: UIColor = .systemRed,
        gapInactiveTextColor: UIColor = .darkGray,
        gapSelectedFillColor: UIColor = .systemPurple,
        gapInactiveStrokeColor: UIColor = .black,
        arrowSelectedFillColor: UIColor = .systemYellow,
        arrowIdleFillColor: UIColor = .lightGray
    ) -> TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: subtitleFill,
            selectedFillColor: .systemBlue,
            selectedGapFillColor: gapSelectedFillColor,
            inactiveStrokeColor: .gray,
            gapInactiveStrokeColor: gapInactiveStrokeColor,
            selectedStrokeColor: .cyan,
            textColor: textColor,
            subtitleMoveFillColor: Self.subtitleMoveFill,
            subtitleMoveTextColor: Self.subtitleMoveText,
            gapTextColor: gapActiveTextColor,
            gapInactiveTextColor: gapInactiveTextColor,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: arrowSelectedFillColor,
            arrowIdleFillColor: arrowIdleFillColor,
            arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
            fontSize: 15,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 6,
            displayScale: displayScale,
            sourceName: sourceName,
            selectedSegmentID: selectedSegmentID,
            editorModeTransitionGenerationDiagnostic: transitionGeneration
        )
    }

    @Test func selectedGapAndSubtitleUseActiveAffordanceColorsWithoutGeometryRebuild() throws {
        let gapID = UUID()
        let subtitleID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: gapID,
                    startFrame: 0,
                    endFrame: 100,
                    isGap: true,
                    text: ""
                ),
                .init(
                    id: subtitleID,
                    startFrame: 100,
                    endFrame: 300,
                    isGap: false,
                    text: "Subtitle"
                )
            ],
            clips: []
        )
        let frameInput = TimelineFrameInput(
            playheadTime: 30,
            playheadFrame: 900,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 1_000,
            isPlaying: false
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 1_000, height: 80)
        )

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: gapID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let activeGapStyle = try #require(
            host.presentedTextLineStylesForTesting(segmentID: gapID).first
        )
        #expect(activeGapStyle.color == UIColor.systemRed.cgColor)

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: subtitleID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let inactiveGapStyle = try #require(
            host.presentedTextLineStylesForTesting(segmentID: gapID).first
        )
        #expect(inactiveGapStyle.color == UIColor.darkGray.cgColor)
        let selectedArrows = try #require(
            host.arrowFillColorsForTesting(segmentID: subtitleID)
        )
        #expect(selectedArrows.start == UIColor.systemYellow.cgColor)
        #expect(selectedArrows.end == UIColor.systemYellow.cgColor)

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: nil))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let idleArrows = try #require(
            host.arrowFillColorsForTesting(segmentID: subtitleID)
        )
        // SEGPRO1205: an idle segment keeps its handle layers but paints
        // nothing there; only the highlighted segment shows handles.
        #expect(idleArrows.start == UIColor.clear.cgColor)
        #expect(idleArrows.end == UIColor.clear.cgColor)
    }

    @Test func idleSegmentHidesHandlesShowsSpeakerStripeAndDashesSilence() throws {
        let gapID = UUID()
        let subtitleID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: gapID,
                    startFrame: 0,
                    endFrame: 100,
                    isGap: true,
                    text: ""
                ),
                .init(
                    id: subtitleID,
                    startFrame: 100,
                    endFrame: 300,
                    isGap: false,
                    text: "Subtitle",
                    speakerColorHex: "#FF8800"
                )
            ],
            clips: []
        )
        let frameInput = TimelineFrameInput(
            playheadTime: 30,
            playheadFrame: 900,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 1_000,
            isPlaying: false
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 1_000, height: 80)
        )

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: nil))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let idleFill = try #require(
            host.arrowFillColorsForTesting(segmentID: subtitleID)
        )
        let idleStroke = try #require(
            host.arrowStrokeColorsForTesting(segmentID: subtitleID)
        )
        #expect(idleFill.start == UIColor.clear.cgColor)
        #expect(idleFill.end == UIColor.clear.cgColor)
        #expect(idleStroke.start == UIColor.clear.cgColor)
        #expect(idleStroke.end == UIColor.clear.cgColor)
        let idleStripe = try #require(
            host.speakerStripeForTesting(segmentID: subtitleID)
        )
        #expect(!idleStripe.isHidden)
        #expect(
            idleStripe.color
                == SubtitleSegmentVisualContract.speakerColor(hex: "#FF8800")
        )
        #expect(
            try #require(host.speakerStripeForTesting(segmentID: gapID)).isHidden
        )
        #expect(
            host.bodyOutlineDashPatternForTesting(segmentID: gapID)
                == SubtitleSegmentVisualContract.silenceOutlineLayerDashPattern
        )
        #expect(
            host.bodyOutlineDashPatternForTesting(segmentID: subtitleID) == nil
        )

        host.configure(
            config(subtitleFill: .systemBlue, selectedSegmentID: subtitleID)
        )
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let selectedFill = try #require(
            host.arrowFillColorsForTesting(segmentID: subtitleID)
        )
        let selectedStroke = try #require(
            host.arrowStrokeColorsForTesting(segmentID: subtitleID)
        )
        #expect(selectedFill.start == UIColor.systemYellow.cgColor)
        #expect(selectedStroke.start != UIColor.clear.cgColor)
        #expect(
            try #require(
                host.speakerStripeForTesting(segmentID: subtitleID)
            ).isHidden
        )

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: gapID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        #expect(host.bodyOutlineDashPatternForTesting(segmentID: gapID) == nil)
    }

    @Test func segmentProLookContractRules() {
        #expect(
            !SubtitleSegmentVisualContract.paintsBoundaryHandle(
                isHighlighted: false,
                isLiveMove: false
            )
        )
        #expect(
            SubtitleSegmentVisualContract.paintsBoundaryHandle(
                isHighlighted: true,
                isLiveMove: false
            )
        )
        #expect(
            SubtitleSegmentVisualContract.paintsBoundaryHandle(
                isHighlighted: false,
                isLiveMove: true
            )
        )
        func stripe(width: CGFloat, dense: Bool = false) -> Bool {
            SubtitleSegmentVisualContract.showsSpeakerStripe(
                hasSpeakerColor: true,
                isGap: false,
                isHighlighted: false,
                isLiveMove: false,
                usesDenseLine: dense,
                segmentWidth: width
            )
        }
        #expect(stripe(width: 40))
        #expect(!stripe(width: 40, dense: true))
        #expect(
            !stripe(
                width: SubtitleSegmentVisualContract
                    .speakerStripeMinimumSegmentWidth - 1
            )
        )
        #expect(SubtitleSegmentVisualContract.speakerColor(hex: nil) == nil)
        #expect(SubtitleSegmentVisualContract.speakerColor(hex: "zzzzzz") == nil)
        #expect(SubtitleSegmentVisualContract.speakerColor(hex: "FF8800") != nil)

        // The end-cap stays inside its fixed box and hugs the asked side.
        let box = CGRect(x: 0, y: 0, width: 24, height: 24)
        let hugging = SubtitleSegmentVisualContract.boundaryHandlePath(
            edge: .start,
            hugsMinX: true,
            in: box
        ).boundingBoxOfPath
        let mirrored = SubtitleSegmentVisualContract.boundaryHandlePath(
            edge: .start,
            hugsMinX: false,
            in: box
        ).boundingBoxOfPath
        #expect(box.insetBy(dx: -0.01, dy: -0.01).contains(hugging))
        #expect(box.insetBy(dx: -0.01, dy: -0.01).contains(mirrored))
        #expect(abs(hugging.minX - box.minX) < 0.01)
        #expect(abs(mirrored.maxX - box.maxX) < 0.01)
    }

    private static func fontWeight(_ font: UIFont) -> UIFont.Weight {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let raw = traits?[.weight] as? CGFloat ?? 0
        return UIFont.Weight(rawValue: raw)
    }

    /// UXD015H cue 3 (WCAG 1.4.1): the retained gap "+" changes weight with
    /// the active state, from the same policy the SwiftUI tile reads, and the
    /// node and glyph frames do not move.
    @Test func gapPlusActiveStateChangesWeightFromSharedPolicyWithoutGeometryChange() throws {
        let gapID = UUID()
        let subtitleID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(id: gapID, startFrame: 0, endFrame: 100, isGap: true, text: ""),
                .init(id: subtitleID, startFrame: 100, endFrame: 300, isGap: false, text: "Subtitle")
            ],
            clips: []
        )
        let frameInput = TimelineFrameInput(
            playheadTime: 30,
            playheadFrame: 900,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 1_000,
            isPlaying: false
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 1_000, height: 80)
        )

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: gapID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let active = try #require(host.lineTextFontForTesting(segmentID: gapID))

        host.configure(config(subtitleFill: .systemBlue, selectedSegmentID: subtitleID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let inactive = try #require(host.lineTextFontForTesting(segmentID: gapID))

        let activeWeight = TimelineSilenceAddGlyphCuePolicy.weight(isActive: true)
        let inactiveWeight = TimelineSilenceAddGlyphCuePolicy.weight(isActive: false)
        #expect(activeWeight == .bold)
        #expect(inactiveWeight == .light)
        let activeRaw = Self.fontWeight(active.font).rawValue
        let inactiveRaw = Self.fontWeight(inactive.font).rawValue
        #expect(abs(activeRaw - activeWeight.uiFontWeight.rawValue) < 0.01)
        #expect(abs(inactiveRaw - inactiveWeight.uiFontWeight.rawValue) < 0.01)
        // Discriminating case: the two states must not draw the same weight.
        #expect(abs(activeRaw - inactiveRaw) > 0.3)
        #expect(active.font.pointSize == inactive.font.pointSize)
        #expect(active.rootFrame == inactive.rootFrame)
        #expect(active.textFrame == inactive.textFrame)
    }

    /// UXD015H cue 5 (WCAG 1.4.1): each marker kind draws a distinct pennant
    /// and memo dot from `TimelineMarkerKindCuePolicy` inside the unchanged
    /// 14x16 retained marker box.
    @Test func clipMidlineMarkerKindsDrawSharedPolicyShapesInsideUnchangedBox() throws {
        let kinds = TimelineMarkerContentKind.allCases
        let markers = kinds.enumerated().map { index, kind in
            TimelineClipSurfaceMidlineMarker(
                id: "marker-\(kind.rawValue)",
                frame: 100 + index * 60,
                color: .systemRed,
                contentKind: kind
            )
        }
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: markers))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)

        var pennantBoxes: [TimelineMarkerContentKind: CGRect] = [:]
        for marker in markers {
            let cue = try #require(host.midlineMarkerKindCueForTesting(id: marker.id))
            let policy = TimelineMarkerKindCuePolicy.cue(for: marker.contentKind)
            let expectedPath = TimelineMarkerKindCuePolicy.pennantPath(
                for: marker.contentKind,
                in: CGRect(x: 4, y: 2, width: 8, height: 7)
            )
            #expect(cue.kind == marker.contentKind)
            #expect(cue.pennantPath == expectedPath)
            #expect(cue.showsMemoDot == policy.showsMemoDot)
            #expect(cue.rootBounds.size == CGSize(width: 14, height: 16))
            pennantBoxes[marker.contentKind] = cue.pennantPath?.boundingBoxOfPath
        }
        // Discriminating case: every kind differs by shape or dot.
        let distinct = Set(kinds.map { kind -> String in
            let cue = TimelineMarkerKindCuePolicy.cue(for: kind)
            return "\(cue.pennant)-\(cue.showsChapterSquare)-\(cue.showsMemoDot)"
        })
        #expect(distinct.count == kinds.count)
        let triangle = TimelineMarkerKindCuePolicy.pennantPath(
            for: .unannotated, in: CGRect(x: 4, y: 2, width: 8, height: 7)
        )
        let banner = TimelineMarkerKindCuePolicy.pennantPath(
            for: .chapter, in: CGRect(x: 4, y: 2, width: 8, height: 7)
        )
        #expect(triangle != banner)
        #expect(!triangle.contains(CGPoint(x: 11.5, y: 2.5)))
        #expect(banner.contains(CGPoint(x: 11.5, y: 2.5)))
        // The memo dot stays inside the marker box.
        let dot = try #require(TimelineMarkerKindCuePolicy.memoDotRect(
            for: .memo,
            belowPennant: CGRect(x: 4, y: 2, width: 8, height: 7),
            diameter: 3
        ))
        #expect(CGRect(x: 0, y: 0, width: 14, height: 16).contains(dot))
        #expect(TimelineMarkerKindCuePolicy.memoDotRect(
            for: .chapter,
            belowPennant: CGRect(x: 4, y: 2, width: 8, height: 7),
            diameter: 3
        ) == nil)
        #expect(pennantBoxes.count == kinds.count)
    }

    @Test func playheadContainedGapUsesSubtitleHighlightOutline() throws {
        let gapID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [
                .init(
                    id: gapID,
                    startFrame: 100,
                    endFrame: 200,
                    isGap: true,
                    text: ""
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 600, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 5,
                playheadFrame: 150,
                contentOffsetX: 0,
                contentWidth: 600,
                viewportWidth: 600,
                isPlaying: false
            )
        )

        #expect(host.isHighlightedForTesting(segmentID: gapID))
        let outline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: gapID)
        )
        #expect(outline.strokeColor == UIColor.cyan.cgColor)
        #expect(
            outline.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
    }

    @Test func playheadLeavingGapRestoresIdleGapOutlineColorAndWidth() throws {
        let gapID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [
                .init(
                    id: gapID,
                    startFrame: 100,
                    endFrame: 200,
                    isGap: true,
                    text: ""
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 600, height: 80)
        )
        host.configure(
            config(
                subtitleFill: .systemBlue,
                gapInactiveStrokeColor: .black
            )
        )

        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 5,
                playheadFrame: 150,
                contentOffsetX: 0,
                contentWidth: 600,
                viewportWidth: 600,
                isPlaying: false
            )
        )
        let highlightedOutline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: gapID)
        )
        #expect(
            host.bodyFillColorForTesting(segmentID: gapID)
                == UIColor.systemPurple.cgColor
        )
        #expect(highlightedOutline.strokeColor == UIColor.cyan.cgColor)
        #expect(
            highlightedOutline.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )

        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 50,
                contentOffsetX: 0,
                contentWidth: 600,
                viewportWidth: 600,
                isPlaying: false
            )
        )

        #expect(!host.isHighlightedForTesting(segmentID: gapID))
        #expect(
            host.bodyFillColorForTesting(segmentID: gapID)
                == UIColor.darkGray.cgColor
        )
        let idleOutline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: gapID)
        )
        #expect(idleOutline.strokeColor == UIColor.black.cgColor)
        #expect(
            idleOutline.lineWidth
                == SubtitleSegmentVisualContract.segmentOutlineWidth
        )
    }

    @Test func gapReorderUsesMoveChromeThenReturnsToPlayheadHighlight() throws {
        let gapID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: gapID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: true,
                    text: ""
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 300,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        #expect(host.isHighlightedForTesting(segmentID: gapID))
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                gapID: SubtitleBoundaryFrameRange(
                    startFrame: 500,
                    endFrame: 700
                )
            ],
            selectedSegmentID: gapID,
            sharpSegmentIDs: [gapID]
        )

        #expect(host.usesExclusiveReorderPresentationForTesting(segmentID: gapID))
        #expect(host.frameRangeForTesting(segmentID: gapID) ==
            SubtitleBoundaryFrameRange(startFrame: 500, endFrame: 700))
        #expect(
            host.bodyFillColorForTesting(segmentID: gapID)
                == Self.subtitleMoveFill.cgColor
        )
        let moveStyle = try #require(
            host.livePreviewStyleForTesting(segmentID: gapID)
        )
        #expect(moveStyle.kind == .segmentReorder)
        #expect(moveStyle.strokeColor == UIColor.systemRed.cgColor)
        let movingPlusStyles = host.presentedTextLineStylesForTesting(
            segmentID: gapID
        )
        #expect(!movingPlusStyles.isEmpty)
        #expect(
            movingPlusStyles.allSatisfy {
                $0.color == Self.subtitleMoveText.cgColor
            }
        )

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(host.frameRangeForTesting(segmentID: gapID) ==
            SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 400))
        #expect(host.isHighlightedForTesting(segmentID: gapID))
        let restoredOutline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: gapID)
        )
        #expect(restoredOutline.strokeColor == UIColor.cyan.cgColor)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func updatedHostRefreshesExclusiveTransitionGeneration() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let outgoingHost = TimelineSegmentSurfaceHostUIView()
        let incomingHost = TimelineSegmentSurfaceHostUIView()

        outgoingHost.configure(
            config(subtitleFill: .systemBlue, transitionGeneration: 1)
        )
        outgoingHost.bindCommittedSubtitlePresentationCoordinator(coordinator)
        incomingHost.configure(
            config(subtitleFill: .systemBlue, transitionGeneration: 2)
        )
        incomingHost.bindCommittedSubtitlePresentationCoordinator(coordinator)

        #expect(outgoingHost.isHidden)
        #expect(!incomingHost.isHidden)

        outgoingHost.configure(
            config(subtitleFill: .systemBlue, transitionGeneration: 3)
        )

        #expect(!outgoingHost.isHidden)
        #expect(incomingHost.isHidden)
        outgoingHost.bindCommittedSubtitlePresentationCoordinator(nil)
        incomingHost.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func bodyReorderReplacesCanonicalBodyWithOneBlackWhitePreview() throws {
        let movingID = UUID()
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "Only the moving subtitle remains"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 300,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 500,
                    endFrame: 700
                )
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.visibleNodeCount == 1)
        #expect(host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.frameRangeForTesting(segmentID: movingID) ==
            SubtitleBoundaryFrameRange(startFrame: 500, endFrame: 700))
        #expect(host.usesExclusiveReorderPresentationForTesting(segmentID: movingID))
        #expect(!host.sourceGhostIsVisibleForTesting)

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(host.frameRangeForTesting(segmentID: movingID) ==
            SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 400))
        #expect(host.fixedArrowNodeCount == 2)
        #expect(!host.usesExclusiveReorderPresentationForTesting(segmentID: movingID))
        #expect(host.isHighlightedForTesting(segmentID: movingID))
        #expect(
            try #require(host.bodyOutlineStyleForTesting(segmentID: movingID))
                .strokeColor == UIColor.cyan.cgColor
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func lowZoomMoveMasksCanonicalDensityStripAtSource() throws {
        let segmentIDs = (0..<240).map { _ in UUID() }
        let segments = segmentIDs.enumerated().map { index, id in
            TimelineSnapshot.Segment(
                id: id,
                startFrame: index * 10,
                endFrame: index * 10 + 8,
                isGap: false,
                text: "Dense \(index)"
            )
        }
        let movingID = segmentIDs[120]
        let snapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 2_400,
            fps: 30,
            segments: segments,
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 120, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 120,
                viewportWidth: 120,
                isPlaying: false
            )
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 1_600, endFrame: 1_608)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.densityStripHasVisibilityMaskForTesting)
        #expect(
            host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 1
        )
        #expect(host.bodyTextOpacityForTesting(segmentID: movingID)?.bodyOutline == 0)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:]
        )
        #expect(!host.densityStripHasVisibilityMaskForTesting)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func densityStripKeepsSelectedArrowPairStableDuringOffsetOnlyPan() throws {
        let segmentIDs = (0..<700).map { _ in UUID() }
        let selectedID = segmentIDs[350]
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 7_000,
            fps: 30,
            segments: segmentIDs.enumerated().map { index, id in
                .init(
                    id: id,
                    startFrame: index * 10,
                    endFrame: index * 10 + 8,
                    isGap: false,
                    text: "Dense \(index)"
                )
            },
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: selectedID
            )
        )

        for offset: CGFloat in [0, -0.37, -1, -8] {
            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: 0,
                    playheadFrame: 0,
                    contentOffsetX: offset,
                    contentWidth: 400,
                    viewportWidth: 400,
                    isPlaying: false
                )
            )
            #expect(host.densityStripIsPresentedForTesting)
            #expect(host.fixedArrowNodeCount == 2)
        }

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .boundaryTrim,
            activeBoundaryEdge: .end,
            frameRanges: [
                selectedID: .init(startFrame: 3_500, endFrame: 3_512)
            ],
            selectedSegmentID: selectedID
        )
        let retained = try #require(
            host.boundaryArrowVisibilityForTesting(segmentID: selectedID)
        )
        #expect(retained.showsStartArrow)
        #expect(!retained.showsEndArrow)
        #expect(host.activeBoundaryArrowCountForTesting == 1)
        #expect(host.fixedArrowNodeCount == 2)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: selectedID
        )
        #expect(host.activeBoundaryArrowCountForTesting == 2)
        #expect(host.fixedArrowNodeCount == 2)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func lowZoomMoveMergesOverlappingCanonicalMaskRangesOnce() {
        let segmentIDs = (0..<240).map { _ in UUID() }
        var segments = segmentIDs.enumerated().map { index, id in
            TimelineSnapshot.Segment(
                id: id,
                startFrame: index * 10,
                endFrame: index * 10 + 8,
                isGap: false,
                text: "Dense \(index)"
            )
        }
        let firstID = segmentIDs[120]
        let secondID = segmentIDs[121]
        segments[120] = .init(
            id: firstID,
            startFrame: 1_200,
            endFrame: 1_215,
            isGap: false,
            text: "Overlapping A"
        )
        segments[121] = .init(
            id: secondID,
            startFrame: 1_210,
            endFrame: 1_225,
            isGap: false,
            text: "Overlapping B"
        )
        let snapshot = TimelineSnapshot(
            documentVersion: 3,
            totalFrames: 2_400,
            fps: 30,
            segments: segments,
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 120, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 120,
                viewportWidth: 120,
                isPlaying: false
            )
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                firstID: .init(startFrame: 1_600, endFrame: 1_615),
                secondID: .init(startFrame: 1_615, endFrame: 1_630)
            ],
            wholeSegmentMoveReplacementSegmentIDs: [firstID, secondID]
        )

        #expect(
            host.densityStripHiddenFrameRangesForTesting
                == [1_200 ... 1_225]
        )
        let initialBuildCount =
            host.densityStripHiddenRangeBuildCountForTesting

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                firstID: .init(startFrame: 1_620, endFrame: 1_635),
                secondID: .init(startFrame: 1_635, endFrame: 1_650)
            ],
            wholeSegmentMoveReplacementSegmentIDs: [firstID, secondID]
        )

        #expect(
            host.densityStripHiddenRangeBuildCountForTesting
                == initialBuildCount
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func bodyReorderMovesCrossedNeighbourLiveAndCancellationRestoresABC() throws {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(id: a, startFrame: 0, endFrame: 100, isGap: false, text: "A"),
                .init(id: b, startFrame: 100, endFrame: 200, isGap: false, text: "B current"),
                .init(id: c, startFrame: 200, endFrame: 300, isGap: false, text: "C")
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 900,
                viewportWidth: 900,
                isPlaying: false
            )
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let canonicalAStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: a)
        )
        let canonicalBStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: b)
        )
        let canonicalCStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: c)
        )
        #expect(canonicalAStyle.bodyOutline > 0)
        #expect(canonicalBStyle.bodyOutline > 0)
        #expect(canonicalCStyle.bodyOutline > 0)

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                b: SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 300),
                c: SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200)
            ],
            selectedSegmentID: b,
            sharpSegmentIDs: [b, c]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.visibleNodeCount == 3)
        #expect(host.frameRangeForTesting(segmentID: a) ==
            SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 100))
        #expect(host.frameRangeForTesting(segmentID: b) ==
            SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 300))
        #expect(host.frameRangeForTesting(segmentID: c) ==
            SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200))
        #expect(
            host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 1
        )
        let movingPreviewStyle = try #require(
            host.livePreviewStyleForTesting(segmentID: b)
        )
        let crossedPreviewStyle = try #require(
            host.livePreviewStyleForTesting(segmentID: c)
        )
        #expect(movingPreviewStyle.kind == .segmentReorder)
        #expect(crossedPreviewStyle.kind == .none)
        #expect(crossedPreviewStyle.dashPattern.isEmpty)
        #expect(crossedPreviewStyle.shadowOpacity == 0)
        #expect(!crossedPreviewStyle.hasPinnedShadowPath)
        let liveAStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: a)
        )
        let liveBStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: b)
        )
        let liveCStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: c)
        )
        #expect(liveAStyle.bodyOutline > 0)
        #expect(liveBStyle.bodyOutline == 0)
        #expect(liveCStyle.bodyOutline > 0)
        #expect(host.usesExclusiveReorderPresentationForTesting(segmentID: b))
        #expect(!host.usesExclusiveReorderPresentationForTesting(segmentID: c))
        let liveSelectedDiamond = try #require(
            host.diamondSelectionStateForTesting(segmentID: b)
        )
        #expect(liveSelectedDiamond.visibleDiamondCount == 4)
        #expect(
            liveSelectedDiamond.zPosition
                == SubtitleSegmentVisualContract.activeHandleZ
        )
        #expect(try #require(
            host.diamondSelectionStateForTesting(segmentID: c)
        ).visibleDiamondCount == 0)
        #expect(!host.sourceGhostIsVisibleForTesting)

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(host.frameRangeForTesting(segmentID: a) ==
            SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 100))
        #expect(host.frameRangeForTesting(segmentID: b) ==
            SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200))
        #expect(host.frameRangeForTesting(segmentID: c) ==
            SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 300))
        let restoredBStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: b)
        )
        let restoredCStyle = try #require(
            host.bodyTextOpacityForTesting(segmentID: c)
        )
        #expect(restoredBStyle.bodyOutline > 0)
        #expect(restoredCStyle.bodyOutline > 0)
        #expect(
            host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 0
        )
        #expect(!host.usesExclusiveReorderPresentationForTesting(segmentID: b))
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Owner 00.00.29 (30): the replacement body/outline is correct but every
    /// wrapped line below line 0 rendered in canonical gray. Line 0 and every
    /// overflow line share one live-move style, in the live packet and across
    /// every regeneration that can land while the packet is still live.
    ///
    /// Owner 00.00.33 (34) re-report: this test shipped with a `.white`
    /// canonical `textColor`, so "every line is white" held whether or not the
    /// live-move style was ever applied — it could not fail. It now runs on
    /// `canonicalGrayInk`, and the first assertion below states that the
    /// canonical colour really is distinct from white, so the whiteness checks
    /// carry information.
    @Test func bodyReorderKeepsMovingLinesThemedAndCrossedLinesCanonicalAcrossRegenerations() throws {
        #expect(
            Self.canonicalGrayInk.cgColor != Self.subtitleMoveText.cgColor,
            "the fixture must be able to observe a canonical-colour leak"
        )
        let movingID = UUID()
        let neighbourID = UUID()
        let wrappedText = "나이가 많은 우리 부모들이 다 이걸 하라고 하는 거 보면"
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: wrappedText
                ),
                .init(
                    id: neighbourID,
                    startFrame: 500,
                    endFrame: 700,
                    isGap: false,
                    text: "되지만 일단 참고한다"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        let frameInput = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 300,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 800,
            isPlaying: false
        )
        host.applyFrame(snapshot: canonicalSnapshot, frameInput: frameInput)
        // The bug only exists for blocks that actually grow overflow layers.
        #expect(host.presentedTextLinesForTesting(segmentID: movingID).count >= 2)

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        func expectMovingThemedAndCrossedCanonical(_ stage: Comment) {
            let movingStyles = host.presentedTextLineStylesForTesting(
                segmentID: movingID
            )
            #expect(movingStyles.count >= 2, stage)
            #expect(
                movingStyles.allSatisfy {
                    $0.color == Self.subtitleMoveText.cgColor
                        && $0.opacity == SubtitleSegmentVisualContract
                        .sharpSegmentOpacity
                },
                stage
            )
            let crossedStyles = host.presentedTextLineStylesForTesting(
                segmentID: neighbourID
            )
            #expect(!crossedStyles.isEmpty, stage)
            #expect(
                crossedStyles.allSatisfy {
                    $0.color == Self.canonicalGrayInk.cgColor
                        && $0.opacity == SubtitleSegmentVisualContract
                        .sharpSegmentOpacity
                },
                stage
            )
        }

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 500, endFrame: 700),
                neighbourID: .init(startFrame: 200, endFrame: 400)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID, neighbourID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID, neighbourID]
        )
        #expect(summary.allMountedConsumersApplied)
        expectMovingThemedAndCrossedCanonical("live packet")

        // A replacement that crosses the legibility width mid-move hides and
        // then re-shows its overflow lines without a new wrap.
        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 500, endFrame: 512),
                neighbourID: .init(startFrame: 200, endFrame: 212)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID, neighbourID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID, neighbourID]
        )
        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 500, endFrame: 700),
                neighbourID: .init(startFrame: 200, endFrame: 400)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID, neighbourID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID, neighbourID]
        )
        expectMovingThemedAndCrossedCanonical("legibility width round trip")

        // A text-layout generation mid-move re-wraps and can grow new overflow
        // line layers underneath the live packet.
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 300)
        expectMovingThemedAndCrossedCanonical("pinch text-layout generation")
        host.finishTimelinePinchGeometry(scaleX: 1, projectFrame: 300)
        host.resetTimelinePinchGeometry()
        expectMovingThemedAndCrossedCanonical("pinch commit text-layout generation")

        // A configuration generation (theme/selection/mode config) mid-move
        // reconfigures every node while the packet is still live.
        host.configure(
            config(subtitleFill: .systemBlue, selectedSegmentID: movingID)
        )
        expectMovingThemedAndCrossedCanonical("configuration generation")

        // The committed document lands while the packet is still live: this is
        // the exact ordering the owner screenshotted at release.
        let committedSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: neighbourID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "되지만 일단 참고한다"
                ),
                .init(
                    id: movingID,
                    startFrame: 500,
                    endFrame: 700,
                    isGap: false,
                    text: wrappedText
                )
            ],
            clips: []
        )
        host.applyFrame(snapshot: committedSnapshot, frameInput: frameInput)
        expectMovingThemedAndCrossedCanonical("committed document during live packet")

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        host.applyFrame(snapshot: committedSnapshot, frameInput: frameInput)
        // The override is bidirectional: releasing the move must hand every
        // line back to the canonical ink. Without this the whiteness checks
        // above could be satisfied by a node that is simply always white.
        let restoredStyles = host.presentedTextLineStylesForTesting(
            segmentID: movingID
        )
        #expect(restoredStyles.count >= 2)
        #expect(
            restoredStyles.allSatisfy {
                $0.color == Self.canonicalGrayInk.cgColor
            }
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Owner recurrence #4 ("자막 이동 시 두번째 줄 회색"), simulator capture
    /// 2026-08-05 02:56 on the booted iPad Pro: mid-move the moving body
    /// presented line 0 at #FFFFFF and line 1 at #6C6C6C, while the same
    /// gesture's `subtitle_whole_move_retained_layer_audit` reported
    /// `line_paint_white=3, line_paint_other=0` — every line layer really did
    /// hold white at opacity 1.
    ///
    /// The lines were not painted gray, they were OCCLUDED. Overflow line
    /// layers were inserted at `rootLayer` index 0, i.e. UNDER
    /// `livePreviewOutlineLayer`, which carries a filled black drop shadow
    /// (`segmentMoveShadowOpacity` = 0.58) over the body rect during a whole
    /// move: 255 x (1 - 0.58) = 107 ~= the #6C6C6C that was measured. Line 0 is
    /// added above that layer and was never affected, which is exactly why the
    /// symptom is always "the SECOND line".
    ///
    /// `bodyReorderKeepsMovingLinesThemedAndCrossedLinesCanonicalAcrossRegenerations`
    /// above cannot
    /// fail on this: it reads each line's own `foregroundColor`/`opacity`, and
    /// so does the device audit. This test states the missing dimension — every
    /// presented line must composite above the body chrome that can darken it.
    @Test func wholeMoveKeepsEveryWrappedLineAboveTheShadowCastingBodyChrome()
    throws {
        let movingID = UUID()
        let neighbourID = UUID()
        let wrappedText = "나이가 많은 우리 부모들이 다 이걸 하라고 하는 거 보면"
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: wrappedText
                ),
                .init(
                    id: neighbourID,
                    startFrame: 500,
                    endFrame: 700,
                    isGap: false,
                    text: "되지만 일단 참고한다"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        let frameInput = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 300,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 800,
            isPlaying: false
        )
        host.applyFrame(snapshot: canonicalSnapshot, frameInput: frameInput)
        // The defect only exists for blocks that actually grow overflow layers.
        #expect(host.presentedTextLinesForTesting(segmentID: movingID).count >= 2)
        #expect(
            host.presentedTextLinesClearBodyChromeForTesting(
                segmentID: movingID
            ),
            "a resting multi-line block must already own one text z-band"
        )

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        func expectEveryLineClearsBodyChrome(_ stage: Comment) {
            for id in [movingID, neighbourID] {
                #expect(
                    host.presentedTextLinesClearBodyChromeForTesting(
                        segmentID: id
                    ),
                    stage
                )
            }
        }

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 500, endFrame: 700),
                neighbourID: .init(startFrame: 200, endFrame: 400)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID, neighbourID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID, neighbourID]
        )
        #expect(summary.allMountedConsumersApplied)
        expectEveryLineClearsBodyChrome("live packet")

        // A text-layout generation mid-move grows NEW overflow layers while the
        // move packet — and its shadow-casting preview outline — is live. That
        // is the exact ordering that produced the owner's screenshot.
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 300)
        expectEveryLineClearsBodyChrome("pinch text-layout generation")
        host.finishTimelinePinchGeometry(scaleX: 1, projectFrame: 300)
        host.resetTimelinePinchGeometry()
        expectEveryLineClearsBodyChrome("pinch commit text-layout generation")

        host.configure(
            config(subtitleFill: .systemBlue, selectedSegmentID: movingID)
        )
        expectEveryLineClearsBodyChrome("configuration generation")

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        host.applyFrame(snapshot: canonicalSnapshot, frameInput: frameInput)
        expectEveryLineClearsBodyChrome("released")
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Device log 2026-08-04 `whole_move_retained_layer_audit`: replacement
    /// D4151BAE reported `width=55.50; chars=22; displayLines=1`. Wrapped
    /// lines are frozen at text-layout generations while the move packet keeps
    /// rewriting the node's frame range, so a line wrapped for the OLD width
    /// is presented at a much narrower LIVE width. With the canonical
    /// `isWrapped = false` + `truncationMode = .none` line layer that single
    /// line paints horizontally outside its black replacement block.
    @Test func wholeMoveContainsFrozenWrappedLinesInsideTheShrunkBlock() throws {
        let movingID = UUID()
        let wrappedText = "나이가 많은 우리 부모들이 다 이걸 하라고 하는 거 보면"
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: wrappedText
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 300,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        // 1 frame == 1 pt here, so the settled block is 200 pt wide.
        let settledLines = host.presentedTextLinesForTesting(
            segmentID: movingID
        )
        #expect(settledLines.count >= 2)
        for line in host.presentedTextLineContainmentForTesting(
            segmentID: movingID
        ) {
            #expect(!line.clipsToBounds)
            #expect(!line.truncatesTail)
            #expect(line.withinNodeBounds)
        }

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        // The move shrinks the live block to 60 pt: still above the legibility
        // width, far below the width the frozen lines were wrapped for.
        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: .init(startFrame: 500, endFrame: 560)
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID],
            wholeSegmentMoveReplacementSegmentIDs: [movingID]
        )
        #expect(summary.allMountedConsumersApplied)

        let liveLines = host.presentedTextLinesForTesting(segmentID: movingID)
        // The wrap is frozen: no CoreText line breaking ran in the input path.
        #expect(liveLines == settledLines)
        // The first frozen line is genuinely wider than the whole live block,
        // so this is the exact state the device log captured: without
        // containment those glyphs paint outside the replacement block.
        let font = CTFontCreateWithName("HelveticaNeue" as CFString, 15, nil)
        let frozenLine = CTLineCreateWithAttributedString(
            NSAttributedString(
                string: try #require(liveLines.first),
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font
                ]
            )
        )
        #expect(CTLineGetTypographicBounds(frozenLine, nil, nil, nil) > 60)
        let liveContainment = host.presentedTextLineContainmentForTesting(
            segmentID: movingID
        )
        #expect(liveContainment.count == liveLines.count)
        for line in liveContainment {
            #expect(line.clipsToBounds)
            #expect(line.truncatesTail)
            #expect(line.withinNodeBounds)
        }
        #expect(host.uncontainedTextLineCountForTesting(segmentID: movingID) == 0)

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(host.frameRangeForTesting(segmentID: movingID) ==
            SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 400))
        #expect(
            host.presentedTextLinesForTesting(segmentID: movingID)
                == settledLines
        )
        let restoredContainment = host.presentedTextLineContainmentForTesting(
            segmentID: movingID
        )
        #expect(restoredContainment.count == settledLines.count)
        for line in restoredContainment {
            #expect(!line.clipsToBounds)
            #expect(!line.truncatesTail)
            #expect(line.withinNodeBounds)
        }
        #expect(host.uncontainedTextLineCountForTesting(segmentID: movingID) == 0)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Owner 00.00.29 (30): entering edit mode with a carried-over selection
    /// showed no selection outline until a later interaction moved the
    /// playhead into that segment. The vector node is the only body-outline
    /// owner left, so it must stroke the selection itself.
    @Test func freshHostStrokesTheSelectionOutlineOnItsFirstFrame() throws {
        let selectedID = UUID()
        let otherID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(
                    id: otherID,
                    startFrame: 0,
                    endFrame: 100,
                    isGap: false,
                    text: "Playhead segment"
                ),
                .init(
                    id: selectedID,
                    startFrame: 400,
                    endFrame: 500,
                    isGap: false,
                    text: "Carried selection"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        // Mode entry order: the carried host is configured with the selection
        // and receives its first frame with the playhead outside it.
        host.configure(
            config(subtitleFill: .systemBlue, selectedSegmentID: selectedID)
        )
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 50,
                contentOffsetX: 0,
                contentWidth: 900,
                viewportWidth: 900,
                isPlaying: false
            )
        )

        #expect(host.isHighlightedForTesting(segmentID: selectedID))
        let selectedOutline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: selectedID)
        )
        let playheadOutline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: otherID)
        )
        #expect(selectedOutline.opacity > 0)
        #expect(selectedOutline.lineWidth == playheadOutline.lineWidth)
        #expect(
            selectedOutline.strokeColor == UIColor.cyan.cgColor
        )
    }

    /// Owner 00.00.33 (34): "편집모드에서 자막 세그먼트 테두리 두께 다름".
    ///
    /// Border thickness is `lineWidth` AND the inset the stroke is centred on.
    /// The retained node used a fixed `0.5` inset for every width, which is the
    /// correct half-inset for the 1 pt inactive border only. Edit mode is what
    /// promotes a segment to the 2 pt emphasized width (an explicit selection
    /// exists there), and at 2 pt the fixed inset put 0.5 pt outside the block
    /// and left 1.5 pt on it — a different painted thickness from the 1 pt
    /// normal-mode border and from every other owner of the same outline, all
    /// of which inset by `lineWidth / 2`.
    ///
    /// Both modes are driven here on one host and compared at displayScale 2
    /// and 3: the same segment state must produce the same effective stroke.
    @Test(arguments: [CGFloat(2), CGFloat(3)])
    func editAndNormalModeSegmentBordersPaintTheSameEffectiveStroke(
        displayScale: CGFloat
    ) throws {
        let leadingID = UUID()
        let focusID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(
                    id: leadingID,
                    startFrame: 0,
                    endFrame: 100,
                    isGap: false,
                    text: "Leading"
                ),
                .init(
                    id: focusID,
                    startFrame: 400,
                    endFrame: 500,
                    isGap: false,
                    text: "Focus"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        let frameInput = TimelineFrameInput(
            playheadTime: 0,
            playheadFrame: 450,
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 900,
            isPlaying: false
        )

        // Normal mode: no explicit selection; the playhead-containing segment
        // carries the emphasized border and its neighbour the inactive one.
        host.configure(config(subtitleFill: .systemBlue, displayScale: displayScale))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let normalEmphasized = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: focusID)
        )
        let normalInactive = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: leadingID)
        )

        // Edit mode: the same segment reaches the same emphasized state
        // through an explicit selection instead of the playhead.
        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: focusID,
                displayScale: displayScale
            )
        )
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        let editEmphasized = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: focusID)
        )
        let editInactive = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: leadingID)
        )

        for (mode, geometry) in [
            ("normal.emphasized", normalEmphasized),
            ("edit.emphasized", editEmphasized)
        ] {
            #expect(
                geometry.lineWidth
                    == SubtitleSegmentVisualContract
                        .emphasizedSegmentOutlineWidth,
                Comment(rawValue: mode)
            )
        }
        for (mode, geometry) in [
            ("normal.inactive", normalInactive),
            ("edit.inactive", editInactive)
        ] {
            #expect(
                geometry.lineWidth
                    == SubtitleSegmentVisualContract.segmentOutlineWidth,
                Comment(rawValue: mode)
            )
        }

        // Same state, same effective stroke, in both modes.
        #expect(editEmphasized.lineWidth == normalEmphasized.lineWidth)
        #expect(
            editEmphasized.strokeCenterInset
                == normalEmphasized.strokeCenterInset
        )
        #expect(
            editEmphasized.paintedInsideExtent
                == normalEmphasized.paintedInsideExtent
        )
        #expect(editInactive.lineWidth == normalInactive.lineWidth)
        #expect(
            editInactive.strokeCenterInset == normalInactive.strokeCenterInset
        )

        // Every owner of this outline paints it entirely inside the block, so
        // the visible thickness equals the nominal width instead of leaking
        // half a point onto the neighbour or the lane background.
        for (label, geometry) in [
            ("normal.emphasized", normalEmphasized),
            ("edit.emphasized", editEmphasized),
            ("normal.inactive", normalInactive),
            ("edit.inactive", editInactive)
        ] {
            #expect(
                geometry.paintedOutsideExtent == 0,
                Comment(rawValue: label)
            )
            #expect(
                geometry.paintedInsideExtent == geometry.lineWidth,
                Comment(rawValue: label)
            )
            #expect(
                geometry.strokeCenterInset
                    == SubtitleSegmentVisualContract.outlineStrokeInset(
                        lineWidth: geometry.lineWidth
                    ),
                Comment(rawValue: label)
            )
        }

        // The SwiftUI chrome overlay and the localized playback highlight
        // resolve their width from the same contract, so a segment cannot
        // change apparent thickness when ownership moves between surfaces.
        let resolved = SegmentTimelineChromeStyleResolver.resolve(
            segment: SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "Focus"
            ),
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(
                isWhiteModeEnabled: false,
                accentTheme: .blue
            ),
            renderWidth: 240,
            displayScale: displayScale,
            segmentHeight: 44
        )
        #expect(resolved.lineWidth == editInactive.lineWidth)
    }

    @Test func retainedSubtitleLODMatchesTheStaticContinuousPolicy() throws {
        let segmentID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 0,
                    endFrame: 1,
                    isGap: false,
                    text: "Dense"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))

        func apply(contentWidth: CGFloat) {
            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: 0,
                    playheadFrame: 0,
                    contentOffsetX: 0,
                    contentWidth: contentWidth,
                    viewportWidth: 400,
                    isPlaying: false
                )
            )
        }

        apply(contentWidth: 10_000)
        #expect(host.visualLODForTesting(segmentID: segmentID)?.mode == .box)
        apply(contentWidth: 5_000)
        #expect(host.visualLODForTesting(segmentID: segmentID)?.mode == .line)
        apply(contentWidth: 400)
        #expect(host.visualLODForTesting(segmentID: segmentID)?.mode == .filledArea)
    }

    @Test func playheadVisualTransactionMovesActiveDiamondInline() throws {
        let firstID = UUID()
        let secondID = UUID()
        let sourceName = "diamond-inline.mp4"
        let transactionSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "First"
                ),
                .init(
                    id: secondID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Second"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(
            subtitleFill: .systemBlue,
            selectedSegmentID: firstID,
            sourceName: sourceName
        ))
        host.applyFrame(
            snapshot: transactionSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 300,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        #expect(try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        ).visibleDiamondCount == 4)

        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: 450,
                sourceName: sourceName,
                presentationSource: .timelineTrackpad,
                isFinal: true,
                previousSubtitleID: firstID,
                activeSubtitleID: secondID,
                activeSubtitleText: "Second",
                activeSubtitleSegment: nil
            )
        )

        let secondState = try #require(
            host.diamondSelectionStateForTesting(segmentID: secondID)
        )
        #expect(secondState.isSelected)
        #expect(secondState.visibleDiamondCount == 4)
        #expect(secondState.zPosition > SubtitleSegmentVisualContract.movingSegmentZ)
        #expect(try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        ).visibleDiamondCount == 0)
    }

    private var snapshot: TimelineSnapshot {
        TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: UUID(),
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Fixed glyphs"
                )
            ],
            clips: []
        )
    }

    private var pausedFrameInput: TimelineFrameInput {
        TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 500,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 400,
            isPlaying: false
        )
    }

    private var clipConfig: TimelineClipSurfaceLayerConfig {
        clipConfig(midlineMarkers: [])
    }

    private func clipConfig(
        midlineMarkers: [TimelineClipSurfaceMidlineMarker]
    ) -> TimelineClipSurfaceLayerConfig {
        TimelineClipSurfaceLayerConfig(
            topY: 10,
            height: 64,
            regularFillColor: .darkGray,
            selectedFillColor: .systemYellow,
            regularStrokeColor: .gray,
            selectedStrokeColor: .yellow,
            textColor: .white,
            arrowFillColor: UIColor.white.withAlphaComponent(0.56),
            arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
            deleteFillColor: .systemRed,
            deleteStrokeColor: .white,
            fontSize: 9,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 3,
            displayScale: 2,
            isPlaying: false,
            hidesTrimArrowsDuringPreview: false,
            suppressedClipID: nil,
            protectedLeadingClipIDs: [],
            protectedTrailingClipIDs: [],
            midlineMarkers: midlineMarkers
        )
    }

    private var clipSnapshot: TimelineSnapshot {
        TimelineSnapshot(
            documentVersion: 9,
            totalFrames: 1_000,
            fps: 30,
            segments: [],
            clips: [
                .init(
                    id: "clip-1",
                    startFrame: 400,
                    endFrame: 600,
                    title: "Fixed clip chrome.mov",
                    isSelected: true,
                    deletesTrailingBoundary: true
                )
            ]
        )
    }

    @Test func pinchReprojectsBoundsWithoutScalingTextOrArrows() {
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: snapshot, frameInput: pausedFrameInput)
        // The persistent vector base owns fill, CATextLayer glyphs and both
        // fixed-size arrows at rest as well as during pinch.
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.highlightedVisibleNodeCountForTesting == 1)
        #expect(host.residentNodeCountForTesting == 1)

        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        let baseWidth = host.firstVisibleNodeWidthForTesting
        let baseFontSize = host.firstVisibleNodeFontSizeForTesting
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.highlightedVisibleNodeCountForTesting == 1)
        #expect(baseWidth == 200)
        #expect(baseFontSize == 15)
        #expect(host.visibleChromeUsesIdentityTransformsForTesting)

        host.applyTimelinePinchGeometry(scaleX: 2, projectFrame: 500)
        #expect(host.firstVisibleNodeWidthForTesting == baseWidth * 2)
        #expect(host.firstVisibleNodeFontSizeForTesting == baseFontSize)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.visibleChromeUsesIdentityTransformsForTesting)

        // A palette/config refresh reuses the live vector nodes and never
        // falls back to an asynchronous bitmap capture.
        host.configure(config(subtitleFill: .white))
        #expect(host.visibleNodeCount == 1)
        #expect(host.firstVisibleNodeFontSizeForTesting == baseFontSize)
        #expect(host.visibleChromeUsesIdentityTransformsForTesting)

        host.resetTimelinePinchGeometry()
        // Settle keeps the exact same vector text and arrow presentation.
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.highlightedVisibleNodeCountForTesting == 1)
        #expect(host.residentNodeCountForTesting == 1)
    }

    /// A committed retime/delete is applied to the shipping vector pixels by
    /// the model's synchronous coordinator. Waiting for a SwiftUI update or a
    /// render-clock tick is forbidden at action end.
    @Test func committedSubtitleMutationAppliesBeforeCoordinatorReturns() {
        let segmentID = UUID()
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Committed"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 1
        )
        let initialDigest = host.visibleNodeGeometryDigestForTesting
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        let retimedSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 700,
                    isGap: false,
                    text: "Committed"
                )
            ],
            clips: []
        )
        let retimeSummary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: retimedSnapshot
            )
        )

        #expect(retimeSummary.allMountedConsumersApplied)
        #expect(host.lastCommittedSubtitleRevisionForTesting == 2)
        #expect(host.lastSnapshotForTesting == retimedSnapshot)
        #expect(host.visibleNodeGeometryDigestForTesting != initialDigest)

        let deletedSnapshot = TimelineSnapshot(
            documentVersion: 3,
            totalFrames: 1_000,
            fps: 30,
            segments: [],
            clips: []
        )
        let deleteSummary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 3,
                mutationID: "subtitle-r3",
                mutationKind: "replacement",
                selectedSegmentID: nil,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: deletedSnapshot
            )
        )

        #expect(deleteSummary.allMountedConsumersApplied)
        #expect(host.lastCommittedSubtitleRevisionForTesting == 3)
        #expect(host.lastSnapshotForTesting == deletedSnapshot)
        #expect(host.visibleNodeCount == 0)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Voice and timing previews use a materialization fingerprint that is not
    /// comparable with the model's canonical subtitle revision. A committed
    /// packet must still apply synchronously, while a stale pre-commit SwiftUI
    /// preview and an older packet remain rejected.
    @Test func committedPacketUsesCanonicalRevisionDomainDuringTransientPreview() {
        let segmentID = UUID()
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 7_000_023,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Transient"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 7_000_023,
            canonicalSubtitleRevision: 7,
            isTransientSubtitlePresentation: true
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let committedSnapshot = TimelineSnapshot(
            documentVersion: 8,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 700,
                    isGap: false,
                    text: "Committed"
                )
            ],
            clips: []
        )

        let committedSummary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 8,
                mutationID: "subtitle-r8",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: committedSnapshot
            )
        )

        #expect(committedSummary.allMountedConsumersApplied)
        #expect(host.lastCommittedSubtitleRevisionForTesting == 8)
        #expect(host.lastCanonicalSubtitleRevisionForTesting == 8)
        #expect(host.lastSnapshotForTesting == committedSnapshot)

        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 7_000_023,
            canonicalSubtitleRevision: 7,
            isTransientSubtitlePresentation: true
        )
        #expect(host.lastSnapshotForTesting == committedSnapshot)

        let currentTransientSnapshot = TimelineSnapshot(
            documentVersion: 8_000_026,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 720,
                    isGap: false,
                    text: "Current transient"
                )
            ],
            clips: []
        )
        host.applyFrame(
            snapshot: currentTransientSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 8_000_026,
            canonicalSubtitleRevision: 8,
            isTransientSubtitlePresentation: true
        )
        #expect(host.lastCommittedSubtitleRevisionForTesting == 8_000_026)
        #expect(host.lastCanonicalSubtitleRevisionForTesting == 8)
        #expect(host.lastSnapshotForTesting == currentTransientSnapshot)

        let staleSummary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 7,
                mutationID: "subtitle-r7",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: initialSnapshot
            )
        )
        #expect(!staleSummary.allMountedConsumersApplied)
        #expect(host.lastSnapshotForTesting == currentTransientSnapshot)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func boundedCommittedReplacementKeepsSurfaceColumnsExact() {
        let ids = (0..<5).map { _ in UUID() }
        let initialSegments = ids.enumerated().map { offset, id in
            TimelineSnapshot.Segment(
                id: id,
                startFrame: offset * 100,
                endFrame: offset * 100 + 60,
                isGap: false,
                text: "S\(offset)"
            )
        }
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: initialSegments,
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 1
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        let insertedID = UUID()
        var nextSegments = initialSegments
        nextSegments.replaceSubrange(
            2..<3,
            with: [
                .init(
                    id: ids[2],
                    startFrame: 200,
                    endFrame: 225,
                    isGap: false,
                    text: "S2-left"
                ),
                .init(
                    id: insertedID,
                    startFrame: 225,
                    endFrame: 260,
                    isGap: false,
                    text: "S2-right"
                )
            ]
        )
        let nextSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: nextSegments,
            clips: []
        )
        let summary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "replacement",
                presentationReplacementRange: 2..<3,
                selectedSegmentID: insertedID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: nextSnapshot
            )
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.lastSnapshotForTesting == nextSnapshot)
        #expect(host.visibilityOrderedSegmentsForTesting == nextSegments)
        #expect(host.flatGeometrySegmentCountForTesting == nextSegments.count)
    }

    @Test func boundedCommittedReplacementIgnoresIndependentAnchorTextTone() {
        let ids = (0..<5).map { _ in UUID() }
        var initialSegments = ids.enumerated().map { offset, id in
            TimelineSnapshot.Segment(
                id: id,
                startFrame: offset * 100,
                endFrame: offset * 100 + 60,
                isGap: false,
                text: "S\(offset)"
            )
        }
        // The unsaved-change surface may already carry this tone while the
        // cache-backed committed packet deliberately carries `.normal`.
        initialSegments[1] = TimelineSnapshot.Segment(
            id: ids[1],
            startFrame: 100,
            endFrame: 160,
            isGap: false,
            text: "S1",
            textTone: .warning
        )
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: initialSegments,
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 1
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        var nextSegments = ids.enumerated().map { offset, id in
            TimelineSnapshot.Segment(
                id: id,
                startFrame: offset * 100,
                endFrame: offset * 100 + 60,
                isGap: false,
                text: "S\(offset)"
            )
        }
        let insertedID = UUID()
        nextSegments.replaceSubrange(
            2..<3,
            with: [
                .init(
                    id: ids[2],
                    startFrame: 200,
                    endFrame: 225,
                    isGap: false,
                    text: "S2-left"
                ),
                .init(
                    id: insertedID,
                    startFrame: 225,
                    endFrame: 260,
                    isGap: false,
                    text: "S2-right"
                )
            ]
        )
        let nextSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: nextSegments,
            clips: []
        )
        let summary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "replacement",
                presentationReplacementRange: 2..<3,
                selectedSegmentID: insertedID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: nextSnapshot
            )
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.lastSnapshotForTesting == nextSnapshot)
        #expect(host.visibilityOrderedSegmentsForTesting.count == nextSegments.count)
        // The local document replacement was used: independent tone outside
        // the replacement survives until its owning SwiftUI transaction.
        #expect(host.visibilityOrderedSegmentsForTesting[1].textTone == .warning)
        #expect(host.flatGeometrySegmentCountForTesting == nextSegments.count)
    }

    /// A project-open/bulk replacement may prepare exact frame columns for the
    /// full document, but it must not allocate one retained CALayer tree per
    /// off-screen subtitle before the synchronous coordinator returns.
    @Test func bulkCommitMaterializesOnlyViewportSubtitleNodes() {
        let segmentCount = 1_304
        let totalFrames = segmentCount * 100
        let segments = (0..<segmentCount).map { index in
            TimelineSnapshot.Segment(
                id: UUID(),
                startFrame: index * 100,
                endFrame: index * 100 + 80,
                isGap: false,
                text: "Bulk \(index)"
            )
        }
        let frameInput = TimelineFrameInput(
            playheadTime: 0,
            playheadFrame: 160,
            contentOffsetX: 0,
            contentWidth: CGFloat(totalFrames),
            viewportWidth: 400,
            isPlaying: false
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: totalFrames,
                fps: 30,
                segments: [],
                clips: []
            ),
            frameInput: frameInput,
            committedSubtitleRevision: 1
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        let summary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "unsupported",
                selectedSegmentID: segments[1].id,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: TimelineSnapshot(
                    documentVersion: 2,
                    totalFrames: totalFrames,
                    fps: 30,
                    segments: segments,
                    clips: []
                )
            )
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.visibleNodeCount > 0)
        #expect(host.residentNodeCountForTesting == host.visibleNodeCount)
        #expect(host.residentNodeCountForTesting < 32)
        #expect(host.residentNodeCountForTesting < segmentCount)
        print(
            "subtitle_bulk_commit_240hz_proxy"
                + " segments=\(segmentCount)"
                + " resident_nodes=\(host.residentNodeCountForTesting)"
                + " surface_ms=\(summary.maximumConsumerMilliseconds)"
                + " publish_ms=\(summary.elapsedMilliseconds)"
        )
        #expect(summary.maximumConsumerMilliseconds <= 4.167)
        #expect(summary.elapsedMilliseconds <= 4.167)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func recycledSubtitleNodesRemoveBothHostLayerSiblingsBeyondPoolCapacity() {
        let segmentCount = 80
        let segments = (0..<segmentCount).map { index in
            TimelineSnapshot.Segment(
                id: UUID(),
                startFrame: 100,
                endFrame: 200,
                isGap: false,
                text: "Overlap \(index)"
            )
        }
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        let baselineHostLayerCount = host.layer.sublayers?.count ?? 0
        host.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 1_000,
                fps: 30,
                segments: segments,
                clips: []
            ),
            frameInput: TimelineFrameInput(
                playheadTime: 5,
                playheadFrame: 150,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        #expect(host.visibleNodeCount == segmentCount)

        let replacement = TimelineSnapshot.Segment(
            id: UUID(),
            startFrame: 800,
            endFrame: 900,
            isGap: false,
            text: "Replacement"
        )
        host.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 2,
                totalFrames: 1_000,
                fps: 30,
                segments: [replacement],
                clips: []
            ),
            frameInput: TimelineFrameInput(
                playheadTime: 28,
                playheadFrame: 850,
                contentOffsetX: -600,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )

        #expect(host.residentNodeCountForTesting == 1)
        #expect(host.reusableNodeCountForTesting == 63)
        let retainedNodeCount = host.residentNodeCountForTesting
            + host.reusableNodeCountForTesting
        #expect(
            (host.layer.sublayers?.count ?? 0) - baselineHostLayerCount
                == retainedNodeCount * 2
        )
    }

    /// A render-clock tick can still carry the pre-commit scene snapshot for
    /// the remainder of the input callback. It must update only the current
    /// frame geometry, never roll the just-published subtitle document back.
    @Test func committedSubtitleMutationSurvivesStaleRenderClockSnapshot() {
        let segmentID = UUID()
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Clock stale"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 1
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let committedSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 700,
                    isGap: false,
                    text: "Clock stale"
                )
            ],
            clips: []
        )

        _ = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: committedSnapshot
            )
        )
        host.applyRenderClockFrame(
            snapshot: initialSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: pausedFrameInput.playheadTime,
                playheadFrame: pausedFrameInput.playheadFrame + 1,
                contentOffsetX: pausedFrameInput.contentOffsetX,
                contentWidth: pausedFrameInput.contentWidth,
                viewportWidth: pausedFrameInput.viewportWidth,
                isPlaying: false
            )
        )

        #expect(host.lastCommittedSubtitleRevisionForTesting == 2)
        #expect(host.frameRangeForTesting(segmentID: segmentID)?.endFrame == 700)
        #expect(
            host.lastSnapshotForTesting?.segments
                .first(where: { $0.id == segmentID })?.endFrame == 700
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// SwiftUI may reconcile a page created from the property's pre-didSet
    /// value while already carrying the new source revision. Equal revision is
    /// not permission to replace the coordinator's canonical packet.
    @Test func committedSubtitleMutationRejectsEqualRevisionStaleReconciliation() {
        let segmentID = UUID()
        let initialSnapshot = TimelineSnapshot(
            documentVersion: 11,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 300,
                    endFrame: 500,
                    isGap: false,
                    text: "Reconcile stale"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 11
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let committedSnapshot = TimelineSnapshot(
            documentVersion: 12,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 300,
                    endFrame: 560,
                    isGap: false,
                    text: "Reconcile stale"
                )
            ],
            clips: []
        )

        _ = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 12,
                mutationID: "subtitle-r12",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: committedSnapshot
            )
        )
        host.applyFrame(
            snapshot: initialSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 12
        )

        #expect(host.lastCommittedSubtitleRevisionForTesting == 12)
        #expect(host.frameRangeForTesting(segmentID: segmentID)?.endFrame == 560)
        #expect(
            host.lastSnapshotForTesting?.segments
                .first(where: { $0.id == segmentID })?.endFrame == 560
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func committedSubtitleMutationRespectsLowZoomBlockSuppression() {
        let segmentID = UUID()
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.setSubtitleBlocksPresented(false)
        host.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 1_000,
                fps: 30,
                segments: [],
                clips: []
            ),
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 1
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let committedSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 250,
                    endFrame: 450,
                    isGap: false,
                    text: "Hidden at low zoom"
                )
            ],
            clips: []
        )

        let summary = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "subtitle-r2",
                mutationKind: "replacement",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: committedSnapshot
            )
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.visibleNodeCount == 0)
        #expect(host.lastSnapshotForTesting?.segments.isEmpty == true)

        host.setSubtitleBlocksPresented(true)
        host.applyFrame(
            snapshot: committedSnapshot,
            frameInput: pausedFrameInput,
            committedSubtitleRevision: 2
        )
        #expect(host.visibleNodeCount == 1)
        #expect(host.frameRangeForTesting(segmentID: segmentID)?.endFrame == 450)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// Every drag sample bypasses SwiftUI/document materialization and mutates
    /// the retained fill, text, arrows and attached diamonds before the input
    /// callback's coordinator call returns.
    @Test func liveBoundaryPreviewAppliesGeometryTextAndDiamondsInline() throws {
        let firstID = UUID()
        let secondID = UUID()
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 11,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 300,
                    endFrame: 500,
                    isGap: false,
                    text: "First live text"
                ),
                .init(
                    id: secondID,
                    startFrame: 500,
                    endFrame: 700,
                    isGap: false,
                    text: "Second live text"
                )
            ],
            clips: []
        )
        let fullLaneFrameInput = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 500,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 800,
            isPlaying: false
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: fullLaneFrameInput
        )
        let canonicalDigest = host.visibleNodeGeometryDigestForTesting
        #expect(host.fixedTextNodeCount == 2)
        // The attached seam has one retained owner, so its top/bottom pair is
        // drawn once instead of once per neighbouring subtitle.
        #expect(host.fixedDiamondNodeCount == 2)

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .boundaryTrim,
            frameRanges: [
                firstID: SubtitleBoundaryFrameRange(
                    startFrame: 300,
                    endFrame: 620
                ),
                secondID: SubtitleBoundaryFrameRange(
                    startFrame: 620,
                    endFrame: 700
                )
            ],
            mergePreviewSegmentIDs: [firstID, secondID]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.lastLivePresentationGenerationForTesting == 1)
        #expect(host.livePreviewNodeCountForTesting(kind: .boundaryTrim) == 2)
        let trimStyle = try #require(
            host.livePreviewStyleForTesting(segmentID: firstID)
        )
        #expect(trimStyle.kind == .boundaryTrim)
        #expect(trimStyle.dashPattern == [4, 3])
        #expect(trimStyle.shadowOpacity == 0)
        #expect(!trimStyle.hasPinnedShadowPath)
        #expect(host.frameRangeForTesting(segmentID: firstID)?.endFrame == 620)
        #expect(host.frameRangeForTesting(segmentID: secondID)?.startFrame == 620)
        #expect(host.visibleNodeGeometryDigestForTesting != canonicalDigest)
        #expect(host.fixedTextNodeCount == 2)
        // Live geometry preserves the same single-owner shared-seam pair.
        #expect(host.fixedDiamondNodeCount == 2)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                firstID: SubtitleBoundaryFrameRange(
                    startFrame: 300,
                    endFrame: 620
                ),
                secondID: SubtitleBoundaryFrameRange(
                    startFrame: 620,
                    endFrame: 700
                )
            ],
            selectedSegmentID: firstID,
            wholeSegmentMoveReplacementSegmentIDs: [firstID, secondID]
        )
        let moveStyle = try #require(
            host.livePreviewStyleForTesting(segmentID: firstID)
        )
        #expect(host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 1)
        #expect(moveStyle.kind == .segmentReorder)
        #expect(moveStyle.dashPattern.isEmpty)
        #expect(moveStyle.shadowOpacity > 0)
        #expect(moveStyle.hasPinnedShadowPath)

        // Simulator proxy for the synchronous hot path. Physical iPad logs
        // remain the release gate, but this makes a return to snapshot/static
        // materialization fail quickly in ordinary CI while exercising text
        // and the single-owner shared-seam diamond pair on every sample.
        var liveSampleMilliseconds: [Double] = []
        liveSampleMilliseconds.reserveCapacity(240)
        for sampleIndex in 0..<240 {
            let sharedBoundary = 600 + sampleIndex % 2
            let sample = coordinator.publishLive(
                phase: .changed,
                visualKind: .boundaryTrim,
                frameRanges: [
                    firstID: SubtitleBoundaryFrameRange(
                        startFrame: 300,
                        endFrame: sharedBoundary
                    ),
                    secondID: SubtitleBoundaryFrameRange(
                        startFrame: sharedBoundary,
                        endFrame: 700
                    )
                ],
                mergePreviewSegmentIDs: [firstID, secondID]
            )
            #expect(sample.allMountedConsumersApplied)
            liveSampleMilliseconds.append(sample.elapsedMilliseconds)
        }
        let sortedSamples = liveSampleMilliseconds.sorted()
        let p95Index = Int(
            (Double(sortedSamples.count - 1) * 0.95).rounded()
        )
        let p95Milliseconds = sortedSamples[p95Index]
        let maximumMilliseconds = sortedSamples.last ?? .infinity
        print(
            "subtitle_live_surface_240hz_proxy"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95Milliseconds)"
                + " max_ms=\(maximumMilliseconds)"
                + " text_nodes=\(host.fixedTextNodeCount)"
                + " diamond_nodes=\(host.fixedDiamondNodeCount)"
        )
        #expect(p95Milliseconds <= 4.167)
        #expect(maximumMilliseconds <= 4.167)
        #expect(host.fixedTextNodeCount == 2)
        #expect(host.fixedDiamondNodeCount == 2)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:]
        )
        #expect(host.frameRangeForTesting(segmentID: firstID)?.endFrame == 500)
        #expect(host.frameRangeForTesting(segmentID: secondID)?.startFrame == 500)
        #expect(host.livePreviewNodeCountForTesting(kind: .boundaryTrim) == 0)
        #expect(host.visibleNodeGeometryDigestForTesting == canonicalDigest)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func completeFrameReplacementRestoresCanonicalGeometryOnlyOnCancel() {
        let firstID = UUID()
        let secondID = UUID()
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(id: firstID, startFrame: 100, endFrame: 200, isGap: false),
                .init(id: secondID, startFrame: 300, endFrame: 400, isGap: false)
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        defer { host.bindCommittedSubtitlePresentationCoordinator(nil) }
        let topologyID = UUID()
        let orderedIDs = [firstID, secondID]

        _ = coordinator.publishLive(
            phase: .changed,
            replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topologyID,
            orderedFrameRangeSegmentIDs: orderedIDs,
            orderedFrameRanges: [
                .init(startFrame: 300, endFrame: 400),
                .init(startFrame: 100, endFrame: 200)
            ],
            presentationOrderRowOffsets: [1, 0],
            presentationPrefixMaximumEndFrames: [200, 400],
            presentationSubtitleFrameRuns: [100...200, 300...400],
            frameRanges: [:]
        )
        _ = coordinator.publishLive(
            phase: .changed,
            replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topologyID,
            orderedFrameRangeSegmentIDs: orderedIDs,
            orderedFrameRanges: [
                .init(startFrame: 350, endFrame: 450),
                .init(startFrame: 50, endFrame: 150)
            ],
            presentationOrderRowOffsets: [1, 0],
            presentationPrefixMaximumEndFrames: [150, 450],
            presentationSubtitleFrameRuns: [50...150, 350...450],
            frameRanges: [:]
        )

        #if DEBUG
        #expect(host.canonicalLivePreviewRestoreWriteCountForTesting == 0)
        #endif
        #expect(host.frameRangeForTesting(segmentID: firstID)?.startFrame == 350)
        #expect(host.frameRangeForTesting(segmentID: secondID)?.startFrame == 50)

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])

        #if DEBUG
        #expect(host.canonicalLivePreviewRestoreWriteCountForTesting == 2)
        #endif
        #expect(host.frameRangeForTesting(segmentID: firstID)?.startFrame == 100)
        #expect(host.frameRangeForTesting(segmentID: secondID)?.startFrame == 300)
    }

    @Test func completeFrameReplacementUsesLiveOrderForViewportVisibility() {
        let canonicalNearID = UUID()
        let canonicalFarID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: canonicalNearID,
                    startFrame: 100,
                    endFrame: 140,
                    isGap: false
                ),
                .init(
                    id: canonicalFarID,
                    startFrame: 800,
                    endFrame: 840,
                    isGap: false
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 200, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 200,
                isPlaying: false
            )
        )
        #expect(host.visibleSegmentIDsForTesting.contains(canonicalNearID))
        #expect(!host.visibleSegmentIDsForTesting.contains(canonicalFarID))

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        defer { host.bindCommittedSubtitlePresentationCoordinator(nil) }
        let topologyID = UUID()
        let summary = coordinator.publishLive(
            phase: .changed,
            replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topologyID,
            orderedFrameRangeSegmentIDs: [canonicalNearID, canonicalFarID],
            orderedFrameRanges: [
                .init(startFrame: 800, endFrame: 840),
                .init(startFrame: 100, endFrame: 140)
            ],
            presentationOrderRowOffsets: [1, 0],
            presentationPrefixMaximumEndFrames: [140, 840],
            presentationSubtitleFrameRuns: [100...140, 800...840],
            frameRanges: [:]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(!host.visibleSegmentIDsForTesting.contains(canonicalNearID))
        #expect(host.visibleSegmentIDsForTesting.contains(canonicalFarID))

        let rejected = coordinator.publishLive(
            phase: .changed,
            replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: UUID(),
            orderedFrameRangeSegmentIDs: [canonicalNearID, canonicalFarID],
            orderedFrameRanges: [
                .init(startFrame: 100, endFrame: 140),
                .init(startFrame: 800, endFrame: 840)
            ],
            presentationOrderRowOffsets: [0, 0],
            presentationPrefixMaximumEndFrames: [140, 140],
            presentationSubtitleFrameRuns: [100...140, 800...840],
            frameRanges: [:]
        )
        #expect(!rejected.allMountedConsumersApplied)
        #expect(host.visibleSegmentIDsForTesting.contains(canonicalFarID))
    }

    @Test func completeFrameReplacementRefreshesDensityStripFromLiveRuns() {
        let segmentCount = 700
        let ids = (0..<segmentCount).map { _ in UUID() }
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 10_000,
            fps: 30,
            segments: ids.map {
                .init(
                    id: $0,
                    startFrame: 100,
                    endFrame: 200,
                    isGap: false
                )
            },
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 400,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        #expect(host.densityStripIsPresentedForTesting)
        let canonicalFirstBand = host.densityStripBandsForTesting.first?.startFrame

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        defer { host.bindCommittedSubtitlePresentationCoordinator(nil) }
        let summary = coordinator.publishLive(
            phase: .changed,
            replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: UUID(),
            orderedFrameRangeSegmentIDs: ids,
            orderedFrameRanges: Array(
                repeating: .init(startFrame: 8_000, endFrame: 8_100),
                count: segmentCount
            ),
            presentationOrderRowOffsets: Array(0..<segmentCount),
            presentationPrefixMaximumEndFrames: Array(
                repeating: 8_100,
                count: segmentCount
            ),
            presentationSubtitleFrameRuns: [8_000...8_100],
            frameRanges: [:]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(host.densityStripIsPresentedForTesting)
        let liveFirstBand = host.densityStripBandsForTesting.first?.startFrame
        #expect(canonicalFirstBand != nil)
        #expect(liveFirstBand != nil)
        #expect(liveFirstBand! > canonicalFirstBand!)
    }

    /// A whole-segment move has one visible replacement style. Crossed
    /// subtitles must not retain a blue body, gray text, or old source ghost,
    /// even after a later drag sample no longer overrides their geometry.
    @Test func wholeSegmentMoveRetainsEveryCrossedBodyAcrossPreviewSteps() throws {
        let movingID = UUID()
        let firstCrossedID = UUID()
        let secondCrossedID = UUID()
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 12,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 350,
                    isGap: false,
                    text: "Moving"
                ),
                .init(
                    id: firstCrossedID,
                    startFrame: 350,
                    endFrame: 500,
                    isGap: false,
                    text: "First crossed\nmust stay white\non every line"
                ),
                .init(
                    id: secondCrossedID,
                    startFrame: 500,
                    endFrame: 650,
                    isGap: false,
                    text: "Second crossed"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: canonicalSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 425,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let firstStepSummary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 425,
                    endFrame: 575
                )
            ],
            sourceGhostFrameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 200,
                    endFrame: 350
                )
            ],
            overwriteBoundaryFrames: [350, 500, 650],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID],
            dimmedSegmentIDs: [firstCrossedID],
            wholeSegmentMoveReplacementSegmentIDs: [
                movingID,
                firstCrossedID
            ]
        )
        #expect(firstStepSummary.allMountedConsumersApplied)

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 500,
                    endFrame: 650
                ),
                secondCrossedID: SubtitleBoundaryFrameRange(
                    startFrame: 350,
                    endFrame: 500
                )
            ],
            sourceGhostFrameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 200,
                    endFrame: 350
                )
            ],
            overwriteBoundaryFrames: [350, 500, 650],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID],
            dimmedSegmentIDs: [secondCrossedID],
            wholeSegmentMoveReplacementSegmentIDs: [
                movingID,
                firstCrossedID,
                secondCrossedID
            ]
        )

        #expect(summary.allMountedConsumersApplied)
        let movingOpacity = try #require(
            host.bodyTextOpacityForTesting(segmentID: movingID)
        )
        let firstCrossedOpacity = try #require(
            host.bodyTextOpacityForTesting(segmentID: firstCrossedID)
        )
        let secondCrossedOpacity = try #require(
            host.bodyTextOpacityForTesting(segmentID: secondCrossedID)
        )
        let sharp = SubtitleSegmentVisualContract.sharpSegmentOpacity
        #expect(abs(movingOpacity.bodyFill - CGFloat(sharp)) < 0.001)
        #expect(movingOpacity.bodyOutline == 0)
        #expect(abs(movingOpacity.text - sharp) < 0.001)
        #expect(abs(firstCrossedOpacity.bodyFill - CGFloat(sharp)) < 0.001)
        #expect(firstCrossedOpacity.bodyOutline > 0)
        #expect(abs(firstCrossedOpacity.text - sharp) < 0.001)
        #expect(abs(secondCrossedOpacity.bodyFill - CGFloat(sharp)) < 0.001)
        #expect(secondCrossedOpacity.bodyOutline > 0)
        #expect(abs(secondCrossedOpacity.text - sharp) < 0.001)
        #expect(host.livePreviewNodeCountForTesting(kind: .segmentReorder) == 1)
        #expect(host.usesExclusiveReorderPresentationForTesting(segmentID: movingID))
        #expect(!host.usesExclusiveReorderPresentationForTesting(segmentID: firstCrossedID))
        #expect(!host.usesExclusiveReorderPresentationForTesting(segmentID: secondCrossedID))
        #expect(!host.sourceGhostIsVisibleForTesting)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:]
        )
        let restoredFirst = try #require(
            host.bodyTextOpacityForTesting(segmentID: firstCrossedID)
        )
        let restoredSecond = try #require(
            host.bodyTextOpacityForTesting(segmentID: secondCrossedID)
        )
        #expect(abs(restoredFirst.bodyFill - CGFloat(sharp)) < 0.001)
        #expect(abs(restoredFirst.bodyOutline - sharp) < 0.001)
        #expect(abs(restoredFirst.text - sharp) < 0.001)
        #expect(abs(restoredSecond.bodyFill - CGFloat(sharp)) < 0.001)
        #expect(abs(restoredSecond.bodyOutline - sharp) < 0.001)
        #expect(abs(restoredSecond.text - sharp) < 0.001)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func selectedSegmentDiamondsWinBothSidesOfSharedSeams() throws {
        let firstID = UUID()
        let secondID = UUID()
        let thirdID = UUID()
        let sharedSeamSnapshot = TimelineSnapshot(
            documentVersion: 21,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "First selected seam"
                ),
                .init(
                    id: secondID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Second selected seam"
                ),
                .init(
                    id: thirdID,
                    startFrame: 600,
                    endFrame: 800,
                    isGap: false,
                    text: "Third selected seam"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )

        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: secondID
            )
        )
        host.applyFrame(
            snapshot: sharedSeamSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let firstIdle = try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        )
        let secondSelected = try #require(
            host.diamondSelectionStateForTesting(segmentID: secondID)
        )
        let thirdIdle = try #require(
            host.diamondSelectionStateForTesting(segmentID: thirdID)
        )
        #expect(secondSelected.isSelected)
        #expect(secondSelected.visibleDiamondCount == 4)
        #expect(secondSelected.zPosition > firstIdle.zPosition)
        #expect(secondSelected.zPosition > thirdIdle.zPosition)

        // Changing selection must swap the seam priority in the same retained
        // scene update; an idle neighbour rendered later may never cover the
        // newly red/active pair.
        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: firstID
            )
        )
        host.applyFrame(
            snapshot: sharedSeamSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let firstSelected = try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        )
        let secondIdle = try #require(
            host.diamondSelectionStateForTesting(segmentID: secondID)
        )
        #expect(firstSelected.isSelected)
        #expect(firstSelected.visibleDiamondCount == 4)
        #expect(firstSelected.zPosition > secondIdle.zPosition)
    }

    @Test func directMoveSelectionSupersedesStaleSelectedDiamondChrome() throws {
        let movingID = UUID()
        let selectedNeighbourID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 22,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "Moving preview"
                ),
                .init(
                    id: selectedNeighbourID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Selected neighbour"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: selectedNeighbourID
            )
        )
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let selectedBeforeMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: selectedNeighbourID)
        )
        #expect(
            selectedBeforeMove.zPosition
                == SubtitleSegmentVisualContract.activeHandleZ
        )

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 260,
                    endFrame: 460
                )
            ],
            selectedSegmentID: movingID
        )

        #expect(summary.allMountedConsumersApplied)
        let movingDuringMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: movingID)
        )
        let selectedDuringMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: selectedNeighbourID)
        )
        #expect(movingDuringMove.isSelected)
        #expect(!selectedDuringMove.isSelected)
        #expect(
            movingDuringMove.zPosition
                == SubtitleSegmentVisualContract.activeHandleZ
        )
        #expect(movingDuringMove.zPosition > selectedDuringMove.zPosition)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: nil
        )
        let movingAfterCancel = try #require(
            host.diamondSelectionStateForTesting(segmentID: movingID)
        )
        #expect(
            movingAfterCancel.zPosition
                == SubtitleSegmentVisualContract.normalSegmentZ
        )
        #expect(
            try #require(
                host.diamondSelectionStateForTesting(
                    segmentID: selectedNeighbourID
                )
            ).zPosition == SubtitleSegmentVisualContract.activeHandleZ
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func inactiveDiamondChromeStaysCanonicalDuringDirectMove() throws {
        let idleDiamondOwnerID = UUID()
        let attachedNeighbourID = UUID()
        let movingID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 23,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: idleDiamondOwnerID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "Idle diamond owner"
                ),
                .init(
                    id: attachedNeighbourID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Attached neighbour"
                ),
                .init(
                    id: movingID,
                    startFrame: 700,
                    endFrame: 800,
                    isGap: false,
                    text: "Moving preview"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )

        let idleBeforeMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: idleDiamondOwnerID)
        )
        #expect(idleBeforeMove.visibleDiamondCount == 2)
        #expect(
            idleBeforeMove.zPosition
                == SubtitleSegmentVisualContract.inactiveHandleZ
        )

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 360,
                    endFrame: 460
                )
            ],
            selectedSegmentID: movingID
        )

        #expect(summary.allMountedConsumersApplied)
        let idleDuringMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: idleDiamondOwnerID)
        )
        let movingDuringMove = try #require(
            host.diamondSelectionStateForTesting(segmentID: movingID)
        )
        #expect(
            idleDuringMove.zPosition
                == SubtitleSegmentVisualContract.inactiveHandleZ
        )
        #expect(
            movingDuringMove.zPosition
                == SubtitleSegmentVisualContract.activeHandleZ
        )
        #expect(movingDuringMove.zPosition > idleDuringMove.zPosition)

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: nil
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func liveSelectedSegmentOverridesStaleConfigImmediately() throws {
        let firstID = UUID()
        let secondID = UUID()
        let thirdID = UUID()
        let sharedSeamSnapshot = TimelineSnapshot(
            documentVersion: 31,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "Previously selected"
                ),
                .init(
                    id: secondID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Live selected"
                ),
                .init(
                    id: thirdID,
                    startFrame: 600,
                    endFrame: 800,
                    isGap: false,
                    text: "Next selection"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: firstID
            )
        )
        host.applyFrame(
            snapshot: sharedSeamSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let firstBeforeLive = try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        )
        #expect(firstBeforeLive.isSelected)

        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .boundaryTrim,
            frameRanges: [:],
            selectedSegmentID: secondID
        )

        #expect(summary.allMountedConsumersApplied)
        let firstAfterLive = try #require(
            host.diamondSelectionStateForTesting(segmentID: firstID)
        )
        let secondAfterLive = try #require(
            host.diamondSelectionStateForTesting(segmentID: secondID)
        )
        #expect(!firstAfterLive.isSelected)
        #expect(secondAfterLive.isSelected)
        #expect(secondAfterLive.visibleDiamondCount == 4)
        #expect(secondAfterLive.zPosition > firstAfterLive.zPosition)

        host.configure(
            config(
                subtitleFill: .systemBlue,
                selectedSegmentID: thirdID
            )
        )
        host.applyFrame(
            snapshot: sharedSeamSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let secondAfterConfigChange = try #require(
            host.diamondSelectionStateForTesting(segmentID: secondID)
        )
        let thirdAfterConfigChange = try #require(
            host.diamondSelectionStateForTesting(segmentID: thirdID)
        )
        #expect(!secondAfterConfigChange.isSelected)
        #expect(thirdAfterConfigChange.isSelected)
        #expect(thirdAfterConfigChange.zPosition > secondAfterConfigChange.zPosition)

        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    /// The retained scene keeps every arrow visible across ordinary drag,
    /// pinch and release while SwiftUI contributes only transparent hit targets.
    @Test func retainedSubtitleSceneKeepsAllBoundaryArrowsAcrossPinchRelease() {
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: snapshot, frameInput: pausedFrameInput)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(!host.visibleNodeGeometryDigestForTesting.isEmpty)

        // A drag is a sequence of paused inputs at a fixed zoom. The vector base
        // moves every input and keeps the same one arrow pair.
        for frame in stride(from: 500, through: 520, by: 2) {
            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: Double(frame) / 30.0,
                    playheadFrame: frame,
                    contentOffsetX: 200 - CGFloat(frame),
                    contentWidth: 1_000,
                    viewportWidth: 400,
                    isPlaying: false
                )
            )
            #expect(host.fixedArrowNodeCount == 2)
            #expect(host.visibleNodeCount == 1)
            #expect(host.fixedTextNodeCount == 1)
        }

        // Pinch hides the SwiftUI page without changing arrow ownership.
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(!host.visibleNodeGeometryDigestForTesting.isEmpty)

        host.resetTimelinePinchGeometry()
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.visibleNodeCount == 1)
        #expect(!host.visibleNodeGeometryDigestForTesting.isEmpty)
    }

    @Test func liveTrimTransfersOnlyDraggedArrowToTopLevelLiveGeometry() throws {
        let segmentID = UUID()
        let trimSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Live trim"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: trimSnapshot, frameInput: pausedFrameInput)
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .boundaryTrim,
            activeBoundaryEdge: .end,
            frameRanges: [
                segmentID: .init(startFrame: 400, endFrame: 650)
            ],
            selectedSegmentID: segmentID
        )

        let retainedEndTrim = try #require(
            host.boundaryArrowVisibilityForTesting(segmentID: segmentID)
        )
        #expect(retainedEndTrim.showsStartArrow)
        #expect(!retainedEndTrim.showsEndArrow)
        #expect(host.activeBoundaryArrowCountForTesting == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(
            host.frameRangeForTesting(segmentID: segmentID)
                == .init(startFrame: 400, endFrame: 650)
        )

        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: segmentID
        )
        let restored = try #require(
            host.boundaryArrowVisibilityForTesting(segmentID: segmentID)
        )
        #expect(restored == .visible)
        #expect(host.activeBoundaryArrowCountForTesting == 0)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(
            host.frameRangeForTesting(segmentID: segmentID)
                == .init(startFrame: 400, endFrame: 600)
        )
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    @Test func offsetOnlyPanKeepsArrowPixelsAlignedWithViewportAdmission() {
        let firstID = UUID()
        let secondID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 0,
                    endFrame: 200,
                    isGap: false,
                    text: "first"
                ),
                .init(
                    id: secondID,
                    startFrame: 600,
                    endFrame: 800,
                    isGap: false,
                    text: "second"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))

        for offset in [CGFloat(0), -0.37, -1, -199, -201] {
            let projection = TimelineSegmentVectorSurfacePlan.projection(
                totalFrames: snapshot.totalFrames,
                contentWidth: 1_000,
                viewportWidth: 400,
                projectFrame: 500,
                topY: 0,
                height: 44,
                sharedContentOffsetX: offset
            )
            let expectedVisibleIDs = Set(snapshot.segments.compactMap {
                projection.geometry(
                    startFrame: $0.startFrame,
                    endFrame: $0.endFrame
                ).isVisible ? $0.id : nil
            })

            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: 1,
                    playheadFrame: 500,
                    contentOffsetX: offset,
                    contentWidth: 1_000,
                    viewportWidth: 400,
                    isPlaying: false
                )
            )

            #expect(Set(host.visibleSegmentIDsForTesting) == expectedVisibleIDs)
            #expect(host.fixedArrowNodeCount == expectedVisibleIDs.count * 2)
            for segmentID in expectedVisibleIDs {
                #expect(
                    host.arrowFillColorsForTesting(segmentID: segmentID)?.start
                        != nil
                )
                #expect(
                    host.arrowFillColorsForTesting(segmentID: segmentID)?.end
                        != nil
                )
            }
        }
    }

    /// The old double-owner defect made an eight-frame clock difference visible
    /// as a second translated copy. With one persistent base, a newer render
    /// input replaces the prior vector geometry instead of painting beside it.
    @Test func persistentVectorBaseUsesTheLatestRenderClockFrame() {
        let contentWidth: CGFloat = 2_843
        let totalFrames = 1_000
        let settledFrame = 500
        let staleFrame = 492

        let settled = TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: 400,
            projectFrame: settledFrame,
            topY: 0,
            height: 44
        )
        let stale = TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: 400,
            projectFrame: staleFrame,
            topY: 0,
            height: 44
        )
        let ghostOffset = stale.contentOffsetX - settled.contentOffsetX
        #expect(abs(ghostOffset - 22.744) < 0.001)

        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: Double(staleFrame) / 30.0,
                playheadFrame: staleFrame,
                contentOffsetX: stale.contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        let staleDigest = host.visibleNodeGeometryDigestForTesting
        #expect(!staleDigest.isEmpty)
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)

        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: Double(settledFrame) / 30.0,
                playheadFrame: settledFrame,
                contentOffsetX: settled.contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        let settledDigest = host.visibleNodeGeometryDigestForTesting
        #expect(!settledDigest.isEmpty)
        #expect(settledDigest != staleDigest)
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)

        // Pinch uses the coordinator's exact touch frame without changing
        // boundary-arrow ownership.
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: settledFrame)
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
    }

    /// Pencil entry remounts the retained subtitle host. Its render clock can
    /// synchronously emit an empty bootstrap packet before the new viewport
    /// geometry has arrived. That packet must not reproject the already visible
    /// subtitle document at zero width.
    @Test func zeroGeometryRenderClockPacketPreservesTheVisibleSubtitleScene() {
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: snapshot, frameInput: pausedFrameInput)
        let beforeDigest = host.visibleNodeGeometryDigestForTesting
        let beforeRange = host.frameRangeForTesting(segmentID: snapshot.segments[0].id)

        host.applyRenderClockFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 0,
                totalFrames: 0,
                fps: 30,
                segments: [],
                clips: []
            ),
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 0,
                viewportWidth: 0,
                isPlaying: false
            )
        )

        #expect(host.visibleNodeGeometryDigestForTesting == beforeDigest)
        #expect(
            host.frameRangeForTesting(segmentID: snapshot.segments[0].id)
                == beforeRange
        )
    }

    /// At a fixed zoom, ordinary drag input moves the persistent base by
    /// position writes without rebuilding its bounds/text layout.
    @Test func fixedZoomDragTranslatesPersistentVectorNodesWithoutResize() {
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: snapshot, frameInput: pausedFrameInput)
        host.resetVectorSurfaceWriteCountsForTesting()

        var offset: CGFloat = 0
        for step in 0..<24 {
            // Sub-pixel steps are exactly what the independent minX/maxX
            // rounding used to quantize into visible half-point jitter.
            offset -= 0.37
            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: Double(500 + step) / 30.0,
                    playheadFrame: 500 + step,
                    contentOffsetX: offset,
                    contentWidth: 1_000,
                    viewportWidth: 400,
                    isPlaying: false
                )
            )
        }
        let counts = host.vectorSurfaceWriteCountsForTesting
        #expect(counts.position > 0)
        #expect(counts.resize <= 1)
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
    }

    @Test func settlingTickFeedsSegmentSurfaceConsumerWhilePaused() {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(snapshot)
        var consumedCount = 0
        clock.setSegmentSurfaceConsumer { _, _ in
            consumedCount += 1
        }

        // Idle (paused) clock: a settling tick hands the consumer one frame
        // so a freshly attached host can raster without playback.
        clock.requestSettlingTick()
        #expect(consumedCount == 1)
    }

    @Test func replacementSegmentConsumerReceivesIncomingHostGeometry() {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(snapshot)
        clock.seedViewport(
            contentOffsetX: -100,
            contentWidth: 1_000,
            viewportWidth: 400,
            fallbackTime: 10,
            fallbackFrame: 300,
            isPlaying: false
        )

        let outgoingOwner = NSObject()
        clock.setSegmentSurfaceConsumer(owner: outgoingOwner) { _, _ in }
        clock.requestSettlingTick()

        // `TimelineSegmentSurfaceHostView.makeUIView` performs this geometry
        // write before replacing the outgoing consumer.
        clock.updateViewportGeometry(
            contentOffsetX: -420,
            contentWidth: 2_400,
            viewportWidth: 700,
            isPlaying: false
        )
        let incomingOwner = NSObject()
        var incomingFrames: [TimelineFrameInput] = []
        clock.setSegmentSurfaceConsumer(owner: incomingOwner) { _, frameInput in
            incomingFrames.append(frameInput)
        }
        clock.requestSettlingTick()

        // The clock recenters the raw offset around the current playhead. The
        // replacement contract is that it cannot replay the outgoing host's
        // width or viewport into the incoming consumer.
        #expect(incomingFrames.last?.contentOffsetX != -100)
        #expect(incomingFrames.last?.contentWidth == 2_400)
        #expect(incomingFrames.last?.viewportWidth == 700)
    }

    @Test func markerPreviewBridgePublishesSynchronouslyWithoutAClockTick() {
        let clock = TimelineRenderClock()
        let owner = NSObject()
        var received: [TimelineMarkerPreviewUpdate] = []
        clock.setMarkerPreviewConsumer(owner: owner) { update in
            received.append(update)
        }

        let update = TimelineMarkerPreviewUpdate.changed(
            markerID: "marker",
            frame: 640
        )
        clock.publishMarkerPreview(update)

        #expect(received == [update])
        #expect(clock.tickCount == 0)

        clock.removeMarkerPreviewConsumer(owner: owner)
        clock.publishMarkerPreview(.cancelled(markerID: "marker"))
        #expect(received == [update])
    }

    @Test func clipPinchReprojectsBoundsWithFixedChromeAndDeleteMark() {
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig)
        host.applyFrame(
            snapshot: clipSnapshot,
            frameInput: pausedFrameInput
        )
        // The retained scene owns visible arrows in ordinary paused state so
        // frame-to-frame selection never waits for a SwiftUI rematerialization.
        // Delete chrome remains interactive-overlay owned until pinch hides it.
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.fixedDeleteNodeCount == 0)

        host.beginTimelinePinchGeometry(
            scaleX: 1,
            projectFrame: 500
        )
        let baseWidth = host.firstVisibleNodeWidthForTesting
        let baseFontSize = host.firstVisibleNodeFontSizeForTesting
        #expect(baseWidth == 200)
        #expect(baseFontSize == 9)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.fixedDeleteNodeCount == 1)
        #expect(host.visibleChromeUsesIdentityTransformsForTesting)

        host.applyTimelinePinchGeometry(
            scaleX: 2,
            projectFrame: 500
        )
        #expect(host.firstVisibleNodeWidthForTesting == baseWidth * 2)
        #expect(host.firstVisibleNodeFontSizeForTesting == baseFontSize)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.fixedDeleteNodeCount == 1)
        #expect(host.visibleChromeUsesIdentityTransformsForTesting)

        host.resetTimelinePinchGeometry()
        #expect(host.visibleNodeCount == 1)
        #expect(host.fixedTextNodeCount == 1)
        #expect(host.fixedArrowNodeCount == 2)
        #expect(host.fixedDeleteNodeCount == 0)
    }

    @Test func clipMidlineMarkersFollowSharedProjectionBehindClipChrome() {
        let marker = TimelineClipSurfaceMidlineMarker(
            id: "marker-midline",
            frame: 300,
            color: .systemYellow
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: [marker]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)

        #expect(host.visibleMidlineMarkerIDsForTesting == Set([marker.id]))
        let initialCenter = host.midlineMarkerCenterForTesting(id: marker.id)
        #expect(abs((initialCenter?.x ?? .nan) - 300) < 0.001)
        #expect(abs((initialCenter?.y ?? .nan) - 66) < 0.001)
        #expect(
            abs((host.midlineMarkerBottomAnchorForTesting(id: marker.id)?.y ?? .nan) - 74)
                < 0.001
        )
        #expect(host.midlineMarkersDrawBehindClipChromeForTesting)

        host.applyFrame(
            snapshot: clipSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: -100,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        let pannedCenter = host.midlineMarkerCenterForTesting(id: marker.id)
        #expect(abs((pannedCenter?.x ?? .nan) - 200) < 0.001)
        #expect(abs((pannedCenter?.y ?? .nan) - 66) < 0.001)
        #expect(
            abs((host.midlineMarkerBottomAnchorForTesting(id: marker.id)?.y ?? .nan) - 74)
                < 0.001
        )
        #expect(host.midlineMarkersDrawBehindClipChromeForTesting)
    }

    @Test func clipMarkerPreviewUsesSharedProjectionAndCancelRestoresFrame() {
        let marker = TimelineClipSurfaceMidlineMarker(
            id: "preview-marker",
            frame: 300,
            color: .systemYellow
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: [marker]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)

        host.applyMarkerPreview(
            .changed(markerID: marker.id, frame: 350)
        )
        #expect(host.activeMarkerPreviewForTesting?.frame == 350)
        #expect(
            abs(
                (host.midlineMarkerCenterForTesting(id: marker.id)?.x ?? .nan)
                    - 350
            ) < 0.001
        )

        host.applyMarkerPreview(.cancelled(markerID: marker.id))
        #expect(host.activeMarkerPreviewForTesting?.markerID == nil)
        #expect(
            abs(
                (host.midlineMarkerCenterForTesting(id: marker.id)?.x ?? .nan)
                    - 300
            ) < 0.001
        )
    }

    @Test func clipMarkerPreviewCanMoveAnOffscreenMarkerIntoTheViewport() {
        let marker = TimelineClipSurfaceMidlineMarker(
            id: "offscreen-marker",
            frame: 800,
            color: .systemPink
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: [marker]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)
        #expect(host.midlineMarkerCenterForTesting(id: marker.id) == nil)

        host.applyMarkerPreview(
            .changed(markerID: marker.id, frame: 200)
        )

        #expect(host.visibleMidlineMarkerIDsForTesting == Set([marker.id]))
        #expect(
            abs(
                (host.midlineMarkerCenterForTesting(id: marker.id)?.x ?? .nan)
                    - 200
            ) < 0.001
        )
    }

    @Test func committedClipMarkerPreviewWaitsForMatchingConfig() {
        let marker = TimelineClipSurfaceMidlineMarker(
            id: "commit-marker",
            frame: 300,
            color: .systemYellow
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: [marker]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)

        host.applyMarkerPreview(
            .changed(markerID: marker.id, frame: 350)
        )
        host.applyMarkerPreview(
            .committed(markerID: marker.id, frame: 350)
        )
        #expect(host.activeMarkerPreviewForTesting?.frame == 350)
        #expect(
            abs(
                (host.midlineMarkerCenterForTesting(id: marker.id)?.x ?? .nan)
                    - 350
            ) < 0.001
        )

        let committedMarker = TimelineClipSurfaceMidlineMarker(
            id: marker.id,
            frame: 350,
            color: marker.color
        )
        host.configure(clipConfig(midlineMarkers: [committedMarker]))

        #expect(host.activeMarkerPreviewForTesting?.markerID == nil)
        #expect(
            abs(
                (host.midlineMarkerCenterForTesting(id: marker.id)?.x ?? .nan)
                    - 350
            ) < 0.001
        )
    }

    @Test func removedClipMidlineMarkersRecycleWithoutRetainingProjectLayers() {
        let original = TimelineClipSurfaceMidlineMarker(
            id: "removed-marker",
            frame: 300,
            color: .systemYellow
        )
        let replacement = TimelineClipSurfaceMidlineMarker(
            id: "replacement-marker",
            frame: 350,
            color: .systemPink
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig(midlineMarkers: [original]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)
        #expect(host.trackedMidlineMarkerNodeCountForTesting == 1)
        #expect(host.reusableMidlineMarkerNodeCountForTesting == 0)

        host.configure(clipConfig(midlineMarkers: []))
        #expect(host.visibleMidlineMarkerIDsForTesting.isEmpty)
        #expect(host.midlineMarkerCenterForTesting(id: original.id) == nil)
        #expect(host.trackedMidlineMarkerNodeCountForTesting == 0)
        #expect(host.reusableMidlineMarkerNodeCountForTesting == 1)

        host.configure(clipConfig(midlineMarkers: [replacement]))
        host.applyFrame(snapshot: clipSnapshot, frameInput: pausedFrameInput)
        #expect(host.visibleMidlineMarkerIDsForTesting == Set([replacement.id]))
        #expect(host.trackedMidlineMarkerNodeCountForTesting == 1)
        #expect(host.reusableMidlineMarkerNodeCountForTesting == 0)
    }

    @Test func clipArrowsTransferOnLiveFrameBeforeSnapshotSelectionCommits() {
        let first = TimelineSnapshot.Clip(
            id: "clip-1",
            startFrame: 0,
            endFrame: 600,
            title: "First",
            isSelected: true,
            deletesTrailingBoundary: true
        )
        let second = TimelineSnapshot.Clip(
            id: "clip-2",
            startFrame: 600,
            endFrame: 1_000,
            title: "Second",
            isSelected: false,
            deletesTrailingBoundary: false
        )
        let staleSelectionSnapshot = TimelineSnapshot(
            documentVersion: 10,
            totalFrames: 1_000,
            fps: 30,
            segments: [],
            clips: [first, second]
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig)
        host.applyFrame(
            snapshot: staleSelectionSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 15,
                playheadFrame: 500,
                contentOffsetX: -300,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        #expect(host.selectedVisibleClipIDForTesting == "clip-1")
        #expect(host.fixedArrowNodeCount == 2)

        host.applyFrame(
            snapshot: staleSelectionSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 22,
                playheadFrame: 700,
                contentOffsetX: -500,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        #expect(host.selectedVisibleClipIDForTesting == "clip-2")
        #expect(host.fixedArrowNodeCount == 2)
    }

    @Test func clipEditMapPublishesInlineAndSurvivesStaleClockUntilCancel() throws {
        let source = [
            TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 600, title: "A"),
            TimelineSnapshot.Clip(id: "b", startFrame: 600, endFrame: 1_000, title: "B")
        ]
        let destination = [
            TimelineSnapshot.Clip(id: "b", startFrame: 0, endFrame: 400, title: "B"),
            TimelineSnapshot.Clip(id: "a", startFrame: 400, endFrame: 1_000, title: "A")
        ]
        let snapshot = TimelineSnapshot(documentVersion: 10, totalFrames: 1_000,
                                        fps: 30, segments: [], clips: source)
        let input = TimelineFrameInput(playheadTime: 8, playheadFrame: 250,
            contentOffsetX: -50, contentWidth: 1_000, viewportWidth: 400, isPlaying: false)
        let host = TimelineClipSurfaceHostUIView(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
        host.configure(clipConfig)
        host.applyFrame(snapshot: snapshot, frameInput: input)
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(coordinator)
        defer { host.bind(nil) }
        let map = try #require(TimelineClipEditFrameMap(sourceClips: source, clips: destination,
                                                       sourceTotalFrames: 1_000, totalFrames: 1_000))
        #expect(host.selectedVisibleClipIDForTesting == "a")
        let receipt = coordinator.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
        #expect(receipt.allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        #expect(host.fixedArrowNodeCount == 2)

        host.applyFrame(snapshot: snapshot, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        _ = host.applyCommittedSubtitlePresentation(.init(revision: 11, mutationID: "text",
            mutationKind: "text", selectedSegmentID: nil,
            createdUptime: ProcessInfo.processInfo.systemUptime, snapshot: snapshot))
        #expect(host.selectedVisibleClipIDForTesting == "b")

        #expect(coordinator.publishLive(phase: .cancelled, frameRanges: [:]).allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "a")

        #expect(coordinator.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
            .allMountedConsumersApplied)
        let committed = TimelineSnapshot(documentVersion: 11, totalFrames: 1_000,
                                         fps: 30, segments: [], clips: destination)
        let stale = host.applyCommittedSubtitlePresentation(.init(revision: 10, mutationID: "stale",
            mutationKind: "clip_reorder", selectedSegmentID: nil,
            createdUptime: ProcessInfo.processInfo.systemUptime, snapshot: committed))
        #expect(!stale.applied)
        #expect(coordinator.publishLive(phase: .cancelled, frameRanges: [:]).allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "a")
        #expect(coordinator.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
            .allMountedConsumersApplied)
        _ = host.applyCommittedSubtitlePresentation(.init(revision: 11, mutationID: "confirm",
            mutationKind: "clip_reorder", selectedSegmentID: nil,
            createdUptime: ProcessInfo.processInfo.systemUptime, snapshot: committed))
        host.applyFrame(snapshot: snapshot, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        #expect(coordinator.publishLive(phase: .cancelled, frameRanges: [:]).allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        host.applyFrame(snapshot: committed, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")

        host.applyRenderClockFrame(snapshot: snapshot, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")

        let replacement = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(replacement, snapshot: snapshot, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "a")
        #expect(replacement.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
            .allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "b")
    }

    @Test func clipEditDeletionUsesDestinationFrameDomainAndRestoresOnCancel() throws {
        let source = [
            TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 600, title: "A"),
            TimelineSnapshot.Clip(id: "b", startFrame: 600, endFrame: 1_000, title: "B")
        ]
        let destination = [
            TimelineSnapshot.Clip(id: "b", startFrame: 0, endFrame: 400, title: "B")
        ]
        let snapshot = TimelineSnapshot(documentVersion: 10, totalFrames: 1_000,
            fps: 30, segments: [], clips: source)
        let input = TimelineFrameInput(playheadTime: 8, playheadFrame: 250,
            contentOffsetX: 0, contentWidth: 400, viewportWidth: 400, isPlaying: false)
        let host = TimelineClipSurfaceHostUIView(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
        host.configure(clipConfig)
        host.applyFrame(snapshot: snapshot, frameInput: input)
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(coordinator)
        defer { host.bind(nil) }
        let map = try #require(TimelineClipEditFrameMap(sourceClips: source, clips: destination,
            sourceTotalFrames: 1_000, totalFrames: 400))
        #expect(coordinator.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
            .allMountedConsumersApplied)
        #expect(host.visibleNodeCount == 1)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        host.applyRenderClockFrame(snapshot: snapshot, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")
        #expect(coordinator.publishLive(phase: .cancelled, frameRanges: [:]).allMountedConsumersApplied)
        #expect(host.selectedVisibleClipIDForTesting == "a")
        #expect(coordinator.publishLive(phase: .changed, frameRanges: [:], clipEditFrameMap: map)
            .allMountedConsumersApplied)
        let committed = TimelineSnapshot(documentVersion: 11, totalFrames: 400,
            fps: 30, segments: [], clips: destination)
        _ = host.applyCommittedSubtitlePresentation(.init(revision: 11, mutationID: "delete",
            mutationKind: "clip_delete", selectedSegmentID: nil,
            createdUptime: ProcessInfo.processInfo.systemUptime, snapshot: committed))
        host.applyFrame(snapshot: committed, frameInput: input)
        #expect(host.selectedVisibleClipIDForTesting == "b")
    }

    @Test func clipEditOverviewHighlightsDestinationFinalFrame() throws {
        let clipCount = 1_288
        let framesPerClip = 10
        let sourceTotalFrames = clipCount * framesPerClip
        let source = (0..<clipCount).map { index in
            TimelineSnapshot.Clip(
                id: "overview-\(index)",
                startFrame: index * framesPerClip,
                endFrame: (index + 1) * framesPerClip,
                title: "Overview \(index)"
            )
        }
        let deletedIndex = clipCount / 2
        let destination = source.enumerated().compactMap { index, clip -> TimelineSnapshot.Clip? in
            guard index != deletedIndex else { return nil }
            let destinationIndex = index < deletedIndex ? index : index - 1
            return TimelineSnapshot.Clip(
                id: clip.id,
                startFrame: destinationIndex * framesPerClip,
                endFrame: (destinationIndex + 1) * framesPerClip,
                title: clip.title
            )
        }
        let destinationTotalFrames = destination.count * framesPerClip
        let snapshot = TimelineSnapshot(
            documentVersion: 12,
            totalFrames: sourceTotalFrames,
            fps: 30,
            segments: [],
            clips: source
        )
        let input = TimelineFrameInput(
            playheadTime: Double(destinationTotalFrames) / 30,
            playheadFrame: destinationTotalFrames,
            contentOffsetX: 0,
            contentWidth: 400,
            viewportWidth: 400,
            isPlaying: false
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig)
        host.applyFrame(snapshot: snapshot, frameInput: input)
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(coordinator)
        defer { host.bind(nil) }

        let map = try #require(
            TimelineClipEditFrameMap(
                sourceClips: source,
                clips: destination,
                sourceTotalFrames: sourceTotalFrames,
                totalFrames: destinationTotalFrames
            )
        )
        #expect(
            coordinator.publishLive(
                phase: .changed,
                frameRanges: [:],
                clipEditFrameMap: map
            ).allMountedConsumersApplied
        )
        #expect(host.usesOverviewLODForTesting)
        #expect(host.overviewRepresentedClipCountForTesting == destination.count)
        #expect(host.selectedVisibleClipIDForTesting == destination.last?.id)
    }

    @Test func clipSnapshotVersionChangesOnlyWithPresentationTruth() {
        let clips = clipSnapshot.clips
        let first = TimelineClipSurfaceSnapshotVersion.resolve(
            clips: clips,
            isPlaying: false
        )
        #expect(
            first
                == TimelineClipSurfaceSnapshotVersion.resolve(
                    clips: clips,
                    isPlaying: false
                )
        )
        #expect(
            first
                != TimelineClipSurfaceSnapshotVersion.resolve(
                    clips: clips,
                    isPlaying: true
                )
        )
        #expect(
            first
                != TimelineClipSurfaceSnapshotVersion.resolve(
                    clips: clips,
                    isPlaying: false,
                    transitionIdentity: 1
                )
        )
        #expect(
            first
                != TimelineClipSurfaceSnapshotVersion.resolve(
                    clips: clips,
                    isPlaying: false,
                    selectedTransitionLeftClipID: "clip-1",
                    selectedTransitionRightClipID: "clip-2"
                )
        )
        let changedEnd = [
            TimelineSnapshot.Clip(
                id: clips[0].id,
                startFrame: clips[0].startFrame,
                endFrame: clips[0].endFrame + 1,
                title: clips[0].title,
                isSelected: clips[0].isSelected,
                deletesTrailingBoundary:
                    clips[0].deletesTrailingBoundary
            )
        ]
        #expect(
            first
                != TimelineClipSurfaceSnapshotVersion.resolve(
                    clips: changedEnd,
                    isPlaying: false
                )
        )
    }

    @Test func clipVisibilityLookupKeepsPerFrameWorkBounded() {
        let clips = (0..<1_000).map { index in
            TimelineSnapshot.Clip(
                id: "clip-\(index)",
                startFrame: index * 20,
                endFrame: index * 20 + 20,
                title: "Clip \(index)",
                isSelected: false,
                deletesTrailingBoundary: false
            )
        }
        let ordered =
            TimelineClipVectorSurfacePlan.orderedForVisibility(clips)
        let index = TimelineIntervalIndex(
            ordered.enumerated().map { index, clip in
                (id: index, start: clip.startFrame, end: clip.endFrame)
            }
        )
        let range = index.candidateIndexRange(
            overlapping: 9_980...10_040
        )
        #expect(range?.count == 5)
        #expect(range?.lowerBound == 498)
        #expect(range?.upperBound == 502)
    }

    @Test func denseClipSurfaceVirtualizesNodesInside240HzInputBudget() {
        let clipCount = 1_288
        let framesPerClip = 30
        let totalFrames = clipCount * framesPerClip
        let clips = (0..<clipCount).map { index in
            TimelineSnapshot.Clip(
                id: "clip-\(index)",
                startFrame: index * framesPerClip,
                endFrame: (index + 1) * framesPerClip,
                title: "Clip \(index)",
                isSelected: false,
                deletesTrailingBoundary: false
            )
        }
        let snapshot = TimelineSnapshot(
            documentVersion: 88,
            totalFrames: totalFrames,
            fps: 30,
            segments: [],
            clips: clips
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig)
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 3_000,
                contentOffsetX: -2_800,
                contentWidth: CGFloat(totalFrames),
                viewportWidth: 400,
                isPlaying: false
            )
        )
        #expect(host.activeNodeCountForTesting == host.visibleNodeCount)
        #expect(host.residentNodeCountForTesting < 64)

        var sampleMilliseconds: [Double] = []
        sampleMilliseconds.reserveCapacity(240)
        for sampleIndex in 0..<240 {
            let frame = 3_000 + sampleIndex * framesPerClip
            let started = CACurrentMediaTime()
            host.applyFrame(
                snapshot: snapshot,
                frameInput: TimelineFrameInput(
                    playheadTime: Double(frame) / 30,
                    playheadFrame: frame,
                    contentOffsetX: 200 - CGFloat(frame),
                    contentWidth: CGFloat(totalFrames),
                    viewportWidth: 400,
                    isPlaying: false
                )
            )
            sampleMilliseconds.append(
                (CACurrentMediaTime() - started) * 1_000
            )
        }

        let sortedSamples = sampleMilliseconds.sorted()
        let p95Index = Int(
            (Double(sortedSamples.count - 1) * 0.95).rounded()
        )
        let p95Milliseconds = sortedSamples[p95Index]
        let maximumMilliseconds = sortedSamples.last ?? .infinity
        print(
            "dense_clip_surface_240hz_proxy"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95Milliseconds)"
                + " max_ms=\(maximumMilliseconds)"
                + " resident_nodes=\(host.residentNodeCountForTesting)"
                + " visible_nodes=\(host.visibleNodeCount)"
        )
        #expect(p95Milliseconds <= 4.167)
        #expect(maximumMilliseconds <= 4.167)
        #expect(host.activeNodeCountForTesting == host.visibleNodeCount)
        #expect(
            host.residentNodeCountForTesting
                <= host.visibleNodeCount + 64
        )
        #expect(host.residentNodeCountForTesting < 64)
        #expect(host.residentNodeCountForTesting < clipCount)
    }

    @Test func denseClipAndSubtitleFitViewUseOverviewLODInside240HzBudget() {
        let itemCount = 1_288
        let framesPerItem = 30
        let totalFrames = itemCount * framesPerItem
        let clips = (0..<itemCount).map { index in
            TimelineSnapshot.Clip(
                id: "clip-fit-\(index)",
                startFrame: index * framesPerItem,
                endFrame: (index + 1) * framesPerItem,
                title: "Clip \(index)",
                isSelected: false,
                deletesTrailingBoundary: false
            )
        }
        let segments = (0..<itemCount).map { index in
            TimelineSnapshot.Segment(
                id: UUID(),
                startFrame: index * framesPerItem,
                endFrame: index * framesPerItem + 24,
                isGap: false,
                text: "Subtitle \(index)"
            )
        }
        let denseSnapshot = TimelineSnapshot(
            documentVersion: 91,
            totalFrames: totalFrames,
            fps: 30,
            segments: segments,
            clips: clips
        )
        let clipHost = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        clipHost.configure(clipConfig)
        let subtitleHost = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        subtitleHost.configure(config(subtitleFill: .systemBlue))

        func frameInput(_ frame: Int) -> TimelineFrameInput {
            let contentWidth: CGFloat = 400
            let contentX = CGFloat(frame) / CGFloat(totalFrames)
                * contentWidth
            return TimelineFrameInput(
                playheadTime: Double(frame) / 30,
                playheadFrame: frame,
                contentOffsetX: 200 - contentX,
                contentWidth: contentWidth,
                viewportWidth: 400,
                isPlaying: false
            )
        }
        let initialInput = frameInput(totalFrames / 2)
        clipHost.applyFrame(
            snapshot: denseSnapshot,
            frameInput: initialInput
        )
        subtitleHost.applyFrame(
            snapshot: denseSnapshot,
            frameInput: initialInput,
            committedSubtitleRevision: 91
        )
        #expect(clipHost.usesOverviewLODForTesting)
        #expect(clipHost.overviewRepresentedClipCountForTesting == itemCount)
        #expect(clipHost.activeNodeCountForTesting <= 1)
        let initialOverviewRebuilds = clipHost.overviewRebuildCountForTesting

        var sampleMilliseconds: [Double] = []
        sampleMilliseconds.reserveCapacity(240)
        for sampleIndex in 0..<240 {
            let frame = min(
                totalFrames - 1,
                60 + sampleIndex * max(1, totalFrames / 240)
            )
            let input = frameInput(frame)
            let started = CACurrentMediaTime()
            clipHost.applyFrame(snapshot: denseSnapshot, frameInput: input)
            subtitleHost.applyFrame(
                snapshot: denseSnapshot,
                frameInput: input,
                committedSubtitleRevision: 91
            )
            sampleMilliseconds.append(
                (CACurrentMediaTime() - started) * 1_000
            )
        }

        let sortedSamples = sampleMilliseconds.sorted()
        let p95Index = Int(
            (Double(sortedSamples.count - 1) * 0.95).rounded()
        )
        let p95Milliseconds = sortedSamples[p95Index]
        let maximumMilliseconds = sortedSamples.last ?? .infinity
        print(
            "dense_clip_subtitle_fit_240hz_proxy"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95Milliseconds)"
                + " max_ms=\(maximumMilliseconds)"
                + " clip_nodes=\(clipHost.residentNodeCountForTesting)"
                + " subtitle_nodes=\(subtitleHost.residentNodeCountForTesting)"
        )
        #expect(clipHost.usesOverviewLODForTesting)
        #expect(
            clipHost.overviewRebuildCountForTesting
                == initialOverviewRebuilds
        )
        #expect(clipHost.activeNodeCountForTesting <= 1)
        #expect(clipHost.residentNodeCountForTesting < 64)
        #expect(subtitleHost.residentNodeCountForTesting < 64)
        #expect(p95Milliseconds <= 4.167)
        #expect(maximumMilliseconds <= 4.167)

        let overviewRebuildsBeforePinch =
            clipHost.overviewRebuildCountForTesting
        var pinchSampleMilliseconds: [Double] = []
        pinchSampleMilliseconds.reserveCapacity(240)
        clipHost.beginTimelinePinchGeometry(
            scaleX: 1,
            projectFrame: totalFrames / 2
        )
        for sampleIndex in 0..<240 {
            let scale = 1 + CGFloat(sampleIndex) / 478
            let started = CACurrentMediaTime()
            clipHost.applyTimelinePinchGeometry(
                scaleX: scale,
                projectFrame: totalFrames / 2
            )
            pinchSampleMilliseconds.append(
                (CACurrentMediaTime() - started) * 1_000
            )
        }
        clipHost.finishTimelinePinchGeometry(
            scaleX: 1.5,
            projectFrame: totalFrames / 2
        )
        let sortedPinchSamples = pinchSampleMilliseconds.sorted()
        let pinchP95Index = Int(
            (Double(sortedPinchSamples.count - 1) * 0.95).rounded()
        )
        let pinchP95Milliseconds = sortedPinchSamples[pinchP95Index]
        let pinchMaximumMilliseconds =
            sortedPinchSamples.last ?? .infinity
        print(
            "dense_clip_overview_pinch_240hz_proxy"
                + " samples=\(sortedPinchSamples.count)"
                + " p95_ms=\(pinchP95Milliseconds)"
                + " max_ms=\(pinchMaximumMilliseconds)"
                + " overview_rebuilds="
                + "\(clipHost.overviewRebuildCountForTesting)"
        )
        #expect(
            clipHost.overviewRebuildCountForTesting
                == overviewRebuildsBeforePinch
        )
        #expect(pinchP95Milliseconds <= 4.167)
        #expect(pinchMaximumMilliseconds <= 4.167)
        clipHost.resetTimelinePinchGeometry()
    }

    @Test func clipPinchKeepsTheMaterializedWidthAsItsBaseGeometry() {
        let clipCount = 100
        let framesPerClip = 30
        let totalFrames = clipCount * framesPerClip
        let selectedIndex = clipCount / 2
        let clips = (0..<clipCount).map { index in
            TimelineSnapshot.Clip(
                id: "clip-materialized-\(index)",
                startFrame: index * framesPerClip,
                endFrame: (index + 1) * framesPerClip,
                title: "Clip \(index)",
                isSelected: index == selectedIndex,
                deletesTrailingBoundary: false
            )
        }
        let snapshot = TimelineSnapshot(
            documentVersion: 92,
            totalFrames: totalFrames,
            fps: 30,
            segments: [],
            clips: clips
        )
        let host = TimelineClipSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 100)
        )
        host.configure(clipConfig)
        host.configureMaterializedGeometry(contentWidth: 1_200)
        let selectedFrame = selectedIndex * framesPerClip
            + framesPerClip / 2
        let materializedContentX = CGFloat(selectedFrame)
            / CGFloat(totalFrames) * 1_200
        host.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: Double(selectedFrame) / 30,
                playheadFrame: selectedFrame,
                contentOffsetX: 200 - materializedContentX,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )

        host.beginTimelinePinchGeometry(
            scaleX: 1.5,
            projectFrame: selectedFrame
        )

        #expect(host.materializedContentWidthForTesting == 1_200)
        #expect(host.activeBaseContentWidthForTesting == 1_200)
        #expect(host.selectedVisibleClipIDForTesting == clips[selectedIndex].id)
        #expect(
            abs(
                (host.visibleWidthForTesting(
                    clipID: clips[selectedIndex].id
                ) ?? 0) - 18
            ) < 0.001
        )
        host.resetTimelinePinchGeometry()
    }

    @Test func segmentSnapshotVersionIncludesLivePreviewGeometryAndText() {
        let segments = snapshot.segments
        let first = TimelineSegmentSurfaceSnapshotVersion.resolve(
            segments: segments
        )
        #expect(
            first
                == TimelineSegmentSurfaceSnapshotVersion.resolve(
                    segments: segments
                )
        )
        let moved = [
            TimelineSnapshot.Segment(
                id: segments[0].id,
                startFrame: segments[0].startFrame + 1,
                endFrame: segments[0].endFrame + 1,
                isGap: segments[0].isGap,
                text: segments[0].text
            )
        ]
        #expect(
            first
                != TimelineSegmentSurfaceSnapshotVersion.resolve(
                    segments: moved
                )
        )
        let edited = [
            TimelineSnapshot.Segment(
                id: segments[0].id,
                startFrame: segments[0].startFrame,
                endFrame: segments[0].endFrame,
                isGap: segments[0].isGap,
                text: "Changed before save"
            )
        ]
        #expect(
            first
                != TimelineSegmentSurfaceSnapshotVersion.resolve(
                    segments: edited
                )
        )
        let warned = [
            TimelineSnapshot.Segment(
                id: segments[0].id,
                startFrame: segments[0].startFrame,
                endFrame: segments[0].endFrame,
                isGap: segments[0].isGap,
                text: segments[0].text,
                textTone: .warning
            )
        ]
        #expect(
            first
                != TimelineSegmentSurfaceSnapshotVersion.resolve(
                    segments: warned
                )
        )
    }

    @Test func backToBackPinchComposesOntoPendingGPUCommit() {
        let coordinator = TimelinePinchSurfaceCoordinator()
        let retained = RetainedSurfaceProbe()
        let geometry = GeometrySurfaceProbe()
        coordinator.registerSurface(retained)
        coordinator.registerGeometrySurface(geometry)

        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: false,
            projectFrame: 500,
            baseScale: 100
        )
        coordinator.update(
            sourceRole: "timeline_trackpad",
            scaleX: 2,
            projectFrame: 500
        )
        coordinator.finish(
            sourceRole: "timeline_trackpad",
            scaleX: 2,
            projectFrame: 500,
            targetScale: 200
        )

        // Begin the next physical gesture before the retained controller has
        // reported the preceding committed page. Its already-visible 2x GPU
        // base must be preserved rather than rejecting the gesture.
        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: false,
            projectFrame: 501,
            baseScale: 200
        )
        #expect(retained.beginCount == 2)
        #expect(geometry.beginScales == [1, 2])

        coordinator.update(
            sourceRole: "timeline_trackpad",
            scaleX: 0.5,
            projectFrame: 501
        )
        #expect(retained.timelinePinchAppliedScaleX == 1)
        #expect(retained.timelinePinchPresentedProjectFrame == 501)
        #expect(geometry.timelinePinchGeometryScaleX == 1)
        #expect(geometry.timelinePinchGeometryProjectFrame == 501)

        coordinator.cancel(sourceRole: "timeline_trackpad")
    }

    @Test func playbackDuringPinchFansOneProjectFrameToEverySurface() {
        let coordinator = TimelinePinchSurfaceCoordinator()
        let retained = RetainedSurfaceProbe()
        let geometry = GeometrySurfaceProbe()
        coordinator.registerSurface(retained)
        coordinator.registerGeometrySurface(geometry)

        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: true,
            projectFrame: 500,
            baseScale: 100
        )
        coordinator.update(
            sourceRole: "timeline_trackpad",
            scaleX: 1.5,
            projectFrame: 500
        )
        coordinator.applyPlaybackProjectFrame(501)

        #expect(retained.timelinePinchPresentedProjectFrame == 501)
        #expect(geometry.timelinePinchGeometryProjectFrame == 501)
        #expect(retained.timelinePinchAppliedScaleX == 1.5)
        #expect(geometry.timelinePinchGeometryScaleX == 1.5)

        coordinator.cancel(sourceRole: "timeline_trackpad")
    }

    @Test func staleTouchSampleCannotRewindPlaybackPinchFrame() {
        let coordinator = TimelinePinchSurfaceCoordinator()
        let retained = RetainedSurfaceProbe()
        let geometry = GeometrySurfaceProbe()
        coordinator.registerSurface(retained)
        coordinator.registerGeometrySurface(geometry)

        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: true,
            projectFrame: 500,
            baseScale: 100
        )
        coordinator.applyPlaybackProjectFrame(503)

        // A touch callback may still close over the preceding model frame.
        // It changes scale but must keep the newer player-timebase frame.
        coordinator.update(
            sourceRole: "timeline_trackpad",
            scaleX: 1.25,
            projectFrame: 501
        )
        #expect(retained.timelinePinchPresentedProjectFrame == 503)
        #expect(geometry.timelinePinchGeometryProjectFrame == 503)

        coordinator.finish(
            sourceRole: "timeline_trackpad",
            scaleX: 1.25,
            projectFrame: 501,
            targetScale: 125
        )
        #expect(retained.timelinePinchPresentedProjectFrame == 503)
        #expect(geometry.timelinePinchGeometryProjectFrame == 503)

        coordinator.cancel(sourceRole: "timeline_trackpad")
    }

    @Test func pinchCommitWaitsForMatchingFrameWidthAndTotalFrameIdentity() {
        let coordinator = TimelinePinchSurfaceCoordinator()
        let ruler = RetainedSurfaceProbe(role: "probe_ruler")
        let waveform = RetainedSurfaceProbe(role: "probe_waveform")
        let geometry = GeometrySurfaceProbe()
        coordinator.registerSurface(ruler)
        coordinator.registerSurface(waveform)
        coordinator.registerGeometrySurface(geometry)

        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: false,
            projectFrame: 500,
            baseScale: 100
        )
        coordinator.finish(
            sourceRole: "timeline_trackpad",
            scaleX: 2,
            projectFrame: 500,
            targetScale: 200
        )

        ruler.materialize(
            projectFrame: 500,
            contentWidth: 2_000,
            totalFrames: 1_000
        )
        coordinator.retainedSurfaceDidMaterialize(ruler)
        #expect(ruler.commitCount == 0)
        #expect(waveform.commitCount == 0)
        #expect(geometry.resetCount == 0)

        waveform.materialize(
            projectFrame: 500,
            contentWidth: 2_000,
            totalFrames: 999
        )
        coordinator.retainedSurfaceDidMaterialize(waveform)
        #expect(ruler.commitCount == 0)
        #expect(waveform.commitCount == 0)
        #expect(geometry.resetCount == 0)

        // The corrected materialization rechecks the complete barrier even
        // though every participant had already reported once.
        waveform.materialize(
            projectFrame: 500,
            contentWidth: 2_000,
            totalFrames: 1_000
        )
        coordinator.retainedSurfaceDidMaterialize(waveform)
        #expect(ruler.commitCount == 1)
        #expect(waveform.commitCount == 1)
        #expect(geometry.resetCount == 1)
        #expect(ruler.timelinePinchAppliedScaleX == 1)
        #expect(waveform.timelinePinchAppliedScaleX == 1)
    }

    @Test func pinchSettleDeadlineRecoversEvenWhenAllSurfacesMaterializedWithMismatchedTotalFrames() async throws {
        let coordinator = TimelinePinchSurfaceCoordinator()
        let ruler = RetainedSurfaceProbe(role: "probe_ruler")
        let subtitleTrack = RetainedSurfaceProbe(role: "subtitle_frame_track")
        let geometry = GeometrySurfaceProbe()
        coordinator.registerSurface(ruler)
        coordinator.registerSurface(subtitleTrack)
        coordinator.registerGeometrySurface(geometry)

        coordinator.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: false,
            projectFrame: 500,
            baseScale: 100
        )
        coordinator.finish(
            sourceRole: "timeline_trackpad",
            scaleX: 2,
            projectFrame: 500,
            targetScale: 200
        )

        ruler.materialize(
            projectFrame: 500,
            contentWidth: 2_000,
            totalFrames: 80_412
        )
        coordinator.retainedSurfaceDidMaterialize(ruler)
        subtitleTrack.materialize(
            projectFrame: 500,
            contentWidth: 2_000,
            totalFrames: 82_513
        )
        coordinator.retainedSurfaceDidMaterialize(subtitleTrack)

        // All surfaces reported, so pendingCommittedSurfaceIDs is empty while
        // totalFrames stays mismatched: the atomic barrier waits immediately.
        #expect(coordinator.isPinchPresentationActive)
        #expect(geometry.resetCount == 0)

        // Past the 0.6s fail-closed settle deadline, the coordinator must
        // recover instead of locking the timeline permanently.
        try await Task.sleep(nanoseconds: 850_000_000)
        #expect(!coordinator.isPinchPresentationActive)
        #expect(geometry.resetCount >= 1)
    }

    @Test func adjacentVectorHighlightsHaveExactlyOneFrameOwner() {
        let firstContainsBoundary =
            TimelineVectorSurfaceHighlightPolicy.contains(
                projectFrame: 100,
                startFrame: 0,
                endFrame: 100,
                totalFrames: 200
            )
        let secondContainsBoundary =
            TimelineVectorSurfaceHighlightPolicy.contains(
                projectFrame: 100,
                startFrame: 100,
                endFrame: 200,
                totalFrames: 200
            )
        #expect(firstContainsBoundary == false)
        #expect(secondContainsBoundary == true)
        #expect(
            TimelineVectorSurfaceHighlightPolicy.contains(
                projectFrame: 200,
                startFrame: 100,
                endFrame: 200,
                totalFrames: 200
            )
        )
    }

    @Test func committedDuplicateSnapshotIsRejectedBeforeHostInstall() {
        let segmentID = UUID()
        let frameInput = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 30,
            contentOffsetX: 0,
            contentWidth: 1_000,
            viewportWidth: 800,
            isPlaying: false
        )
        let canonicalSnapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 0,
                    endFrame: 30,
                    isGap: false,
                    text: "Canonical"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 800, height: 80)
        )
        host.configure(config(subtitleFill: .systemBlue))
        host.applyFrame(snapshot: canonicalSnapshot, frameInput: frameInput)
        #expect(host.visibleNodeCount == 1)
        #expect(host.frameRangeForTesting(segmentID: segmentID) ==
            SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30))

        let malformedSnapshot = TimelineSnapshot(
            documentVersion: 2,
            totalFrames: 300,
            fps: 30,
            segments: [
                .init(
                    id: segmentID,
                    startFrame: 0,
                    endFrame: 30,
                    isGap: false,
                    text: "Canonical"
                ),
                .init(
                    id: segmentID,
                    startFrame: 40,
                    endFrame: 90,
                    isGap: false,
                    text: "Duplicate"
                )
            ],
            clips: []
        )
        let receipt = host.applyCommittedSubtitlePresentation(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 2,
                mutationID: "duplicate-snapshot",
                mutationKind: "replacement",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: malformedSnapshot
            )
        )

        #expect(!receipt.applied)
        #expect(host.visibleNodeCount == 1)
        #expect(host.frameRangeForTesting(segmentID: segmentID) ==
            SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30))
    }

    /// Interaction visuals are an owned API, not values UI files may recreate.
    /// These source checks deliberately reject the literals that previously
    /// drifted between SwiftUI and retained-layer implementations.
    @Test func subtitleInteractionVisualConstantsStayInVisualContract() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        // The host surface and its retained segment node share one visual
        // contract, so both files are held to it.
        let hostSource = try [
            "Taption/UI/Release/TimelineSegmentSurfaceHostView.swift",
            "Taption/UI/Release/TimelineSegmentSurfaceHostUIView+SegmentNode.swift"
        ].map {
            try String(
                contentsOf: iosRoot.appendingPathComponent($0),
                encoding: .utf8
            )
        }.joined(separator: "\n")
        let requiredNames = [
            "SubtitleSegmentVisualContract.sourceGhostOpacity",
            "SubtitleSegmentVisualContract.sourceGhostStrokeOpacity",
            "SubtitleSegmentVisualContract.dimmedSegmentOpacity",
            "SubtitleSegmentVisualContract.sharpSegmentOpacity",
            "SubtitleSegmentVisualContract.selectedDiamondOpacity",
            "SubtitleSegmentVisualContract.selectedDiamondShadowOpacity",
            "SubtitleSegmentVisualContract.mergeDiamondShadowOpacity",
            "SubtitleSegmentVisualContract.segmentMoveShadowOpacity",
            "SubtitleSegmentVisualContract.diamondGuideOpacity",
            "SubtitleSegmentVisualContract.normalSegmentZ",
            "SubtitleSegmentVisualContract.sourceGhostZ",
            "SubtitleSegmentVisualContract.selectedSegmentZ",
            "SubtitleSegmentVisualContract.movingSegmentZ",
            "SubtitleSegmentVisualContract.overwriteBoundaryZ",
            "SubtitleSegmentVisualContract.inactiveHandleZ",
            "SubtitleSegmentVisualContract.activeHandleZ",
            "SubtitleSegmentVisualContract.boundaryLayerDashPattern",
            "SubtitleSegmentVisualContract.diamondGuideLayerDashPattern"
        ]
        for requiredName in requiredNames {
            #expect(hostSource.contains(requiredName))
        }

        let forbiddenPatterns = [
            #"lineDashPattern\s*=\s*\[\s*[0-9]"#,
            #"(?:sourceGhostLayer|overwriteBoundaryLayer|activeDiamondGuideLayer|activeDiamondLayer)\.zPosition\s*=\s*-?[0-9]"#,
            #"(?:opacity|shadowOpacity)\s*=\s*(?:Float\s*\(\s*)?0\.(?:28|30|58|70|7|76|92)(?![0-9])"#,
            #"withAlphaComponent\(\s*0\.92\s*\)"#
        ]
        for pattern in forbiddenPatterns {
            #expect(
                hostSource.range(
                    of: pattern,
                    options: .regularExpression
                ) == nil
            )
        }

        #expect(
            SubtitleSegmentVisualContract.boundaryLayerDashPattern
                .map(\.doubleValue) == [4, 3]
        )
        #expect(
            SubtitleSegmentVisualContract.diamondGuideLayerDashPattern
                .map(\.doubleValue) == [2, 4]
        )
    }

    @Test func subtitleSnapshotDifferenceRejectsDuplicateIDsWithoutUniqueDictionaryTrap() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hostSource = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineSegmentSurfaceHostView.swift"
            ),
            encoding: .utf8
        )
        #expect(hostSource.contains("duplicateIncomingSegments"))
        #expect(hostSource.contains("duplicateCanonicalSegments"))
        #expect(hostSource.contains("Dictionary(grouping: canonical.segments"))
        #expect(hostSource.contains("Dictionary(grouping: incoming.segments"))
        #expect(!hostSource.contains("uniqueKeysWithValues: canonical.segments"))
    }

    @Test func gapTextEntryReplacesTheTargetBeforeEditingModePublication() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift"
            ),
            encoding: .utf8
        )
        let gapEntry = try #require(
            source.range(of: "let requestedIsGap")
        )
        let modePublication = try #require(
            source.range(of: "let requestedMode", range: gapEntry.upperBound..<source.endIndex)
        )
        let entryBody = String(source[gapEntry.lowerBound..<modePublication.lowerBound])
        #expect(entryBody.contains("if requestedIsGap, case .entry = admission"))
        #expect(entryBody.contains("onAddSubtitleFromSilenceSegmentReturningID"))
        #expect(entryBody.contains("effectiveMode = mode.updatingEditingTarget(createdID)"))
        #expect(entryBody.contains("effectiveSegmentID = createdID"))
        #expect(entryBody.contains("let effectiveIsGap = requestedIsGap && effectiveSegmentID == segmentID"))
    }

    @Test func keyboardRetentionGapInputUsesReturnedIDBeforeFocusTransfer() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
            ),
            encoding: .utf8
        )
        let inputStart = try #require(
            source.range(of: "func handleKeyboardRetentionTextInput")
        )
        let inputEnd = try #require(
            source.range(of: "@discardableResult\n    func createSubtitleFromSelectedSilenceForKeyboardEnter",
                         range: inputStart.upperBound..<source.endIndex)
        )
        let inputBody = String(source[inputStart.lowerBound..<inputEnd.lowerBound])
        let callback = try #require(
            inputBody.range(of: "guard let createdID = onAddSubtitleFromSilenceSegmentReturningID")
        )
        let transfer = try #require(
            inputBody.range(of: "prepareSubtitleEditorTransfer(\n            to: createdID",
                            range: callback.upperBound..<inputBody.endIndex)
        )
        #expect(inputBody.contains("let gapWithSeedText = segment.updatingText(seedText, retainingGap: true)"))
        #expect(!inputBody.contains("onEditSubtitleText(segmentID"))
        #expect(inputBody.contains("beginTimelineSubtitleTextEditing(\n                createdID"))
        #expect(inputBody.contains("beginSubtitleEditorTextEditing(\n                createdID"))
        #expect(callback.lowerBound < transfer.lowerBound)
    }
}
