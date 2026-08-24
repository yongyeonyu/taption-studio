import CoreGraphics
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Owner defect "이동 모드에서 두번째 줄 회색" (build 34, third recurrence).
///
/// The retained subtitle page is a `UIHostingController` whose root view is
/// replaced only when
/// `TimelineLiveSurfacePresentationPolicy.shouldRefreshMaterializedContent`
/// says so. During a live gesture that gate answers only to a changed
/// `TimelineLiveSurfaceMaterializationIdentity`, and a whole-segment move moves
/// none of the frame/selection/edit members: the playhead does not move, the
/// document is not committed until release, and selection/edit IDs are the same
/// before and after the move begins. The hosted page therefore kept its
/// PRE-GESTURE props for the entire drag, so `suppressesCanonicalPixels` — a
/// gate that already existed — was structurally dead, and the editing-session
/// target kept drawing its opaque cover tile plus its own single-ink
/// `palette.primaryText` text copy above the retained node.
///
/// Field counts behind that claim: builds 27-34 logged 111
/// `subtitle_whole_move_packet_fanout` records against 0
/// `subtitle_whole_move_swiftui_suppression_reconciled` records across 8
/// sessions.
///
/// Every test below runs the REAL gesture manager, the REAL identity builder
/// and the REAL host gate. The `legacy…` control mirrors the pre-fix identity
/// member list, so each proof carries its own negative control with numbers.
@MainActor
struct SubtitleWholeMoveRetainedPageIdentityTests {
    /// The identity members a whole-segment move does NOT move. Frozen exactly
    /// like the reported gesture: no playhead movement, no commit, no zoom.
    private static let frozenFrame = 4_200
    private static let frozenTotalFrames = 101_557

    /// The pre-fix subtitle-lane owner identity, member for member.
    private struct LegacySubtitleLaneOwnerIdentity: Hashable {
        let subtitlesRevision: Int
        let selectedSubtitleID: UUID?
        let activeSubtitleID: UUID?
        let editingSubtitleID: UUID?
        let focusedEditingSubtitleID: UUID?
    }

    /// `TimelineRetainedContentTranslationHost.updateUIViewController` reduced
    /// to the decision under test: while the lane is live, the hosted root view
    /// is replaced only when the materialization identity changed.
    private final class RetainedPageHostProbe {
        private(set) var hostedOwnerIdentity: AnyHashable
        private(set) var materializedIdentity: TimelineLiveSurfaceMaterializationIdentity
        private(set) var rehostCount = 0

        init(initialOwnerIdentity: AnyHashable) {
            hostedOwnerIdentity = initialOwnerIdentity
            materializedIdentity = RetainedPageHostProbe
                .laneIdentity(owner: initialOwnerIdentity)
        }

        /// The subtitle lane's identity with every member except
        /// `ownerIdentity` frozen — the exact state during a whole-segment
        /// move.
        static func laneIdentity(
            owner: AnyHashable
        ) -> TimelineLiveSurfaceMaterializationIdentity {
            TimelineLiveSurfaceMaterializationIdentity(
                materializationFrame: frozenFrame,
                committedFrame: frozenFrame,
                totalFrames: frozenTotalFrames,
                ownerIdentity: owner,
                contentInvalidationID: nil,
                activeSubtitleText: "두 번째 줄",
                documentVersion: 7
            )
        }

        /// One SwiftUI update pass for the retained host while a finger is down.
        @discardableResult
        func update(ownerIdentity: AnyHashable) -> Bool {
            let current = RetainedPageHostProbe.laneIdentity(owner: ownerIdentity)
            guard TimelineLiveSurfacePresentationPolicy
                .shouldRefreshMaterializedContent(
                    isLiveTranslationActive: true,
                    currentIdentity: current,
                    materializedIdentity: materializedIdentity
                ) else {
                return false
            }
            // controller.updateRootView(...) + controller.didMaterialize(...)
            hostedOwnerIdentity = ownerIdentity
            materializedIdentity = current
            rehostCount += 1
            return true
        }
    }

