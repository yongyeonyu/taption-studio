import Combine
import Foundation
import Testing
import UIKit
@testable import Taption

/// Owner 2026-08-05, defect #5 second report — 무음행 "+" 가 눌리지 않는다.
///
/// Field history the fix has to satisfy at once:
///
/// * build 34: the "+" worked at first and STOPPED after a subtitle move;
/// * build 35 (the shared-slot geometry fix): it did not work at all.
///
/// What the two reports have in common is the topology, not the arithmetic.
/// The promoted retained transcript paints every row opaquely over the
/// shipping SwiftUI list, so the "+" the owner sees is a picture, while the
/// only control that could fire lived in the list underneath — and that row
/// hands its whole hit area to the row-select rectangle whenever the panel is
/// not editable (`SubtitleEditorPanelView.rowView`,
/// `allowsHitTesting(allowsEditing || allowsSpeakerBadgeInteraction)`; a gap
/// row can never satisfy the speaker term). Sharing a rectangle between two
/// surfaces cannot repair that: one of them was still not listening.
///
/// So the surface that PAINTS the glyph now OWNS the touch. These tests pin
/// that contract: one geometry for picture and finger, pass-through for every
/// other point, survival across the post-move scroll handoff, and the
/// canonical single-commit document path.
@MainActor
struct SubtitleEditorSilenceAddHitTargetTests {
    // MARK: - One geometry for the picture and the finger

    /// The nonisolated lane constant the hit test runs on must stay equal to
    /// the shipping row's own trailing padding plus the trailing lane's 2pt
    /// inset — the arithmetic the retained surface used to inline.
    @Test func SharedSlotMirrorsTheShippingRowTrailingLane() {
        #expect(
            SubtitleEditorSilenceAddControlSlot.deleteControlTrailingInset
                == SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding + 2
        )

