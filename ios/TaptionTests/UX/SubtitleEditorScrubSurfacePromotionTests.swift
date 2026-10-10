import Foundation
import Testing
import UIKit
@testable import Taption

/// Owner (07-29): the retained scrub transcript is promoted to the subtitle
/// editor's always-on surface ("자막에디터는 스크롤 될 때랑 멈췄을 때 ui가 바뀌면
/// 안된다"). These tests pin the promotion policy truth table, the kill
/// switch (`AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0` restores the legacy transient
/// surface) and the 240Hz resting budget: a resting reconfigure must reuse the
/// row-presentation packets instead of rebuilding them per frame.
struct SubtitleEditorScrubSurfacePromotionTests {
    @MainActor
    @Test func hardwareKeyboardCaretReachesRetainedRowWithoutRebuildingOrScrolling() throws {
        let fixture = HostFixture(subtitleCount: 3)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 500, height: 200)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false, exposedRowID: nil)
        fixture.host.layoutIfNeeded()
        let store = EditorTextSynchronizationStore()
        fixture.host.setTextSynchronizationStore(store)
        let id = fixture.segments[0].id
        let packets = fixture.builtPacketCount
        let offset = fixture.host.contentOffsetYForTesting
        store.synchronize(.init(segmentID: id, text: "한글 👋 커서", selectedRange: NSRange(location: 6, length: 0)))
        let display = try #require(fixture.host.synchronizedTextDisplayForTesting(id: id))
        let firstRect = try #require(display.mirroredCaretRect)
        #expect(display.text == "한글 👋 커서")
        #expect(display.mirroredSelection == NSRange(location: 6, length: 0))
        store.synchronize(.init(segmentID: id, text: "한글 👋 커서", selectedRange: NSRange(location: 0, length: 0)))
        #expect(try #require(display.mirroredCaretRect).minX < firstRect.minX)
        #expect(fixture.builtPacketCount == packets)
        #expect(fixture.host.contentOffsetYForTesting == offset)
        #expect(!fixture.host.hasExposureMaskForTesting)
        #expect(!display.canBecomeFirstResponder && !display.isUserInteractionEnabled)
    }

    @MainActor
    @Test func retainedCaretChangesRowsAndClearsWhenTheStoreDisconnects() throws {
        let fixture = HostFixture(subtitleCount: 3)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 500, height: 200)
        fixture.configure(revision: 1)
        fixture.host.layoutIfNeeded()
        let store = EditorTextSynchronizationStore()
        fixture.host.setTextSynchronizationStore(store)
        let firstID = fixture.segments[0].id, nextID = fixture.segments[1].id
        store.synchronize(.init(segmentID: firstID, text: "first", selectedRange: NSRange(location: 2, length: 0)))
        #expect(fixture.host.synchronizedTextDisplayForTesting(id: firstID) != nil)
        store.synchronize(.init(segmentID: nextID, text: "next", selectedRange: NSRange(location: 0, length: 2)))
        #expect(fixture.host.synchronizedTextDisplayForTesting(id: firstID) == nil)
        let display = try #require(fixture.host.synchronizedTextDisplayForTesting(id: nextID))
        #expect(!display.mirroredHighlightRects.isEmpty)
        fixture.host.setTextSynchronizationStore(nil)
        #expect(fixture.host.synchronizedTextDisplayForTesting(id: nextID) == nil)
        store.synchronize(.init(segmentID: nextID, text: "stale", selectedRange: NSRange(location: 1, length: 0)))
        #expect(fixture.host.synchronizedTextDisplayForTesting(id: nextID) == nil)
    }

    @MainActor
    @Test func clipEditSplitTopologyReordersWithoutRebuildingUnchangedTextAndCancels() {
        let fixture = HostFixture(subtitleCount: 1)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1)
        fixture.host.layoutIfNeeded()
        let split = [SubtitleSegment(index: 1, start: 0, end: 1, text: "one"),
                     SubtitleSegment(index: 2, start: 1, end: 2, text: "two")]
        let topology = SubtitleTimelineClipEditTopology(
            id: UUID(), canonicalRevision: 1,
            snapshot: .build(documentVersion: 1, subtitles: split, clips: [], totalFrames: 60, fps: 30),
            subtitles: split,
            sourceSubtitleIDBySegmentID: Dictionary(uniqueKeysWithValues: split.map { ($0.id, fixture.segments[0].id) }))
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        fixture.host.setSubtitlePresentationCoordinator(broker)
        func publish() -> SubtitleTimelineCommittedPresentationCoordinator.PublishSummary {
            broker.publishLive(
                phase: .changed, replacesAllFrameRanges: true,
                orderedFrameRangeTopologyID: topology.id,
                orderedFrameRangeSegmentIDs: split.map(\.id),
                orderedFrameRanges: [.init(startFrame: 30, endFrame: 60), .init(startFrame: 0, endFrame: 30)],
                presentationOrderRowOffsets: [1, 0], presentationPrefixMaximumEndFrames: [30, 60],
                presentationSubtitleFrameRuns: [0...60], frameRanges: [:], clipEditTopology: topology)
        }
        #expect(publish().allMountedConsumersApplied)
        #expect(fixture.host.renderedSubtitleIDsForTesting == [split[1].id, split[0].id])
        let builds = fixture.builtPacketCount
        #expect(publish().allMountedConsumersApplied)
        #expect(fixture.builtPacketCount == builds)
        _ = broker.publishLive(phase: .cancelled, frameRanges: [:])
        #expect(fixture.host.renderedSubtitleIDsForTesting == fixture.segments.map(\.id))
        fixture.host.setSubtitlePresentationCoordinator(nil)
    }

    @Test func KillSwitchDefaultsToPromotedAndZeroDisables() {
        #expect(SubtitleEditorScrubSurfacePromotionPolicy.isPromoted(environment: [:]))
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.isPromoted(
                environment: ["AISS_EDITOR_SCRUB_SURFACE_ALWAYS": "1"]
            )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.isPromoted(
                environment: ["AISS_EDITOR_SCRUB_SURFACE_ALWAYS": "0"]
            )
        )
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.killSwitchKey
                == "AISS_EDITOR_SCRUB_SURFACE_ALWAYS"
        )
    }

    @Test func PromotedSurfaceMountsInBothModesLegacyOnlyInNormalMode() {
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.mountsRetainedTranscript(
                isPromoted: true,
                usesEditModeRowPresentation: false
            )
        )
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.mountsRetainedTranscript(
                isPromoted: true,
                usesEditModeRowPresentation: true
            )
        )
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.mountsRetainedTranscript(
                isPromoted: false,
                usesEditModeRowPresentation: false
            )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.mountsRetainedTranscript(
                isPromoted: false,
                usesEditModeRowPresentation: true
            )
        )
    }

    /// The stopped ↔ scrubbing contract: promoted surfaces rest visible and
    /// never stand down after the release frame; legacy keeps the transient
    /// show/hide lifecycle.
    @Test func PromotedSurfaceRestsVisibleAndSkipsTheFinalHandoffHide() {
        #expect(SubtitleEditorScrubSurfacePromotionPolicy.surfaceRestsVisible(isPromoted: true))
        #expect(!SubtitleEditorScrubSurfacePromotionPolicy.surfaceRestsVisible(isPromoted: false))
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.hidesAfterFinalScrubHandoff(
                isPromoted: true
            )
        )
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.hidesAfterFinalScrubHandoff(
                isPromoted: false
            )
        )
        #expect(SubtitleEditorScrubSurfacePromotionPolicy.mirrorsShippingScroll(isPromoted: true))
        #expect(!SubtitleEditorScrubSurfacePromotionPolicy.mirrorsShippingScroll(isPromoted: false))
    }

    /// Scrub ownership split: normal mode keeps the bus-driven retained flow;
    /// edit mode is mirror-driven (the shipping list center-follows and owns
    /// the live caret/overlay row), so the transcript must not consume the bus
    /// a second time there.
    @Test func EditModeIsMirrorDrivenNormalModeConsumesTheBus() {
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.consumesScrubTransactions(
                usesEditModeRowPresentation: false
            )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.consumesScrubTransactions(
                usesEditModeRowPresentation: true
            )
        )
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy
                .consumesPlaybackTransactions(
                    isPromoted: true,
                    usesEditModeRowPresentation: false
                )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy
                .consumesPlaybackTransactions(
                    isPromoted: true,
                    usesEditModeRowPresentation: true
                )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy
                .consumesPlaybackTransactions(
                    isPromoted: false,
                    usesEditModeRowPresentation: false
                )
        )
    }

    /// Regression (2026-08-06 iCloud device log): each playback boundary was
    /// followed by a shipping-list `programmatic_follow` movement session.
    /// Normal mode now centers the already-retained transcript directly, so a
    /// boundary changes the lightweight collection offset without moving the
    /// SwiftUI list beneath it.
    @MainActor
    @Test func NormalPlaybackBoundaryUsesTheRetainedTranscript() async {
        let sourceName = "fixture-playback-retained-follow"
        let fixture = HostFixture(subtitleCount: 12)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1, sourceName: sourceName)
        fixture.configurePromotion(
            editMode: false,
            isPlaybackFollowActive: true
        )
        fixture.host.layoutIfNeeded()

        let target = fixture.segments[8]
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: 480,
                sourceName: sourceName,
                presentationSource: .playback,
                isFinal: false,
                previousSubtitleID: fixture.segments[7].id,
                activeSubtitleID: target.id,
                activeSubtitleText: target.text,
                activeSubtitleSegment: target
            )
        )
        for _ in 0..<100
        where !fixture.host.isPlaybackDriveActiveForTesting {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        let expectedOffset =
            SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
                rowCenterY: CGFloat(8 * 44 + 22),
                contentHeight: CGFloat(12 * 44),
                viewportHeight: 176,
                displayScale: fixture.host.traitCollection.displayScale
            )
        #expect(fixture.host.isPlaybackDriveActiveForTesting)
        #expect(
            abs(fixture.host.contentOffsetYForTesting - expectedOffset) < 0.51
        )
    }

    /// Pause/stop hands the final center to the shipping list once, then the
    /// retained surface resumes ordinary KVO mirroring at the exact same
    /// offset. This pins both halves of the no-boundary-scroll contract.
    @MainActor
    @Test func PlaybackStopResumesShippingListMirroringAfterOneHandoff() async {
        let sourceName = "fixture-playback-final-handoff"
        let fixture = HostFixture(subtitleCount: 12)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1, sourceName: sourceName)

        let shippingList = UIScrollView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 176)
        )
        shippingList.contentSize = CGSize(width: 320, height: 12 * 44)
        let driver = SubtitleEditorScrollDriver()
        driver.attach(scrollView: shippingList)
        fixture.configurePromotion(
            editMode: false,
            isPlaybackFollowActive: true,
            scrollDriver: driver
        )
        fixture.host.layoutIfNeeded()

        let target = fixture.segments[9]
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: 540,
                sourceName: sourceName,
                presentationSource: .playback,
                isFinal: false,
                previousSubtitleID: fixture.segments[8].id,
                activeSubtitleID: target.id,
                activeSubtitleText: target.text,
                activeSubtitleSegment: target
            )
        )
        for _ in 0..<100
        where !fixture.host.isPlaybackDriveActiveForTesting {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(fixture.host.isPlaybackDriveActiveForTesting)

        _ = driver.scrollTo(y: 88, animated: false)
        fixture.configurePromotion(
            editMode: false,
            isPlaybackFollowActive: false,
            scrollDriver: driver
        )
        #expect(!fixture.host.isPlaybackDriveActiveForTesting)
        #expect(abs(fixture.host.contentOffsetYForTesting - 88) < 0.51)
    }

    /// Regression (2026-08-09 device log): while normal-mode playback owned the
    /// retained transcript, a manual list/scrollbar move changed only the
    /// shipping offset. The visible transcript stayed still while its scrollbar
    /// moved. Manual input now mirrors immediately, wins over a simultaneous
    /// playback boundary, and playback follow resumes at the next boundary
    /// after the gesture ends.
    @MainActor
    @Test func ManualScrollWinsDuringPlaybackThenBoundaryFollowResumes() async {
        let sourceName = "fixture-playback-manual-scroll"
        let fixture = HostFixture(subtitleCount: 12)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1, sourceName: sourceName)

        let shippingList = UIScrollView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 176)
        )
        shippingList.contentSize = CGSize(width: 320, height: 12 * 44)
        let driver = SubtitleEditorScrollDriver()
        driver.attach(scrollView: shippingList)
        fixture.configurePromotion(
            editMode: false,
            isPlaybackFollowActive: true,
            scrollDriver: driver
        )
        fixture.host.layoutIfNeeded()

        let initialTarget = fixture.segments[8]
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            playbackTransaction(
                sourceName: sourceName,
                frame: 480,
                previous: fixture.segments[7],
                active: initialTarget
            )
        )
        for _ in 0..<100
        where !fixture.host.isPlaybackDriveActiveForTesting {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(fixture.host.isPlaybackDriveActiveForTesting)

        driver.isScrollbarDragging = true
        _ = driver.scrollTo(y: 88, animated: false)
        #expect(abs(fixture.host.contentOffsetYForTesting - 88) < 0.51)

        let boundaryDuringDrag = fixture.segments[9]
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            playbackTransaction(
                sourceName: sourceName,
                frame: 540,
                previous: initialTarget,
                active: boundaryDuringDrag
            )
        )
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(abs(fixture.host.contentOffsetYForTesting - 88) < 0.51)

        driver.isScrollbarDragging = false
        let resumedTarget = fixture.segments[10]
        let expectedResumedOffset =
            SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
                rowCenterY: CGFloat(10 * 44 + 22),
                contentHeight: CGFloat(12 * 44),
                viewportHeight: 176,
                displayScale: fixture.host.traitCollection.displayScale
            )
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            playbackTransaction(
                sourceName: sourceName,
                frame: 600,
                previous: boundaryDuringDrag,
                active: resumedTarget
            )
        )
        for _ in 0..<100
        where abs(
            fixture.host.contentOffsetYForTesting - expectedResumedOffset
        ) >= 0.51 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(
            abs(
                fixture.host.contentOffsetYForTesting - expectedResumedOffset
            ) < 0.51
        )
    }

    private func playbackTransaction(
        sourceName: String,
        frame: Int,
        previous: SubtitleSegment,
        active: SubtitleSegment
    ) -> PlaybackActiveSubtitleVisualTransaction {
        PlaybackActiveSubtitleVisualTransaction(
            currentFrame: frame,
            sourceName: sourceName,
            presentationSource: .playback,
            isFinal: false,
            previousSubtitleID: previous.id,
            activeSubtitleID: active.id,
            activeSubtitleText: active.text,
            activeSubtitleSegment: active
        )
    }

    /// Edit-mode contracts (caret, 1-B in-place overlay, keyboard editing) all
    /// render in the live shipping row, so only the promoted edit-mode surface
    /// windows that row through its mask.
    @Test func OnlyThePromotedEditModeSurfaceExposesTheLiveFocusRow() {
        #expect(
            SubtitleEditorScrubSurfacePromotionPolicy.exposesLiveFocusRow(
                isPromoted: true,
                usesEditModeRowPresentation: true
            )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.exposesLiveFocusRow(
                isPromoted: true,
                usesEditModeRowPresentation: false
            )
        )
        #expect(
            !SubtitleEditorScrubSurfacePromotionPolicy.exposesLiveFocusRow(
                isPromoted: false,
                usesEditModeRowPresentation: true
            )
        )
    }

    /// 1-B overlay growth: the exposed window extends past the windowed row
    /// band by exactly the overlay's extra height, and never goes negative
    /// when the full text already fits.
    @Test func ExposedRowExtensionCoversTheOverlayTail() {
        let extended = SubtitleEditorScrubSurfacePromotionPolicy.exposedRowExtensionHeight(
            fullTextLineCount: 4,
            windowedRowHeight: 44,
            lineHeight: 20,
            lineSpacing: 2,
            overlayVerticalPadding: 2
        )
        // 4 * 20 + 3 * 2 + 2 * 2 = 90 → 90 − 44 = 46
        #expect(abs(extended - 46) < 0.001)

        let fits = SubtitleEditorScrubSurfacePromotionPolicy.exposedRowExtensionHeight(
            fullTextLineCount: 1,
            windowedRowHeight: 44,
            lineHeight: 20,
            lineSpacing: 2,
            overlayVerticalPadding: 2
        )
        #expect(fits == 0)
    }

    // MARK: - Retained host: resting budget + visibility

    /// 240Hz budget: a resting reconfigure (identical layout key) must be a
    /// cache hit — zero row-presentation packets rebuilt, and the promoted
    /// surface stays visible through it.
    @MainActor
    @Test func RestingReconfigureReusesRowPacketsAndStaysVisible() {
        let fixture = HostFixture(subtitleCount: 12)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false)
        #expect(fixture.host.packetRebuildCount == 1)
        #expect(fixture.builtPacketCount == 12)
        #expect(fixture.host.restsVisibleForTesting)

        // Resting re-renders: unchanged key → packet reuse, still visible.
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false)
        #expect(fixture.host.packetRebuildCount == 1)
        #expect(fixture.builtPacketCount == 12)
        #expect(fixture.host.restsVisibleForTesting)

        // A real document change rebuilds exactly once more.
        fixture.configure(revision: 2)
        #expect(fixture.host.packetRebuildCount == 2)
        #expect(fixture.builtPacketCount == 24)
        #expect(fixture.host.restsVisibleForTesting)
    }

    /// Kill switch off: the legacy surface keeps its transient lifecycle —
    /// alpha 0 at rest, exactly as before the promotion.
    @MainActor
    @Test func LegacySurfaceStillRestsHidden() {
        let fixture = HostFixture(subtitleCount: 3)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false, isPromoted: false)
        #expect(!fixture.host.restsVisibleForTesting)
        #expect(!fixture.host.hasExposureMaskForTesting)
    }

    /// Edit-mode promotion masks a transparent window over the live focus row;
    /// normal mode never masks.
    @MainActor
    @Test func EditModeExposureMasksTheLiveRowAndNormalModeDoesNot() {
        let fixture = HostFixture(subtitleCount: 6)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        fixture.host.layoutIfNeeded()
        fixture.configure(revision: 1, editMode: true)
        fixture.configurePromotion(
            editMode: true,
            exposedRowID: fixture.segments[2].id,
            exposedRowExtensionHeight: 12
        )
        #expect(fixture.host.hasExposureMaskForTesting)

        // Clearing the exposed row removes the window.
        fixture.configurePromotion(editMode: true, exposedRowID: nil)
        #expect(!fixture.host.hasExposureMaskForTesting)

        // Normal mode: no window even when a row id is offered.
        fixture.configurePromotion(
            editMode: false,
            exposedRowID: fixture.segments[2].id
        )
        #expect(!fixture.host.hasExposureMaskForTesting)
    }

    /// Promotion inputs are equality-guarded: repeating the identical
    /// promotion state at rest must not rebuild packets.
    @MainActor
    @Test func RepeatedPromotionUpdatesDoNotRebuildPackets() {
        let fixture = HostFixture(subtitleCount: 5)
        fixture.configure(revision: 1)
        for _ in 0..<8 {
            fixture.configurePromotion(editMode: false)
        }
        #expect(fixture.host.packetRebuildCount == 1)
        #expect(fixture.builtPacketCount == 5)
    }

    /// BGT929P256: a document edit under an unchanged reuse scope rebuilds
    /// only the rows whose segment or reuse token moved — never all packets —
    /// and the rows it installs are exactly what a full rebuild would install.
    @MainActor
    @Test func DocumentEditRebuildsOnlyChangedRowPackets() {
        let fixture = HostFixture(subtitleCount: 12)
        let base = fixture.segments
        fixture.configure(revision: 1, reusesRows: true)
        #expect(fixture.host.packetRebuildCount == 1)
        #expect(fixture.builtPacketCount == 12)

        // Revision moves, no row changed: zero packets rebuilt.
        fixture.configure(revision: 2, visibleSegments: base, reusesRows: true)
        #expect(fixture.builtPacketCount == 12)
        #expect(fixture.host.renderedSubtitleIDsForTesting == base.map(\.id))

        // One retimed row: exactly one packet, and it carries the new timing.
        var edited = base
        edited[3] = base[3].relocatingForClipReorder(
            id: base[3].id, index: base[3].index, start: 3.5, end: 4
        )
        fixture.configure(revision: 3, visibleSegments: edited, reusesRows: true)
        #expect(fixture.builtPacketCount == 13)
        #expect(fixture.host.startTimeTextForTesting(id: base[3].id) == "3.50")
        #expect(fixture.host.startTimeTextForTesting(id: base[4].id) == "4.00")

        // Inserted row (split / add): only the new row is built, order follows.
        let inserted = SubtitleSegment(index: 99, start: 3.75, end: 4, text: "new")
        var split = edited
        split.insert(inserted, at: 4)
        fixture.configure(revision: 4, visibleSegments: split, reusesRows: true)
        #expect(fixture.builtPacketCount == 14)
        #expect(fixture.host.renderedSubtitleIDsForTesting == split.map(\.id))

        // Removed row (merge / delete): nothing rebuilt.
        split.remove(at: 4)
        fixture.configure(revision: 5, visibleSegments: split, reusesRows: true)
        #expect(fixture.builtPacketCount == 14)
        #expect(fixture.host.renderedSubtitleIDsForTesting == split.map(\.id))

        // A per-row visual token change rebuilds that row only.
        fixture.configure(
            revision: 5,
            visibleSegments: split,
            reusesRows: true,
            overlappingIDs: [base[7].id]
        )
        #expect(fixture.builtPacketCount == 15)

        // Every full-rebuild counter stayed at the first install.
        #expect(fixture.host.packetRebuildCount == 1)

        // A shared-scope change (text size) still rebuilds every row.
        fixture.configure(
            revision: 5,
            visibleSegments: split,
            textSizeStep: 1,
            reusesRows: true,
            overlappingIDs: [base[7].id]
        )
        #expect(fixture.host.packetRebuildCount == 2)
        #expect(fixture.builtPacketCount == 27)
    }

    /// An insert flips the alternate-row parity of every later row. Those rows
    /// must repaint with the fill a full rebuild would give, without being
    /// rebuilt one by one.
    @MainActor
    @Test func RowInsertRepaintsLaterRowParityWithoutRebuildingThem() {
        let fixture = HostFixture(subtitleCount: 10)
        let base = fixture.segments
        fixture.configure(revision: 1, reusesRows: true, tracksParity: true)
        #expect(fixture.builtPacketCount == 10)
        #expect(fixture.host.rowOverlayColorForTesting(id: base[5].id) == .red)
        #expect(fixture.host.rowOverlayColorForTesting(id: base[6].id) == nil)

        var split = base
        split.insert(SubtitleSegment(index: 99, start: 2.5, end: 3, text: "new"), at: 3)
        // The document renumbers every later row on insert.
        split = split.enumerated().map { offset, segment in
            segment.relocatingForClipReorder(
                id: segment.id, index: offset, start: segment.start, end: segment.end
            )
        }
        fixture.configure(
            revision: 2, visibleSegments: split, reusesRows: true, tracksParity: true
        )
        #expect(fixture.builtPacketCount == 11)
        #expect(fixture.host.renderedSubtitleIDsForTesting == split.map(\.id))
        for (offset, segment) in split.enumerated() {
            let expected: UIColor? = offset.isMultiple(of: 2) ? nil : .red
            #expect(fixture.host.rowOverlayColorForTesting(id: segment.id) == expected)
        }
    }

    @MainActor
    @Test func wholeMoveUpdatesEditorRowsAndThemeThenCancelRestoresCanonicalState() {
        let fixture = HostFixture(subtitleCount: 6)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false)
        fixture.host.layoutIfNeeded()
        let moveBackground = UIColor(red: 0.03, green: 0.10, blue: 0.25, alpha: 1)
        let moveRowFill = UIColor(red: 0.08, green: 0.24, blue: 0.52, alpha: 1)
        fixture.host.configureMoveModeColors(
            panelBackground: moveBackground,
            rowFill: moveRowFill
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        fixture.host.setSubtitlePresentationCoordinator(coordinator)
        defer { fixture.host.setSubtitlePresentationCoordinator(nil) }

        let movedID = fixture.segments[1].id
        let crossedID = fixture.segments[2].id
        let live = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                movedID: SubtitleBoundaryFrameRange(
                    startFrame: 180,
                    endFrame: 210
                )
            ],
            selectedSegmentID: crossedID,
            movingSegmentID: movedID,
            wholeSegmentMoveReplacementSegmentIDs: [movedID, crossedID]
        )

        #expect(live.consumerCount == 1)
        #expect(live.allMountedConsumersApplied)
        #expect(fixture.host.renderedSubtitleIDsForTesting.last == movedID)
        #expect(fixture.host.startTimeTextForTesting(id: movedID) == "6.00")
        #expect(fixture.host.backgroundColorForTesting?.isEqual(moveBackground) == true)
        #expect(fixture.host.rowOverlayColorForTesting(id: movedID)?.isEqual(moveRowFill) == true)
        #expect(fixture.host.rowOverlayColorForTesting(id: crossedID) == nil)
        #expect(fixture.host.focusedSubtitleIDForTesting == movedID)
        #expect(fixture.host.focusedVisibleRowCountForTesting == 1)

        let cancelled = coordinator.publishLive(
            phase: .cancelled,
            visualKind: .segmentMove,
            frameRanges: [:],
            selectedSegmentID: movedID
        )
        #expect(cancelled.allMountedConsumersApplied)
        #expect(fixture.host.renderedSubtitleIDsForTesting == fixture.segments.map(\.id))
        #expect(fixture.host.startTimeTextForTesting(id: movedID) == "1.00")
        #expect(fixture.host.backgroundColorForTesting?.isEqual(UIColor.black) == true)
        #expect(fixture.host.rowOverlayColorForTesting(id: movedID) == nil)
    }

    @MainActor
    @Test func filteredProjectionKeepsMovingUUIDFocusedDuringWholeMoveAndRestoresOnCancel() {
        let fixture = HostFixture(subtitleCount: 6)
        let moving = fixture.segments[1]
        let hiddenCrossed = fixture.segments[2]
        let visibleNeighbor = fixture.segments[4]
        let visibleSegments = [moving, visibleNeighbor]
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(
            revision: 7,
            projectionKey: SubtitleEditorSpeakerFilterPolicy.projectionKey(
                speakerID: "S1",
                query: "move"
            ),
            visibleSegments: visibleSegments
        )
        fixture.configurePromotion(editMode: false)
        fixture.host.layoutIfNeeded()
        let moveRowFill = UIColor(red: 0.08, green: 0.24, blue: 0.52, alpha: 1)
        fixture.host.configureMoveModeColors(
            panelBackground: .black,
            rowFill: moveRowFill
        )
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        fixture.host.setSubtitlePresentationCoordinator(coordinator)
        defer { fixture.host.setSubtitlePresentationCoordinator(nil) }

        let live = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                moving.id: SubtitleBoundaryFrameRange(
                    startFrame: 150,
                    endFrame: 180
                ),
                hiddenCrossed.id: SubtitleBoundaryFrameRange(
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedSegmentID: hiddenCrossed.id,
            movingSegmentID: moving.id,
            wholeSegmentMoveReplacementSegmentIDs: [
                moving.id,
                hiddenCrossed.id
            ]
        )

        #expect(live.allMountedConsumersApplied)
        #expect(Set(fixture.host.renderedSubtitleIDsForTesting) == Set(
            visibleSegments.map(\.id)
        ))
        #expect(!fixture.host.renderedSubtitleIDsForTesting.contains(hiddenCrossed.id))
        #expect(fixture.host.focusedSubtitleIDForTesting == moving.id)
        #expect(fixture.host.focusedVisibleRowCountForTesting == 1)
        #expect(
            fixture.host.rowOverlayColorForTesting(id: moving.id)?
                .isEqual(moveRowFill) == true
        )

        let cancelled = coordinator.publishLive(
            phase: .cancelled,
            visualKind: .segmentReorder,
            frameRanges: [:],
            selectedSegmentID: visibleNeighbor.id
        )
        #expect(cancelled.allMountedConsumersApplied)
        #expect(fixture.host.renderedSubtitleIDsForTesting == visibleSegments.map(\.id))
        #expect(fixture.host.focusedSubtitleIDForTesting == visibleNeighbor.id)
        #expect(fixture.host.rowOverlayColorForTesting(id: moving.id) == nil)
    }

    /// Regression: the retained transcript is opaque and rests above the
    /// shipping list. All -> S1 used to leave every unfiltered packet visible
    /// even though the SwiftUI list and dropdown count correctly reported one.
    @MainActor
    @Test func SpeakerProjectionReplacesRetainedPacketsAtTheSameRevision() {
        let fixture = HostFixture(subtitleCount: 4)
        fixture.configure(revision: 1)
        #expect(fixture.host.renderedSubtitleIDsForTesting == fixture.segments.map(\.id))
        #expect(fixture.builtPacketCount == 4)

        let s1Projection = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: "S1",
            query: ""
        )
        fixture.configure(
            revision: 1,
            projectionKey: s1Projection,
            visibleSegments: [fixture.segments[1]]
        )

        #expect(fixture.host.renderedSubtitleIDsForTesting == [fixture.segments[1].id])
        #expect(fixture.host.packetRebuildCount == 2)
        #expect(fixture.builtPacketCount == 5)

        // Same projection is a cache hit.
        fixture.configure(
            revision: 1,
            projectionKey: s1Projection,
            visibleSegments: [fixture.segments[1]]
        )
        #expect(fixture.host.packetRebuildCount == 2)
        #expect(fixture.builtPacketCount == 5)
    }

    /// S1 and S2 can have the same result count. The projection identity, not
    /// row count, must replace the retained packet IDs.
    @MainActor
    @Test func EqualCountSpeakerProjectionStillReplacesRetainedPacketIDs() {
        let fixture = HostFixture(subtitleCount: 4)
        fixture.configure(
            revision: 1,
            projectionKey: SubtitleEditorSpeakerFilterPolicy.projectionKey(
                speakerID: "S1",
                query: ""
            ),
            visibleSegments: [fixture.segments[0]]
        )
        fixture.configure(
            revision: 1,
            projectionKey: SubtitleEditorSpeakerFilterPolicy.projectionKey(
                speakerID: "S2",
                query: ""
            ),
            visibleSegments: [fixture.segments[3]]
        )

        #expect(fixture.host.renderedSubtitleIDsForTesting == [fixture.segments[3].id])
        #expect(fixture.host.packetRebuildCount == 2)
        #expect(fixture.builtPacketCount == 2)
    }

    // MARK: - Accessibility transparency (661 keyboard-lane occlusion)

    /// 661 device regression: the promoted surface — an opaque full-panel
    /// UICollectionView floating over the shipping SwiftUI list in BOTH modes
    /// — intermittently evicted the covered list content
    /// (`row.subtitle_segment.*` / `field.subtitle_segment_text.*`) from the
    /// physical-iPad XCUI query tree ("focused subtitle text input 부재").
    /// The surface is visual-only, so it must contribute ZERO accessibility
    /// nodes: not an element itself, all descendants hidden, no identifier.
    @MainActor
    @Test func PromotedSurfaceContributesNoAccessibilityNodes() {
        let fixture = HostFixture(subtitleCount: 6)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        fixture.configure(revision: 1)
        fixture.configurePromotion(editMode: false)
        fixture.host.layoutIfNeeded()

        #expect(!fixture.host.isAccessibilityElement)
        #expect(fixture.host.accessibilityElementsHidden)
        #expect(fixture.host.accessibilityIdentifier == nil)
        #expect(collectAccessibilityNodes(under: fixture.host).isEmpty)
    }

    /// A live scrub drive used to stamp the legacy overlay anchor
    /// (`overlay.subtitle_editor.timeline_scrub_transcript` plus the active
    /// subtitle text as `accessibilityValue`) onto the host. On the always-on
    /// promoted surface that stamp was permanent after the first scrub. The
    /// consume path must now leave the surface accessibility-anonymous. The
    /// legacy (kill-switched) host proves bus delivery happened: it rests at
    /// alpha 0 and only a consumed transaction makes it visible.
    @MainActor
    @Test func ScrubDriveLeavesTheSurfaceAccessibilityAnonymous() async {
        let sourceName = "fixture-source-ax-scrub"
        let fixture = HostFixture(subtitleCount: 6)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        fixture.configure(revision: 1, sourceName: sourceName)
        fixture.configurePromotion(editMode: false, isPromoted: false)
        fixture.host.layoutIfNeeded()
        #expect(!fixture.host.restsVisibleForTesting)

        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: 30,
                sourceName: sourceName,
                presentationSource: .timelineTrackpad,
                isFinal: false,
                previousSubtitleID: nil,
                activeSubtitleID: fixture.segments[1].id,
                activeSubtitleText: fixture.segments[1].text,
                activeSubtitleSegment: fixture.segments[1]
            )
        )
        // The @MainActor bus is consumed in this same turn. Reintroducing an
        // asynchronous main-queue hop causes the physical boundary hitch.
        #expect(fixture.host.restsVisibleForTesting)
        #expect(
            fixture.host.focusedSubtitleIDForTesting
                == fixture.segments[1].id
        )
        #expect(fixture.host.focusedVisibleRowCountForTesting == 1)
        #expect(fixture.host.collectionSelectionCountForTesting == 0)

        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: 60,
                sourceName: sourceName,
                presentationSource: .timelineTrackpad,
                isFinal: false,
                previousSubtitleID: fixture.segments[1].id,
                activeSubtitleID: fixture.segments[2].id,
                activeSubtitleText: fixture.segments[2].text,
                activeSubtitleSegment: fixture.segments[2]
            )
        )
        #expect(
            fixture.host.focusedSubtitleIDForTesting
                == fixture.segments[2].id
        )
        #expect(fixture.host.focusedVisibleRowCountForTesting == 1)
        #expect(fixture.host.collectionSelectionCountForTesting == 0)

        #expect(fixture.host.accessibilityIdentifier == nil)
        #expect((fixture.host.accessibilityValue ?? "").isEmpty)
        #expect(collectAccessibilityNodes(under: fixture.host).isEmpty)
    }

    /// OPT927P240: a committed packet rebuilds row packets only for rows whose
    /// frame timing moved, keeps snapshot order, and drops rows the snapshot no
    /// longer contains. Rebuilding every packet cost ~147 ms on a 2,000-row
    /// document on iPad Pro, 35x the 4.167-ms input budget.
    @MainActor
    @Test func CommittedPacketRebuildsOnlyRetimedRowPackets() {
        let fixture = HostFixture(subtitleCount: 12)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1)
        fixture.host.layoutIfNeeded()
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        fixture.host.setSubtitlePresentationCoordinator(broker)
        defer { fixture.host.setSubtitlePresentationCoordinator(nil) }
        #expect(fixture.builtPacketCount == 12)

        func publish(_ rows: [SubtitleSegment], revision: Int) -> Bool {
            broker.publish(
                SubtitleTimelineCommittedPresentationPacket(
                    revision: revision,
                    mutationID: "subtitle-r\(revision)",
                    mutationKind: "timing_only",
                    selectedSegmentID: nil,
                    createdUptime: ProcessInfo.processInfo.systemUptime,
                    snapshot: .build(
                        documentVersion: UInt64(revision),
                        subtitles: rows,
                        clips: [],
                        totalFrames: 600,
                        fps: 30
                    )
                )
            ).allMountedConsumersApplied
        }

        // Identical timing: every packet is reused.
        #expect(publish(fixture.segments, revision: 2))
        #expect(fixture.builtPacketCount == 12)
        #expect(fixture.host.renderedSubtitleIDsForTesting == fixture.segments.map(\.id))

        // One retimed row: exactly one packet rebuilt, with the new start.
        var retimed = fixture.segments
        retimed[3] = retimed[3].updatingTiming(start: 3.5, end: 4)
        #expect(publish(retimed, revision: 3))
        #expect(fixture.builtPacketCount == 13)
        #expect(fixture.host.startTimeTextForTesting(id: retimed[3].id) == "3.50")
        #expect(fixture.host.startTimeTextForTesting(id: retimed[4].id) == "4.00")

        // Reorder follows the snapshot and rebuilds only the two moved rows.
        var reordered = retimed
        reordered[0] = retimed[1].updatingTiming(start: 0, end: 1)
        reordered[1] = retimed[0].updatingTiming(start: 1, end: 2)
        #expect(publish(reordered, revision: 4))
        #expect(fixture.builtPacketCount == 15)
        #expect(fixture.host.renderedSubtitleIDsForTesting == reordered.map(\.id))

        // A row missing from the snapshot is dropped.
        let removed = Array(reordered.dropLast())
        #expect(publish(removed, revision: 5))
        #expect(fixture.host.renderedSubtitleIDsForTesting == removed.map(\.id))
        #expect(fixture.host.startTimeTextForTesting(id: reordered[11].id) == nil)
    }

    /// Discriminating case: packets built under an older layout key are never
    /// reused, even when the committed timing is identical.
    @MainActor
    @Test func CommittedPacketRebuildsAllRowsAfterUnappliedLayoutChange() {
        let fixture = HostFixture(subtitleCount: 4)
        fixture.host.frame = CGRect(x: 0, y: 0, width: 320, height: 176)
        fixture.configure(revision: 1)
        fixture.host.layoutIfNeeded()
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        fixture.host.setSubtitlePresentationCoordinator(broker)
        defer { fixture.host.setSubtitlePresentationCoordinator(nil) }
        // Enter a clip-edit presentation so the next layout change does not
        // rebuild the canonical packets; the committed path must then refuse
        // to reuse them.
        let split = fixture.segments
        let topology = SubtitleTimelineClipEditTopology(
            id: UUID(), canonicalRevision: 1,
            snapshot: .build(documentVersion: 1, subtitles: split, clips: [], totalFrames: 600, fps: 30),
            subtitles: split,
            sourceSubtitleIDBySegmentID: Dictionary(uniqueKeysWithValues: split.map { ($0.id, $0.id) }))
        _ = broker.publishLive(
            phase: .changed, replacesAllFrameRanges: true,
            orderedFrameRangeTopologyID: topology.id,
            orderedFrameRangeSegmentIDs: split.map(\.id),
            orderedFrameRanges: split.map { .init(startFrame: Int($0.start * 30), endFrame: Int($0.end * 30)) },
            presentationOrderRowOffsets: Array(split.indices),
            presentationPrefixMaximumEndFrames: split.map { Int($0.end * 30) },
            presentationSubtitleFrameRuns: [0...120], frameRanges: [:], clipEditTopology: topology)
        fixture.configure(revision: 2)
        _ = broker.publishLive(phase: .cancelled, frameRanges: [:])
        let before = fixture.builtPacketCount
        #expect(broker.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 3,
                mutationID: "subtitle-r3",
                mutationKind: "timing_only",
                selectedSegmentID: nil,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: .build(documentVersion: 3, subtitles: fixture.segments, clips: [], totalFrames: 600, fps: 30)
            )
        ).allMountedConsumersApplied)
        #expect(fixture.builtPacketCount == before + 4)
    }

    /// Edit-mode AX contract: the even-odd exposure mask is a Core Animation
    /// mask — visual only, it must never decide accessibility. With the
    /// promoted surface mounted ABOVE a shipping-style text input (the exact
    /// stacking the panel uses at zIndex 40), the text input must remain
    /// reachable through an accessibility walk and the surface subtree must
    /// contribute nothing, mask or no mask.
    @MainActor
    @Test func EditModeShippingTextInputStaysReachableUnderThePromotedSurface() {
        let canvas = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))

        // Stand-in for the shipping SwiftUI list: the real focused-row text
        // input class with the identifier shape the XCUI keyboard lanes query.
        let listHost = UIView(frame: canvas.bounds)
        let textInput = SubtitleMultilineUITextView(
            frame: CGRect(x: 8, y: 120, width: 300, height: 44),
            textContainer: nil
        )
        textInput.text = "row 2"
        textInput.accessibilityIdentifier = "field.subtitle_segment_text.2"
        listHost.addSubview(textInput)
        canvas.addSubview(listHost)

        let fixture = HostFixture(subtitleCount: 6)
        fixture.host.frame = canvas.bounds
        canvas.addSubview(fixture.host)
        fixture.configure(revision: 1, editMode: true)
        fixture.configurePromotion(
            editMode: true,
            exposedRowID: fixture.segments[2].id,
            exposedRowExtensionHeight: 12
        )
        fixture.host.layoutIfNeeded()
        #expect(fixture.host.hasExposureMaskForTesting)

        let nodes = collectAccessibilityNodes(under: canvas)
        #expect(
            nodes.contains {
                ($0 as? UIView)?.accessibilityIdentifier
                    == "field.subtitle_segment_text.2"
            }
        )
        #expect(
            !nodes.contains { node in
                guard let view = node as? UIView else { return false }
                return view === fixture.host || view.isDescendant(of: fixture.host)
            }
        )

        // Clearing the mask must change nothing about accessibility.
        fixture.configurePromotion(editMode: true, exposedRowID: nil)
        #expect(!fixture.host.hasExposureMaskForTesting)
        #expect(collectAccessibilityNodes(under: fixture.host).isEmpty)
    }
}