    private static func range(
        _ startFrame: Int,
        _ endFrame: Int
    ) -> SubtitleBoundaryFrameRange {
        SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
    }

    private static func identity(
        _ manager: SubtitleFrameTrackGestureManager,
        editingSubtitleID: UUID? = nil,
        selectedSubtitleID: UUID? = nil
    ) -> SubtitleFrameTrackRetainedContentIdentity {
        SubtitleFrameTrackRetainedContentIdentity.make(
            subtitlesRevision: 12,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: nil,
            editingSubtitleID: editingSubtitleID,
            focusedEditingSubtitleID: editingSubtitleID,
            gestureManager: manager
        )
    }

    private static func legacyIdentity(
        editingSubtitleID: UUID? = nil,
        selectedSubtitleID: UUID? = nil
    ) -> LegacySubtitleLaneOwnerIdentity {
        LegacySubtitleLaneOwnerIdentity(
            subtitlesRevision: 12,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: nil,
            editingSubtitleID: editingSubtitleID,
            focusedEditingSubtitleID: editingSubtitleID
        )
    }

    private static func startedMoveManager(
        movingID: UUID
    ) -> SubtitleFrameTrackGestureManager {
        let manager = SubtitleFrameTrackGestureManager()
        manager.activeSegmentMoveDragKey = "\(movingID.uuidString)-center"
        manager.activeSegmentMoveVisualKind = .segmentReorder
        return manager
    }

    // MARK: - 1. The replacement set is part of the lane's content identity

    /// The identity must move when — and only when — a segment enters or leaves
    /// the live replacement set. Per-input-frame preview updates (the finger
    /// sliding inside the same neighbour span) must leave it untouched, or the
    /// re-host would move from "once per move" to "once per input frame".
    @Test func replacementSetEntersTheIdentityAndMovesOnlyAtSetChanges() throws {
        let movingID = UUID()
        let crossedID = UUID()
        let manager = Self.startedMoveManager(movingID: movingID)

        let atRest = Self.identity(manager, editingSubtitleID: movingID)
        #expect(atRest.wholeSegmentMoveSuppressedSegmentIDs.isEmpty)

        // Move begin: the retained lane takes over the moved segment.
        manager.applyBoundaryPreviewFrameRanges([movingID: Self.range(300, 400)])
        let atMoveBegin = Self.identity(manager, editingSubtitleID: movingID)
        #expect(atMoveBegin.wholeSegmentMoveSuppressedSegmentIDs == [movingID])
        #expect(atMoveBegin != atRest)

        // 60 ordinary input frames: only the live frame range moves.
        var perFrameIdentities: Set<SubtitleFrameTrackRetainedContentIdentity> = []
        for frame in 1 ... 60 {
            manager.applyBoundaryPreviewFrameRanges([
                movingID: Self.range(300 + frame, 400 + frame)
            ])
            perFrameIdentities.insert(
                Self.identity(manager, editingSubtitleID: movingID)
            )
        }
        #expect(perFrameIdentities == [atMoveBegin])

        // An accumulated crossing is a real set change and must re-host.
        manager.applyBoundaryPreviewFrameRanges([
            movingID: Self.range(400, 500),
            crossedID: Self.range(300, 400)
        ])
        let afterCrossing = Self.identity(manager, editingSubtitleID: movingID)
        #expect(
            afterCrossing.wholeSegmentMoveSuppressedSegmentIDs
                == [movingID, crossedID]
        )
        #expect(afterCrossing != atMoveBegin)