        let rowRect = CGRect(x: 0, y: 120, width: 420, height: 44)
        let deleteFrame = SubtitleEditorSilenceAddControlSlot.deleteControlFrame(
            inRow: rowRect
        )
        #expect(
            abs(
                deleteFrame.maxX
                    - (
                        rowRect.maxX
                            - SubtitleEditorPanelLayoutMetrics
                                .rowContentTrailingPadding
                            - 2
                    )
            ) < 0.001
        )
        #expect(abs(deleteFrame.midY - rowRect.midY) < 0.001)

        let slot = SubtitleEditorSilenceAddControlSlot.paintedGlyphAndHitTarget(
            inRow: rowRect
        )
        let column = SubtitleEditorSilenceAddControlSlot.columnFrame(
            deleteControlFrame: deleteFrame
        )
        #expect(
            slot.glyph
                == SubtitleEditorSilenceAddControlSlot.visualFrame(
                    inColumn: column
                )
        )
        #expect(
            slot.hitTarget
                == SubtitleEditorSilenceAddControlSlot.hitTargetFrame(
                    inColumn: column
                )
        )
        // What the eye sees is inside what the finger gets, on the row the
        // surface actually drew — not on a row-local rectangle that assumes
        // the row starts at y = 0.
        #expect(slot.hitTarget.contains(slot.glyph))
        #expect(abs(slot.hitTarget.midY - rowRect.midY) < 0.001)
        #expect(slot.hitTarget.maxX < deleteFrame.minX)
    }

    // MARK: - The painting surface answers for the glyph

    /// H1 rejected: the live button is not lost or shrunk — the painted glyph
    /// simply had no listener. The retained host now resolves its own painted
    /// "+" and claims exactly that rectangle.
    @Test func RetainedSurfaceClaimsThePaintedSilencePlus() {
        let fixture = GapHostFixture()
        fixture.mount()

        let glyphCenter = fixture.paintedGlyphCenter(rowIndex: GapHostFixture.gapRowIndex)
        let target = fixture.host.gapAddHitTarget(at: glyphCenter)
        #expect(target?.id == fixture.segments[GapHostFixture.gapRowIndex].id)
        #expect(target?.hitTarget.contains(glyphCenter) == true)
        #expect(target?.paintedGlyph.contains(glyphCenter) == true)
        #expect(fixture.host.hitTest(glyphCenter, with: nil) === fixture.host)
    }

    /// The claim is bounded: a subtitle row's identical column, the silence
    /// row's own text lane and the delete control all stay with the shipping
    /// list, so scrolling, row selection and "x" behave exactly as before.
    @Test func EveryOtherPointStillPassesThroughToTheShippingList() {
        let fixture = GapHostFixture()
        fixture.mount()

        let gapGlyph = fixture.paintedGlyphCenter(rowIndex: GapHostFixture.gapRowIndex)
        // Same column, but on a normal subtitle row: no "+" is painted there.
        let subtitleRowGlyph = fixture.paintedGlyphCenter(rowIndex: 0)
        #expect(fixture.host.gapAddHitTarget(at: subtitleRowGlyph) == nil)
        #expect(fixture.host.hitTest(subtitleRowGlyph, with: nil) == nil)

        // Row chrome on the silence row itself.
        let textLane = CGPoint(x: 40, y: gapGlyph.y)
        #expect(fixture.host.hitTest(textLane, with: nil) == nil)

        // The delete control, one lane gap to the trailing side.
        let deleteCenter = CGPoint(
            x: gapGlyph.x
                + SubtitleEditorSilenceAddControlSlot.columnWidth / 2
                + SubtitleEditorSilenceAddControlSlot.spacingToDeleteControl
                + SubtitleEditorDeleteControlVisualContract.hitTargetSize / 2,
            y: gapGlyph.y
        )
        #expect(fixture.host.gapAddHitTarget(at: deleteCenter) == nil)
        #expect(fixture.host.hitTest(deleteCenter, with: nil) == nil)
    }

    /// H3 addressed by construction: the post-move scroll handoff moves the
    /// painted glyph, and the target is resolved from the same offsets in the
    /// same view, so it moves with it. The old screen position stops
    /// answering; the new one answers.
    @Test func TargetFollowsTheGlyphAcrossThePostMoveScrollHandoff() {
        let fixture = GapHostFixture()
        fixture.mount()

        let beforeCenter = fixture.paintedGlyphCenter(
            rowIndex: GapHostFixture.gapRowIndex
        )
        #expect(fixture.host.gapAddHitTarget(at: beforeCenter) != nil)

        // The move-driven handoff: the shipping list writes a new offset and
        // the mirror moves the retained surface in the same turn.
        fixture.mirrorScroll(toOffsetY: GapHostFixture.rowHeight)

        let afterCenter = fixture.paintedGlyphCenter(
            rowIndex: GapHostFixture.gapRowIndex
        )
        #expect(
            abs(afterCenter.y - (beforeCenter.y - GapHostFixture.rowHeight))
                < 0.001
        )
        let afterTarget = fixture.host.gapAddHitTarget(at: afterCenter)
        #expect(afterTarget?.id == fixture.segments[GapHostFixture.gapRowIndex].id)
        #expect(afterTarget?.hitTarget.contains(afterCenter) == true)
        // The stale position is no longer this row's "+" — the picture is not
        // there any more either.
        #expect(fixture.host.gapAddHitTarget(at: beforeCenter)?.id
                != fixture.segments[GapHostFixture.gapRowIndex].id)
    }

    /// A re-promotion with a changed exposure window must not strand the
    /// glyph: whatever the surface paints, it answers for.
    @Test func RePromotionKeepsGlyphAndTargetCoincident() {
        let fixture = GapHostFixture()
        fixture.mount()
        fixture.mirrorScroll(toOffsetY: 88)

        // Re-promote the way a mode/selection change does after a move.
        fixture.promote(editMode: true, exposedRowID: fixture.segments[0].id)
        let center = fixture.paintedGlyphCenter(rowIndex: GapHostFixture.gapRowIndex)
        let target = fixture.host.gapAddHitTarget(at: center)
        #expect(target?.id == fixture.segments[GapHostFixture.gapRowIndex].id)
        #expect(target?.paintedGlyph.contains(center) == true)
    }

    /// Edit mode windows the live shipping row through the visual mask, but
    /// that row can be read-only at the current zoom. The promoted host keeps
    /// ownership of the shared "+" rectangle so the highlighted gap never
    /// displays an action that cannot fire.
    @Test func ExposedHighlightedGapKeepsThePromotedAddAction() {
        let fixture = GapHostFixture()
        fixture.mount()
        fixture.promote(
            editMode: true,
            mirroredActiveSubtitleID:
                fixture.segments[GapHostFixture.gapRowIndex].id,
            exposedRowID: fixture.segments[GapHostFixture.gapRowIndex].id
        )

        let center = fixture.paintedGlyphCenter(rowIndex: GapHostFixture.gapRowIndex)
        #expect(
            fixture.host.gapAddHitTarget(at: center)?.id
                == fixture.segments[GapHostFixture.gapRowIndex].id
        )
        #expect(fixture.host.hitTest(center, with: nil) === fixture.host)
        #expect(
            fixture.host.gapAddPresentationForTesting(
                id: fixture.segments[GapHostFixture.gapRowIndex].id
            ) == .active
        )
        var addedIDs: [UUID] = []
        fixture.host.onGapAddTapped = { addedIDs.append($0) }
        if let target = fixture.host.gapAddHitTarget(at: center) {
            fixture.host.performGapAdd(target)
        }
        #expect(
            addedIDs == [fixture.segments[GapHostFixture.gapRowIndex].id]
        )

        // Another silence row remains tappable but keeps the inactive palette.
        let otherCenter = fixture.paintedGlyphCenter(
            rowIndex: GapHostFixture.secondGapRowIndex
        )
        #expect(
            fixture.host.gapAddHitTarget(at: otherCenter)?.id
                == fixture.segments[GapHostFixture.secondGapRowIndex].id
        )
        #expect(
            fixture.host.gapAddPresentationForTesting(
                id: fixture.segments[GapHostFixture.secondGapRowIndex].id
            ) == .inactive
        )
    }

    /// The legacy (kill-switched) topology is untouched: the shipping list is
    /// the visible surface there, so the surface must claim nothing.
    @Test func LegacySurfaceClaimsNothing() {
        let fixture = GapHostFixture()
        fixture.mount()
        fixture.promote(editMode: false, isPromoted: false)

        let center = fixture.paintedGlyphCenter(rowIndex: GapHostFixture.gapRowIndex)
        #expect(fixture.host.gapAddHitTarget(at: center) == nil)
        #expect(fixture.host.hitTest(center, with: nil) == nil)
    }

    // MARK: - One tap, one placeholder, canonical path

    /// The owner rule: one tap on the visible "+" creates the placeholder
    /// subtitle. The surface routes to `addSubtitleFromSilenceSegment`, which
    /// is the same document commit, undo entry and frame range the shipping
    /// row's button uses — published once, on the tap's own turn.
    @Test func OneTapSelectsTheDraftAndTypingCommitsOnce() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-add-hit-target.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        ]
        _ = model.timelineDerivedState()
        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }

        let fixture = GapHostFixture(segments: model.timelineSubtitles)
        fixture.mount()
        fixture.host.onGapAddTapped = { segmentID in
            guard let segment = model.timelineSubtitles
                .first(where: { $0.id == segmentID }),
                  segment.isGap else {
                return
            }
            model.addSubtitleFromSilenceSegment(segment)
        }

        guard let gapIndex = model.timelineSubtitles.firstIndex(where: { $0.id == gap.id })
        else {
            Issue.record("Expected the gap to be rendered by the surface.")
            return
        }
        let center = fixture.paintedGlyphCenter(rowIndex: gapIndex)
        guard let target = fixture.host.gapAddHitTarget(at: center) else {
            Issue.record("The painted \"+\" did not claim its own glyph center.")
            return
        }

        var publishCount = 0
        let cancellable = model.$subtitles.dropFirst().sink { _ in publishCount += 1 }
        fixture.host.performGapAdd(target)

        withExtendedLifetime(cancellable) {
            #expect(publishCount == 0)
            #expect(model.selectedSubtitleID == gap.id)
            #expect(!model.canUndoSubtitleEdit)
            model.updateSubtitleText(for: gap.id, to: "새 본문")
            #expect(publishCount == 1)
            #expect(model.subtitles.filter { $0.text == "새 본문" }.count == 1)
        }
    }

    // MARK: - Source contracts

    /// The panel must not hand the whole surface back to `allowsHitTesting`
    /// false, or the glyph loses its listener again; and it must route the
    /// surface's tap into the canonical action the row's button uses.
    @Test func PanelKeepsTheSurfaceTapAndTheCanonicalAction() throws {
        let panelSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorPanelView.swift"
        )
        let mount = try sourceSlice(
            in: panelSource,
            from: "SubtitleEditorScrubTranscriptView(",
            to: "SubtitleEditorScrollbarView("
        )
        #expect(mount.contains("onGapAddTapped:"))
        #expect(mount.contains("onAddSubtitleFromSilenceSegment(segment)"))
        #expect(!mount.contains(".allowsHitTesting(false)"))
        #expect(mount.contains(".accessibilityHidden(true)"))

        let surfaceSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        // Pass-through stays the default: only the resolved glyph is claimed.
        let hitTest = try sourceSlice(
            in: surfaceSource,
            from: "override func hitTest(",
            to: "@objc private func handleGapAddTap("
        )
        #expect(hitTest.contains("gapAddHitTarget("))
        #expect(hitTest.contains("return nil"))
        #expect(hitTest.contains("return self"))
        #expect(surfaceSource.contains("silence_add_tap_missed"))
        #expect(!surfaceSource.contains("\"exposed_live_row\""))
        #expect(surfaceSource.contains("isSelectedOrFocused: showsFocusChrome"))
        #expect(
            surfaceSource.contains(
                "SubtitleEditorSilenceAddControlSlot.paintedGlyphAndHitTarget("
            )
        )
        // The retained cell no longer re-derives the trailing lane by hand.
        #expect(!surfaceSource.contains("let deleteSize ="))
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

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }
}