/// Mirrors the resolution the accessibility system (and XCUI's snapshotter)
/// applies to a UIKit hierarchy: hidden / fully transparent views are pruned,
/// `accessibilityElementsHidden` prunes a node's DESCENDANTS (not the node),
/// an explicit `accessibilityElements` array overrides subview traversal, and
/// a node surfaces when it is an accessibility element or carries a non-empty
/// accessibility identifier (XCUI exposes identified plain views too).
@MainActor
private func collectAccessibilityNodes(under node: NSObject) -> [NSObject] {
    if let view = node as? UIView, view.isHidden || view.alpha < 0.01 {
        return []
    }
    var nodes: [NSObject] = []
    // Read the identifier through the concrete UIView property — a runtime
    // conditional cast to the `UIAccessibilityIdentification` existential
    // returns nil here even for views whose identifier is set.
    let identifier = (node as? UIView)?.accessibilityIdentifier ?? ""
    if node.isAccessibilityElement || !identifier.isEmpty {
        nodes.append(node)
    }
    guard !node.accessibilityElementsHidden else { return nodes }
    // An explicit non-empty container array overrides subview traversal; an
    // empty/nil one falls through to the view hierarchy (UIKit synthesizes an
    // empty array on plain views).
    if let elements = node.accessibilityElements, !elements.isEmpty {
        for element in elements {
            if let object = element as? NSObject {
                nodes += collectAccessibilityNodes(under: object)
            }
        }
        return nodes
    }
    if let view = node as? UIView {
        for subview in view.subviews {
            nodes += collectAccessibilityNodes(under: subview)
        }
    }
    return nodes
}

