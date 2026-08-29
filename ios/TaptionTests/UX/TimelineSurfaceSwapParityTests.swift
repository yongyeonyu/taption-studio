import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Tripwires for the two owner-reported regression families of 2026-07-28.
///
/// Both had the same shape: one visual is drawn by two different surfaces and
/// the surfaces disagreed, so swapping between them moved pixels. These tests
/// pin the shared constants that keep the surfaces identical, so a future
/// change to one side cannot silently fork from the other.
struct TimelineSurfaceSwapParityTests {

    // MARK: - B-1: red dashed destination guide (subtitle + clip)

    /// The subtitle core stays 1pt while clip trim adds exactly one physical
    /// pixel. Both keep the shared dash and glow treatment.
    @Test func destinationGuidesKeepSharedDashedChrome() {
        #expect(TimelineDestinationGuideVisual.lineWidth == 1)
        #expect(TimelineDestinationGuideVisual.dash == [5, 4])
        #expect(TimelineDestinationGuideVisual.glowRadius == 1.5)
        #expect(TimelineDestinationGuideVisual.glowOpacity < TimelineDestinationGuideVisual.strokeOpacity)
        // The glow may never dim the core stroke.
        #expect(TimelineDestinationGuideVisual.strokeOpacity == 0.98)
    }

    /// Both guides must draw the glow, and both must read it from the shared
    /// constants — a literal on either side is how the two surfaces forked the
    /// first time.
    @Test func bothDestinationGuidesDrawTheSharedGlow() throws {
        let subtitleSource = try guideSourceText(
            "Taption/UI/Release/SubtitleBoundarySnapFeedback.swift"
        )
        let clipSource = try guideSourceText(
            "Taption/UI/Release/WaveformPanelView.swift"
        )
        for source in [subtitleSource, clipSource] {
            #expect(source.contains("radius: TimelineDestinationGuideVisual.glowRadius"))
            #expect(
                source.contains(
                    ".opacity(TimelineDestinationGuideVisual.glowOpacity)"
                )
            )
            #expect(source.contains("lineWidth: TimelineDestinationGuideVisual.lineWidth")
                || source.contains("let lineWidth = TimelineDestinationGuideVisual.lineWidth")
                || source.contains("let guideLineWidth = TimelineDestinationGuideVisual.clipTrimLineWidth"))
            #expect(source.contains("TimelineDestinationGuideVisual.pixelAlignedX("))
        }
    }

    private func guideSourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    @Test func destinationGuideCenterLandsOnAPhysicalPixelBoundary() {
        // A 1pt line on a 2x display is 2 physical pixels: an even width, so
        // the center belongs on a whole pixel.
        let twoX = TimelineDestinationGuideVisual.pixelAlignedX(10.31, displayScale: 2)
        #expect((twoX * 2).truncatingRemainder(dividingBy: 1) == 0)

        // On a 3x display it is 3 physical pixels: an odd width, so the center
        // belongs on a half pixel.
        let threeX = TimelineDestinationGuideVisual.pixelAlignedX(10.31, displayScale: 3)
        #expect((threeX * 3).truncatingRemainder(dividingBy: 1) == 0.5)
    }

    @Test func destinationGuideAlignmentStaysNearTheRequestedPosition() {
        for scale in [CGFloat(1), 2, 3] {
            for raw in [CGFloat(0), 7.5, 123.49, 4096.77] {
                let aligned = TimelineDestinationGuideVisual.pixelAlignedX(
                    raw,
                    displayScale: scale
                )
                // Snapping may never move the guide by a visible amount: at
                // most half a physical pixel.
                #expect(abs(aligned - raw) <= 0.5 / scale + 0.0001)
            }
        }
    }

    @Test func destinationGuideAlignmentSurvivesDegenerateScale() {
        #expect(TimelineDestinationGuideVisual.pixelAlignedX(12.5, displayScale: 0) == 12.5)
        #expect(TimelineDestinationGuideVisual.pixelAlignedX(12.5, displayScale: -2) == 12.5)
    }

    @Test func clipTrimGuideAddsOnePhysicalPixelAndUsesMatchingAlignment() {
        for scale in [CGFloat(1), 2, 3] {
            let width = TimelineDestinationGuideVisual.clipTrimLineWidth(
                displayScale: scale
            )
            #expect(
                abs(
                    width * scale
                        - (TimelineDestinationGuideVisual.lineWidth * scale + 1)
                ) < 0.0001
            )
            let aligned = TimelineDestinationGuideVisual.pixelAlignedX(
                10.31,
                displayScale: scale,
                lineWidth: width
            )
            let centerFraction = (aligned * scale).truncatingRemainder(dividingBy: 1)
            let physicalWidth = Int((width * scale).rounded())
            #expect(centerFraction == (physicalWidth.isMultiple(of: 2) ? 0 : 0.5))
        }
    }

    // MARK: - B-2: subtitle segment text surface swap on selection

    @Test func editTargetTextSurfaceStartsWhereTheRetainedRasterStarts() {
        // The SwiftUI surface that covers the retained raster while a segment
        // owns the edit session uses `topInset` as its top padding, and the
        // raster draws line 0 at `lineTopY(index: 0,)`. If these ever differ,
        // selecting a segment makes its text pop.
        for fontSize in [CGFloat(11), 13, 17, 24] {
            #expect(
                SegmentTimelineStaticTextGeometry.lineTopY(index: 0, fontSize: fontSize)
                    == SegmentTimelineStaticTextGeometry.topInset
            )
        }
    }

    @Test func retainedRasterLinesAdvanceByTheSharedLineAdvance() {
        let fontSize: CGFloat = 13
        let advance = SegmentTimelineStaticTextGeometry.lineAdvance(fontSize: fontSize)
        let first = SegmentTimelineStaticTextGeometry.lineTopY(index: 0, fontSize: fontSize)
        let second = SegmentTimelineStaticTextGeometry.lineTopY(index: 1, fontSize: fontSize)
        let third = SegmentTimelineStaticTextGeometry.lineTopY(index: 2, fontSize: fontSize)
        #expect(second - first == advance)
        #expect(third - second == advance)
    }

    @Test func visibleLineBudgetUsesTheSameAdvanceAsTheRasterizer() {
        let fontSize: CGFloat = 13
        let advance = SegmentTimelineStaticTextGeometry.lineAdvance(fontSize: fontSize)
        let blockHeight = 12 + advance * 3
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.maximumVisibleLineCount(
                blockHeight: blockHeight,
                fontSize: fontSize
            ) == 3
        )
    }

    @Test func retainedTextLayerYieldsOnlyToTheActiveEditTarget() {
        // Selection swaps the surface; that is the swap this file guards.
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.usesRetainedStaticTextLayer(
                requested: true,
                isEditingSessionTarget: false
            )
        )
        #expect(
            !TimelineSubtitleSegmentTextPresentationPolicy.usesRetainedStaticTextLayer(
                requested: true,
                isEditingSessionTarget: true
            )
        )
    }
}