/// Retained-transcript host with two silence rows among ordinary subtitles.
/// Row heights and packets mirror the shipping metrics the surface consumes.
@MainActor
private final class GapHostFixture {
    static let gapRowIndex = 2
    static let secondGapRowIndex = 5
    static let rowHeight: CGFloat = 44
    /// Six rows visible (0…263) out of twelve, so both silence rows are on
    /// screen at rest and the mirrored handoff below still has room to move.
    static let hostSize = CGSize(width: 420, height: 264)
    static let rowCount = 12

    let host = SubtitleEditorScrubTranscriptHostView()
    let segments: [SubtitleSegment]
    private let scrollView = UIScrollView()
    private let driver = SubtitleEditorScrollDriver()

    init(segments: [SubtitleSegment]? = nil) {
        self.segments = segments ?? (0..<Self.rowCount).map { index in
            SubtitleSegment(
                index: index,
                start: Double(index),
                end: Double(index) + 1,
                text: "row \(index)",
                isGap: index == Self.gapRowIndex || index == Self.secondGapRowIndex
            )
        }
    }

    func mount() {
        host.frame = CGRect(origin: .zero, size: Self.hostSize)
        host.layoutIfNeeded()
        configure(revision: 1)
        scrollView.frame = CGRect(origin: .zero, size: Self.hostSize)
        scrollView.contentSize = CGSize(
            width: Self.hostSize.width,
            height: Self.rowHeight * CGFloat(segments.count)
        )
        driver.attach(scrollView: scrollView)
        promote(editMode: false)
        host.layoutIfNeeded()
    }