// MARK: - Fixture

@MainActor
private final class HostFixture {
    let host = SubtitleEditorScrubTranscriptHostView()
    let segments: [SubtitleSegment]
    private(set) var builtPacketCount = 0

    init(subtitleCount: Int) {
        segments = (0..<subtitleCount).map { index in
            SubtitleSegment(
                index: index,
                start: Double(index),
                end: Double(index) + 1,
                text: "row \(index)"
            )
        }
    }

    func configure(
        revision: Int,
        editMode: Bool = false,
        sourceName: String = "fixture-source",
        projectionKey: SubtitleEditorSpeakerFilterProjectionKey = .all,
        visibleSegments: [SubtitleSegment]? = nil,
        textSizeStep: Int = 0,
        reusesRows: Bool = false,
        overlappingIDs: Set<UUID> = [],
        tracksParity: Bool = false
    ) {
        let renderedSegments = visibleSegments ?? segments
        host.configure(
            sourceName: sourceName,
            subtitles: renderedSegments,
            layoutKey: SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: revision,
                projectionKey: projectionKey,
                panelWidthPixels: 640,
                textSizeStep: textSizeStep,
                hidesTimeTags: false,
                usesEditModeRowPresentation: editMode,
                viewportIndexGeneration: 0,
                visualState: SubtitleEditorScrubTranscriptVisualStateKey(
                    overlappingSubtitleIDs: overlappingIDs,
                    subtitleLintFindings: [:],
                    lowConfidenceSubtitleIDs: [],
                    unsavedSubtitleChanges: .empty,
                    timelineMarkerFrames: [],
                    timelineMarkersFPS: 30,
                    interfaceSettings: EditorInterfaceSettings(),
                    showsSpeakerIcon: false
                )
            ),
            panelBackground: .black,
            rowPresentation: { [weak self] segment in
                self?.builtPacketCount += 1
                var packet = Self.packet(for: segment)
                if tracksParity {
                    let odd = !(renderedSegments.firstIndex { $0.id == segment.id } ?? 0)
                        .isMultiple(of: 2)
                    packet.rowOverlayColor = odd ? .red : nil
                    packet.parityRowOverlayColors = (even: nil, odd: .red)
                }
                return packet
            },
            rowReuseToken: reusesRows ? { segment in
                SubtitleEditorScrubTranscriptRowReuseToken(
                    rowHeight: 44,
                    displayIndexIsOdd: tracksParity
                        && !(renderedSegments.firstIndex { $0.id == segment.id } ?? 0)
                            .isMultiple(of: 2),
                    isOverlapping: overlappingIDs.contains(segment.id),
                    isLowConfidence: false,
                    hasUnsavedTimingChange: false,
                    hasUnsavedTextChange: false,
                    hasLintFindings: false
                )
            } : nil
        )
    }

    func configurePromotion(
        editMode: Bool,
        isPromoted: Bool = true,
        isPlaybackFollowActive: Bool = false,
        exposedRowID: UUID? = nil,
        exposedRowExtensionHeight: CGFloat = 0,
        scrollDriver: SubtitleEditorScrollDriver? = nil
    ) {
        host.configurePromotion(
            SubtitleEditorScrubTranscriptPromotionState(
                isPromoted: isPromoted,
                usesEditModeRowPresentation: editMode,
                isPlaybackFollowActive: isPlaybackFollowActive,
                mirroredActiveSubtitleID: segments.first?.id,
                exposedRowID: exposedRowID,
                exposedRowExtensionHeight: exposedRowExtensionHeight
            ),
            scrollDriver: scrollDriver
        )
    }

    private static func packet(
        for segment: SubtitleSegment
    ) -> SubtitleEditorScrubTranscriptRowPresentation {
        SubtitleEditorScrubTranscriptRowPresentation(
            id: segment.id,
            rowHeight: 44,
            drawsSelectionChrome: true,
            panelBackgroundColor: .black,
            rowOverlayColor: nil,
            selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance(
                fillColor: nil,
                strokeColor: .white,
                usesLeadingAccent: true
            ),
            unselectedOverlapStrokeColor: nil,
            startTimeText: String(format: "%.2f", segment.start),
            endTimeText: nil,
            showsTimeDivider: false,
            timeColumnWidth: 60,
            timeTextColor: .white,
            timeBorderColor: .gray,
            timeDividerColor: .gray,
            textLines: [segment.text],
            textColor: .white,
            fontSize: 15,
            lineHeight: 20,
            showsLowConfidenceUnderline: false,
            speakerBadges: [],
            speakerLaneWidth: 0,
            warningColor: nil,
            markerColor: nil,
            markerBadgeText: nil,
            deleteFillColor: .darkGray,
            deleteBorderColor: .gray,
            deleteSymbolColor: .white,
            gapPrimaryActionText: nil,
            gapSecondaryActionText: nil,
            gapActionTextColor: .white
        )
    }
}
