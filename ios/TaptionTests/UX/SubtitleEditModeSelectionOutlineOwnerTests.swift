import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Taption

/// Owner 00.00.34 (35), device report: "편집모드 자막세그먼트 하이라이트 테두리
/// 안보임" — in edit mode the subtitle segment's selection border is not visible
/// at all.
///
/// ## What actually owns that border
///
/// Under retained-vector ownership the SwiftUI page stopped stroking the plain
/// body outline (`swiftUIPageDrawsSegmentOutline`) because the vector node
/// strokes it and drops it synchronously inside a whole-move callback. That is
/// correct for every segment whose retained pixels are ON SCREEN.
///
/// The editing-session target is the one segment where they are not: its
/// interactive tile paints an OPAQUE cover over the retained node
/// (`SegmentTimelineBlockView`, `coversRetainedTextForEditingSession`:
/// `panelBackground` then `selectedSubtitleSegmentFill`) so the node's pre-edit
/// glyphs cannot bleed through the live text input — and that same tile is
/// built with `drawsCanvasChrome == false`. So the vector node still strokes a
/// perfectly correct 2 pt emphasized border that nobody can see, and no SwiftUI
/// surface draws one. Zero visible owners.
///
/// These tests pin the visible owner, not the merely-applied one.
@MainActor
struct SubtitleEditModeSelectionOutlineOwnerTests {
    private static func segment(
        id: UUID,
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        text: String = "Edit mode selection",
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: end,
            text: text,
            isGap: isGap
        )
    }

    private static let palette = EditorChromePalette(isWhiteModeEnabled: false)

    /// The visible outline owner for one segment, given who covers it.
    ///
    /// The retained node only counts while its pixels are visible: an opaque
    /// editing-session cover above it removes it from this count no matter what
    /// stroke it applied.
    private static func visibleOutlineOwnerCount(
        segment: SubtitleSegment,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        retainedNodeStrokesOutline: Bool,
        isCoveredByEditingSessionTile: Bool,
        drawsEditingSessionCoveredOutline: Bool
    ) -> Int {
        let retainedOwner =
            retainedNodeStrokesOutline && !isCoveredByEditingSessionTile
        let pageOwner = SubtitleLaneBasePresentationOwnerPolicy
            .swiftUIPageDrawsSegmentOutline(
                vectorSceneEnabled: true,
                isGap: segment.isGap,
                isOverlappingSegment: false,
                isBoundaryDragAdjustedSegment: false,
                isMergePreviewSegment: false,
                isEditingSessionCoveredSegment:
                    drawsEditingSessionCoveredOutline
                    && editingSubtitleID == segment.id
            )
        _ = selectedSubtitleID
        return (retainedOwner ? 1 : 0) + (pageOwner ? 1 : 0)
    }

    private static func pageOutlineStyle(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> SegmentTimelineChromeStyle {
        SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette,
            renderWidth: 220,
            displayScale: 3,
            segmentHeight: 44
        )
    }

    private static func strokeAlpha(_ color: Color) -> CGFloat {
        UIColor(color).cgColor.alpha
    }

    /// PRE-FIX FAILURE: `visibleOutlineOwnerCount == 0` for the edit-mode
    /// selection, because the page refused the outline for a plain non-gap
    /// segment and the retained node's own stroke sits under the opaque tile.
    @Test func editModeSelectedSegmentKeepsExactlyOneVisibleOutlineOwner() {
        let editingID = UUID()
        let editing = Self.segment(id: editingID, index: 0, start: 4, end: 6)

        #expect(
            Self.visibleOutlineOwnerCount(
                segment: editing,
                selectedSubtitleID: editingID,
                editingSubtitleID: editingID,
                retainedNodeStrokesOutline: true,
                isCoveredByEditingSessionTile: true,
                drawsEditingSessionCoveredOutline: true
            ) == 1
        )

        let style = Self.pageOutlineStyle(
            segment: editing,
            activeSubtitleID: nil,
            selectedSubtitleID: editingID,
            editingSubtitleID: editingID
        )
        #expect(
            style.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(Self.strokeAlpha(style.stroke) > 0)
    }

    /// The playhead-only highlight is NOT covered, so the retained node stays
    /// the single owner and the page must not add a second stroke.
    @Test func uncoveredSegmentKeepsTheRetainedNodeAsItsOnlyOutlineOwner() {
        let editingID = UUID()
        let neighbourID = UUID()
        let neighbour = Self.segment(
            id: neighbourID,
            index: 1,
            start: 6,
            end: 8,
            text: "Neighbour"
        )

        #expect(
            Self.visibleOutlineOwnerCount(
                segment: neighbour,
                selectedSubtitleID: editingID,
                editingSubtitleID: editingID,
                retainedNodeStrokesOutline: true,
                isCoveredByEditingSessionTile: false,
                drawsEditingSessionCoveredOutline: true
            ) == 1
        )
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: true,
                    isGap: false,
                    isOverlappingSegment: false,
                    isBoundaryDragAdjustedSegment: false,
                    isMergePreviewSegment: false,
                    isEditingSessionCoveredSegment: false
                )
        )
    }

    /// An overlay pass mounted BELOW the interactive tiles must keep refusing
    /// the outline: its stroke would land under the very cover that hid the
    /// retained node, adding invisible work and no border.
    @Test func overlayBelowTheCoverStillRefusesTheEditingSessionOutline() {
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: true,
                    isGap: false,
                    isOverlappingSegment: false,
                    isBoundaryDragAdjustedSegment: false,
                    isMergePreviewSegment: false,
                    isEditingSessionCoveredSegment: false
                )
        )
    }

    /// Selection change inside edit mode: the border follows the new editing
    /// target, and the previous one hands ownership back to the retained node
    /// it no longer covers.
    @Test func selectionChangeInEditModeMovesTheVisibleBorderOwner() {
        let firstID = UUID()
        let secondID = UUID()
        let first = Self.segment(id: firstID, index: 0, start: 4, end: 6)
        let second = Self.segment(
            id: secondID,
            index: 1,
            start: 6,
            end: 8,
            text: "Second"
        )

        for (editingID, covered, uncovered) in [
            (firstID, first, second),
            (secondID, second, first)
        ] {
            #expect(
                Self.visibleOutlineOwnerCount(
                    segment: covered,
                    selectedSubtitleID: editingID,
                    editingSubtitleID: editingID,
                    retainedNodeStrokesOutline: true,
                    isCoveredByEditingSessionTile: true,
                    drawsEditingSessionCoveredOutline: true
                ) == 1
            )
            #expect(
                Self.visibleOutlineOwnerCount(
                    segment: uncovered,
                    selectedSubtitleID: editingID,
                    editingSubtitleID: editingID,
                    retainedNodeStrokesOutline: true,
                    isCoveredByEditingSessionTile: false,
                    drawsEditingSessionCoveredOutline: true
                ) == 1
            )
            let style = Self.pageOutlineStyle(
                segment: covered,
                activeSubtitleID: nil,
                selectedSubtitleID: editingID,
                editingSubtitleID: editingID
            )
            #expect(
                style.lineWidth
                    == SubtitleSegmentVisualContract
                        .emphasizedSegmentOutlineWidth
            )
            #expect(Self.strokeAlpha(style.stroke) > 0)
        }
    }

    /// A live whole-segment move owns every affected segment's pixels, so the
    /// page suppresses its own chrome for them; when the move resolves the set
    /// empties and the emphasized border returns.
    @Test func wholeMoveSuppressesThenRestoresTheEditModeBorder() {
        let editingID = UUID()
        let editing = Self.segment(id: editingID, index: 0, start: 4, end: 6)

        let liveHiddenIDs = SubtitleWholeSegmentMoveCanonicalPixelPolicy
            .hiddenSegmentIDs(
                visualKind: .segmentReorder,
                replacementSegmentIDs: [editingID]
            )
        #expect(liveHiddenIDs.contains(editingID))

        let settledHiddenIDs = SubtitleWholeSegmentMoveCanonicalPixelPolicy
            .hiddenSegmentIDs(
                visualKind: .none,
                replacementSegmentIDs: [editingID]
            )
        #expect(settledHiddenIDs.isEmpty)
        #expect(
            Self.visibleOutlineOwnerCount(
                segment: editing,
                selectedSubtitleID: editingID,
                editingSubtitleID: editingID,
                retainedNodeStrokesOutline: true,
                isCoveredByEditingSessionTile: true,
                drawsEditingSessionCoveredOutline: true
            ) == 1
        )
        let style = Self.pageOutlineStyle(
            segment: editing,
            activeSubtitleID: nil,
            selectedSubtitleID: editingID,
            editingSubtitleID: editingID
        )
        #expect(
            style.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(Self.strokeAlpha(style.stroke) > 0)
    }

    /// The policy alone is insufficient: the opaque editing tile is above the
    /// retained/localized layers. It must invoke the same outline chrome from
    /// inside the tile, where the SwiftUI diamonds are then mounted above it.
    @Test func opaqueEditingTileDrawsItsOwnedOutlineAboveRetainedPixels()
        throws {
        let blockSource = try sourceText(
            "Taption/UI/Release/SegmentTimelineBlockView.swift"
        )
        #expect(
            blockSource.contains(
                "if drawsCanvasChrome || coversRetainedTextForEditingSession"
            )
        )

        let trackSource = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        #expect(trackSource.contains("let ownsInlineEditingOverlay ="))
        #expect(
            trackSource.contains(
                "swiftUIPageDrawsSegmentOutline:\n"
                    + "                                SubtitleLaneBasePresentationOwnerPolicy"
            )
        )
        #expect(trackSource.contains("showsVisual: swiftUIPageOwnsDiamondPixels"))
    }

    /// The border must also survive the state the owner's v31 fix covered: a
    /// carried-over selection on the FIRST edit-mode frame, with the playhead
    /// outside the selected range. The retained node is the owner here (that
    /// segment is only covered once an editing session opens on it).
    @Test func firstEditModeFrameStrokesTheCarriedSelectionOnTheRetainedNode()
        throws {
        let selectedID = UUID()
        let playheadID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(
                    id: playheadID,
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
        host.configure(
            Self.surfaceConfig(selectedSegmentID: selectedID)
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

        let outline = try #require(
            host.bodyOutlineStyleForTesting(segmentID: selectedID)
        )
        #expect(
            outline.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(outline.opacity > 0)
        #expect((outline.strokeColor?.alpha ?? 0) > 0)

        let geometry = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: selectedID)
        )
        #expect(
            geometry.paintedInsideExtent
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(geometry.paintedOutsideExtent == 0)
    }

    /// Selection change while already in edit mode, on the retained node: the
    /// new selection reaches the full emphasized stroke and the old one falls
    /// back to the inactive width on the same pass.
    @Test func retainedNodeMovesTheEmphasizedStrokeOnSelectionChange() throws {
        let firstID = UUID()
        let secondID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(
                    id: firstID,
                    startFrame: 0,
                    endFrame: 100,
                    isGap: false,
                    text: "First"
                ),
                .init(
                    id: secondID,
                    startFrame: 400,
                    endFrame: 500,
                    isGap: false,
                    text: "Second"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        let frameInput = TimelineFrameInput(
            playheadTime: 0,
            playheadFrame: 700,
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 900,
            isPlaying: false
        )

        host.configure(Self.surfaceConfig(selectedSegmentID: firstID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)
        host.configure(Self.surfaceConfig(selectedSegmentID: secondID))
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)

        let selected = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: secondID)
        )
        let deselected = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: firstID)
        )
        #expect(
            selected.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(
            selected.paintedInsideExtent
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(
            deselected.lineWidth
                == SubtitleSegmentVisualContract.segmentOutlineWidth
        )
        #expect(
            (host.bodyOutlineStyleForTesting(segmentID: secondID)?
                .strokeColor?.alpha ?? 0) > 0
        )
    }

    /// After a whole-segment move resolves, the retained node's emphasized
    /// border returns at full opacity and full painted width — the move drops
    /// it through `hidesCanonicalBodyOutline`, and the restored width has to
    /// rebuild the inset path with it.
    @Test func retainedNodeRestoresTheEmphasizedBorderAfterAMove() throws {
        let movingID = UUID()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 900,
            fps: 30,
            segments: [
                .init(
                    id: movingID,
                    startFrame: 200,
                    endFrame: 400,
                    isGap: false,
                    text: "Moving"
                )
            ],
            clips: []
        )
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let frameInput = TimelineFrameInput(
            playheadTime: 0,
            playheadFrame: 700,
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 900,
            isPlaying: false
        )
        host.configure(Self.surfaceConfig(selectedSegmentID: movingID))
        host.bindCommittedSubtitlePresentationCoordinator(coordinator)
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                movingID: SubtitleBoundaryFrameRange(
                    startFrame: 300,
                    endFrame: 500
                )
            ],
            selectedSegmentID: movingID,
            sharpSegmentIDs: [movingID]
        )
        let live = try #require(
            host.bodyOutlineStyleForTesting(segmentID: movingID)
        )
        #expect(live.opacity == 0)

        _ = coordinator.publishLive(phase: .cancelled, frameRanges: [:])
        host.applyFrame(snapshot: snapshot, frameInput: frameInput)

        let restored = try #require(
            host.bodyOutlineStyleForTesting(segmentID: movingID)
        )
        #expect(restored.opacity > 0)
        #expect(
            restored.lineWidth
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect((restored.strokeColor?.alpha ?? 0) > 0)
        let geometry = try #require(
            host.bodyOutlineGeometryForTesting(segmentID: movingID)
        )
        #expect(
            geometry.paintedInsideExtent
                == SubtitleSegmentVisualContract.emphasizedSegmentOutlineWidth
        )
        #expect(geometry.paintedOutsideExtent == 0)
        host.bindCommittedSubtitlePresentationCoordinator(nil)
    }

    private static func surfaceConfig(
        selectedSegmentID: UUID?
    ) -> TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: .systemBlue,
            selectedFillColor: .systemBlue,
            inactiveStrokeColor: .gray,
            selectedStrokeColor: .cyan,
            textColor: .white,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: UIColor.white.withAlphaComponent(0.56),
            arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
            fontSize: 15,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 6,
            displayScale: 3,
            selectedSegmentID: selectedSegmentID
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