    /// The shipping list's scroll write, mirrored into the retained surface in
    /// the same turn — the shape a whole-segment move leaves behind.
    func mirrorScroll(toOffsetY offsetY: CGFloat) {
        scrollView.contentOffset = CGPoint(x: 0, y: offsetY)
    }

    /// Center of the circle this surface actually paints for `rowIndex`,
    /// recomputed from the same row geometry the cell draws with.
    func paintedGlyphCenter(rowIndex: Int) -> CGPoint {
        let rowMinY = SubtitleEditorBoundaryFocusPolicy.headContentInset
            + Self.rowHeight * CGFloat(rowIndex)
            - scrollView.contentOffset.y
        let rowRect = CGRect(
            x: 0,
            y: rowMinY,
            width: Self.hostSize.width,
            height: Self.rowHeight
        )
        return SubtitleEditorSilenceAddControlSlot
            .paintedGlyphAndHitTarget(inRow: rowRect)
            .glyph
            .center
    }

    func configure(revision: Int, editMode: Bool = false) {
        host.configure(
            sourceName: "silence-add-fixture",
            subtitles: segments,
            layoutKey: SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: revision,
                projectionKey: .all,
                panelWidthPixels: Int(Self.hostSize.width * 2),
                textSizeStep: 0,
                hidesTimeTags: false,
                usesEditModeRowPresentation: editMode,
                viewportIndexGeneration: 0,
                visualState: SubtitleEditorScrubTranscriptVisualStateKey(
                    overlappingSubtitleIDs: [],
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
            rowPresentation: { Self.packet(for: $0) }
        )
    }

    func promote(
        editMode: Bool,
        isPromoted: Bool = true,
        mirroredActiveSubtitleID: UUID? = nil,
        exposedRowID: UUID? = nil
    ) {
        host.configurePromotion(
            SubtitleEditorScrubTranscriptPromotionState(
                isPromoted: isPromoted,
                usesEditModeRowPresentation: editMode,
                isPlaybackFollowActive: false,
                mirroredActiveSubtitleID:
                    mirroredActiveSubtitleID ?? segments.first?.id,
                exposedRowID: exposedRowID,
                exposedRowExtensionHeight: 0
            ),
            scrollDriver: driver
        )
    }

    private static func packet(
        for segment: SubtitleSegment
    ) -> SubtitleEditorScrubTranscriptRowPresentation {
        SubtitleEditorScrubTranscriptRowPresentation(
            id: segment.id,
            rowHeight: rowHeight,
            drawsSelectionChrome: true,
            panelBackgroundColor: .black,
            rowOverlayColor: nil,
            selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance(
                fillColor: nil,
                strokeColor: .white,
                usesLeadingAccent: true
            ),
            unselectedOverlapStrokeColor: nil,
            startTimeText: "00:00",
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
            // Exactly what the shipping panel builds for a gap row.
            gapPrimaryActionText: segment.isGap ? "+" : nil,
            gapSecondaryActionText: nil,
            gapActionTextColor: .red
        )
    }
}

private extension CGRect {
    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}