        // Release/cancel hands every segment back to its canonical pixels.
        manager.activeSegmentMoveDragKey = nil
        manager.applyBoundaryPreviewFrameRanges([:])
        let afterCancel = Self.identity(manager, editingSubtitleID: movingID)
        #expect(afterCancel.wholeSegmentMoveSuppressedSegmentIDs.isEmpty)
        #expect(afterCancel == atRest)
    }

    /// Fail-closed: a non-whole-move gesture (ordinary boundary trim) must not
    /// put anything in the identity, so trimming keeps the exact same
    /// frozen-page behaviour it has today.
    @Test func boundaryTrimNeverEntersTheWholeMoveIdentityMember() {
        let segmentID = UUID()
        let manager = SubtitleFrameTrackGestureManager()
        manager.activeBoundaryDragKey = "\(segmentID.uuidString)-end-singleEdge"

        let atRest = Self.identity(manager)
        manager.applyBoundaryPreviewFrameRanges([segmentID: Self.range(10, 90)])
        let duringTrim = Self.identity(manager)

        #expect(duringTrim.wholeSegmentMoveSuppressedSegmentIDs.isEmpty)
        #expect(duringTrim == atRest)
    }

    // MARK: - 2. The frozen retained host re-hosts exactly at the set changes

    /// The host-level proof: with `isLiveTranslationActive` true and every
    /// other identity member frozen, the page must be re-hosted exactly at the
    /// move's set changes and at nothing else.
    @Test func liveHostRehostsOnceForTheMoveAndOnceForTheRelease() {
        let movingID = UUID()
        let manager = Self.startedMoveManager(movingID: movingID)

        let host = RetainedPageHostProbe(
            initialOwnerIdentity: AnyHashable(
                Self.identity(manager, editingSubtitleID: movingID)
            )
        )
        let legacyHost = RetainedPageHostProbe(
            initialOwnerIdentity: AnyHashable(
                Self.legacyIdentity(editingSubtitleID: movingID)
            )
        )

        func pushUpdate() {
            host.update(
                ownerIdentity: AnyHashable(
                    Self.identity(manager, editingSubtitleID: movingID)
                )
            )
            legacyHost.update(
                ownerIdentity: AnyHashable(
                    Self.legacyIdentity(editingSubtitleID: movingID)
                )
            )
        }

        // Move begin.
        manager.applyBoundaryPreviewFrameRanges([movingID: Self.range(300, 400)])
        pushUpdate()
        #expect(host.rehostCount == 1)

        // 60 ordinary input frames.
        for frame in 1 ... 60 {
            manager.applyBoundaryPreviewFrameRanges([
                movingID: Self.range(300 + frame, 400 + frame)
            ])
            pushUpdate()
        }
        #expect(host.rehostCount == 1)

        // Release.
        manager.activeSegmentMoveDragKey = nil
        manager.applyBoundaryPreviewFrameRanges([:])
        pushUpdate()
        #expect(host.rehostCount == 2)

        // Negative control, same 62 update passes: the pre-fix identity never
        // moves, so the host never replaces the root view and every
        // body-derived gate inside the page stays frozen at its pre-gesture
        // value. This is the measured 111-fanout / 0-reconciled world.
        #expect(legacyHost.rehostCount == 0)
    }

    // MARK: - 3. End-to-end: the editing target's stale tile actually goes away

    /// The visible proof. The moved segment owns the edit session, so the page
    /// draws the opaque `panelBackground` + `selectedSubtitleSegmentFill` cover
    /// tile and its own text copy (`SegmentTimelineBlockView` non-gap branch,
    /// `coversRetainedTextForEditingSession`). Rendered over a known backdrop:
    ///
    /// - settled: the tile paints (ink > 0),
    /// - during the live move, after the host update: the tile is gone (ink
    ///   == 0) — the `.opacity(suppressesCanonicalPixels ? 0 : 1)` gate covers
    ///   the editing-session-target branch, fill, text and chrome together,
    /// - after cancel: the tile returns.
    ///
    /// With the pre-fix identity the same 3 phases never re-host, so the stale
    /// tile is still painting at the source frame range while the finger moves
    /// the retained replacement — the reported gray row.
    @Test func liveMoveRemovesTheEditingTargetsStaleCoverTileFromThePage() throws {
        let movingID = UUID()
        let manager = Self.startedMoveManager(movingID: movingID)
        // The block AND its segment must carry the moved ID: the page keys both
        // `suppressesCanonicalPixels` and `isEditingSessionTarget` off
        // `block.segment.id`.
        let segment = SubtitleSegment(
            id: movingID,
            index: 2,
            start: 10,
            end: 14,
            text: "두 번째 줄"
        )
        let block = SegmentTimelineBlock(
            id: movingID,
            segment: segment,
            startFrame: 300,
            endFrame: 400
        )

        let restIdentity = Self.identity(manager, editingSubtitleID: movingID)
        let host = RetainedPageHostProbe(
            initialOwnerIdentity: AnyHashable(restIdentity)
        )
        let legacyHost = RetainedPageHostProbe(
            initialOwnerIdentity: AnyHashable(
                Self.legacyIdentity(editingSubtitleID: movingID)
            )
        )

        func hostedInk() throws -> Int {
            let hosted = try #require(
                host.hostedOwnerIdentity.base
                    as? SubtitleFrameTrackRetainedContentIdentity
            )
            return try Self.pageInkPixelCount(
                block: block,
                editingSegmentID: movingID,
                suppressesCanonicalPixels: hosted
                    .wholeSegmentMoveSuppressedSegmentIDs
                    .contains(movingID)
            )
        }

        let settledInk = try hostedInk()
        // Fixture self-check: the editing-session target is the branch that
        // adds the OPAQUE cover tile on top of the text copy, so it must paint
        // strictly more than the same block without an edit session. Without
        // this the whole fixture could silently measure the transparent branch.
        let nonEditingTargetInk = try Self.pageInkPixelCount(
            block: block,
            editingSegmentID: nil,
            suppressesCanonicalPixels: false
        )
        #expect(settledInk > nonEditingTargetInk)
        #expect(nonEditingTargetInk > 0)
        defer {
            print(
                "subtitle_whole_move_page_tile_ink"
                    + " settled_px=\(settledInk)"
                    + " non_editing_target_px=\(nonEditingTargetInk)"
                    + " rehost_count=\(host.rehostCount)"
                    + " legacy_rehost_count=\(legacyHost.rehostCount)"
            )
        }

        manager.applyBoundaryPreviewFrameRanges([movingID: Self.range(500, 600)])
        host.update(
            ownerIdentity: AnyHashable(
                Self.identity(manager, editingSubtitleID: movingID)
            )
        )
        legacyHost.update(
            ownerIdentity: AnyHashable(
                Self.legacyIdentity(editingSubtitleID: movingID)
            )
        )
        let liveInk = try hostedInk()
        #expect(host.rehostCount == 1)
        #expect(
            liveInk == 0,
            """
            stale editing-target tile survived the live move: \(liveInk) ink px \
            (settled \(settledInk) px)
            """
        )

        manager.activeSegmentMoveDragKey = nil
        manager.applyBoundaryPreviewFrameRanges([:])
        host.update(
            ownerIdentity: AnyHashable(
                Self.identity(manager, editingSubtitleID: movingID)
            )
        )
        let restoredInk = try hostedInk()
        #expect(host.rehostCount == 2)
        #expect(restoredInk == settledInk)

        // Negative control: the pre-fix identity never re-hosts, so the page
        // the user is looking at is still the settled one and its tile is
        // still painting `settledInk` pixels during the live move.
        #expect(legacyHost.rehostCount == 0)
        let legacyHosted = try #require(
            legacyHost.hostedOwnerIdentity.base as? LegacySubtitleLaneOwnerIdentity
        )
        #expect(legacyHosted == Self.legacyIdentity(editingSubtitleID: movingID))
        let legacyInk = try Self.pageInkPixelCount(
            block: block,
            editingSegmentID: movingID,
            // The pre-fix page can only carry its pre-gesture prop.
            suppressesCanonicalPixels: false
        )
        #expect(legacyInk == settledInk)
        #expect(legacyInk > 0)
    }

    // MARK: - 4. Per-input-frame cost

    /// The identity gained one hashed member, and the member is a small set
    /// that is copy-on-write shared with the gesture manager. Building it and
    /// running the host gate on every input frame of a 2,000-frame drag must
    /// stay far inside the 4.167 ms synchronous input budget, and must produce
    /// zero re-hosts.
    @Test func perInputFrameIdentityAndGateStayInsideTheInputBudget() {
        let movingID = UUID()
        let crossedID = UUID()
        let manager = Self.startedMoveManager(movingID: movingID)
        manager.applyBoundaryPreviewFrameRanges([
            movingID: Self.range(300, 400),
            crossedID: Self.range(100, 200)
        ])
        let host = RetainedPageHostProbe(
            initialOwnerIdentity: AnyHashable(
                Self.identity(manager, editingSubtitleID: movingID)
            )
        )

        var maximumMilliseconds = 0.0
        var samples: [Double] = []
        samples.reserveCapacity(2_000)
        for _ in 0 ..< 2_000 {
            let startedAt = ProcessInfo.processInfo.systemUptime
            let identity = Self.identity(manager, editingSubtitleID: movingID)
            host.update(ownerIdentity: AnyHashable(identity))
            let elapsed =
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            samples.append(elapsed)
            maximumMilliseconds = max(maximumMilliseconds, elapsed)
        }
        let sortedSamples = samples.sorted()
        let p95 = sortedSamples[
            Int((Double(sortedSamples.count - 1) * 0.95).rounded())
        ]
        print(
            "subtitle_whole_move_identity_gate_cost"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95)"
                + " max_ms=\(maximumMilliseconds)"
                + " rehost_count=\(host.rehostCount)"
        )

        #expect(host.rehostCount == 0)
        #expect(p95 <= 4.167)
        #expect(maximumMilliseconds <= 4.167)
    }

    // MARK: - Page rendering

    /// Renders one `SegmentTimelineBlockView` over an opaque backdrop and
    /// counts the pixels the block painted. `0` means the page drew nothing at
    /// all for this segment — fill, text and chrome together.
    private static func pageInkPixelCount(
        block: SegmentTimelineBlock,
        editingSegmentID: UUID?,
        suppressesCanonicalPixels: Bool
    ) throws -> Int {
        let size = CGSize(width: 160, height: 44)
        let backdrop = Color(
            .sRGB,
            red: 0,
            green: 1,
            blue: 0,
            opacity: 1
        )
        let page = ZStack(alignment: .topLeading) {
            backdrop
            SegmentTimelineBlockView(
                block: block,
                accentTheme: .blue,
                paletteIdentity: EditorAccentTheme.blue.rawValue,
                isActive: true,
                isSelected: true,
                isTextEditing: false,
                hasUnsavedTextChange: false,
                isLongPressSelected: false,
                isOverlappingSegment: false,
                isBoundaryDragAdjustedSegment: false,
                staticDisplayLines: nil,
                usesRetainedStaticTextLayer: false,
                suppressesCanonicalPixels: suppressesCanonicalPixels,
                onTouchSelectSegment: { _ in },
                onSelectSegment: { _, _ in },
                onAddSubtitleFromSilenceSegment: { _ in },
                activeEditingSegmentID: editingSegmentID,
                keyboardNavigationController:
                    EditorTextInputNavigationController(),
                onDismissEditingTouch: {},
                onBeginTextEditing: { _ in },
                onEditText: { _, _ in },
                onTextFocusChanged: { _, _ in },
                displayWidth: size.width,
                textEdgeInset: 6,
                contentWidth: 1_000,
                contentStartX: 0,
                contentTopY: 0,
                totalFrames: 1_000,
                drawsCanvasChrome: false,
                isInteractionLocked: true
            )
            .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.editorInterfaceSettings, EditorInterfaceSettings())

        let renderer = ImageRenderer(content: page)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try nonBackdropPixelCount(of: image)
    }

    /// Counts pixels that are not the pure-green backdrop.
    private static func nonBackdropPixelCount(of image: CGImage) throws -> Int {
        let width = image.width
        let height = image.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(
            CGContext(
                data: &buffer,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.draw(
            image,
            in: CGRect(x: 0, y: 0, width: width, height: height)
        )
        var count = 0
        for index in stride(from: 0, to: buffer.count, by: 4) {
            let red = Int(buffer[index])
            let green = Int(buffer[index + 1])
            let blue = Int(buffer[index + 2])
            // Anything the block painted moves at least one channel well off
            // the pure-green backdrop.
            if red > 8 || blue > 8 || green < 247 {
                count += 1
            }
        }
        return count
    }
}
