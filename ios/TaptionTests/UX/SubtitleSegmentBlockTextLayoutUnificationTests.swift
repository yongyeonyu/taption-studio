import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Taption

/// Owner directive 2026-07-29: `위쪽 정렬이 기본으로 모두 통일. 줌인/아웃에서
/// UI는 1종으로 통일.`
///
/// The subtitle lane had two text presentations and swapped between them at the
/// pinch boundary (`SubtitleLaneBasePresentationOwnerPolicy`): the settled page
/// drew top-leading wrapped lines, while the retained vector scene drew one
/// vertically-and-horizontally centered line whose horizontal inset additionally
/// stepped from 8 pt to 48 pt at the arrow-visibility zoom threshold.
///
/// These tests pin the single presentation: one top-leading layout, identical at
/// every zoom and in every gesture state, resolved from
/// `SubtitleSegmentBlockTextLayoutPolicy`.
@MainActor
struct SubtitleSegmentBlockTextLayoutUnificationTests {
    private let fontSize: CGFloat = 15
    private let arrowWidth: CGFloat = 36
    private let arrowInset: CGFloat = 6

    // MARK: Layout policy

    @Test func subtitleBlockTextStaysTopAlignedAtEveryBlockWidth() {
        let widths: [CGFloat] = [46, 90, 200, 800, 4_000]
        for width in widths {
            for index in 0..<3 {
                let frame = SubtitleSegmentBlockTextLayoutPolicy.lineFrame(
                    index: index,
                    segmentWidth: width,
                    fontSize: fontSize,
                    arrowInset: arrowInset,
                    arrowWidth: arrowWidth
                )
                // Vertical origin is a pure function of the line index and the
                // font size. Zoom (block width) can never move it.
                #expect(
                    frame.minY == SubtitleSegmentBlockTextLayoutPolicy.lineTopY(
                        index: index,
                        fontSize: fontSize
                    )
                )
                #expect(
                    frame.height
                        == SubtitleSegmentBlockTextLayoutPolicy.lineAdvance(
                            fontSize: fontSize
                        )
                )
            }
        }
        #expect(SubtitleSegmentBlockTextLayoutPolicy.isTopAligned)
        #expect(SubtitleSegmentBlockTextLayoutPolicy.isLeadingAligned)
        #expect(
            SubtitleSegmentBlockTextLayoutPolicy.lineTopY(
                index: 0,
                fontSize: fontSize
            ) == SubtitleSegmentBlockTextLayoutPolicy.topInset
        )
    }

    @Test func subtitleBlockTextLayoutDelegatesToTheSettledSurfaceOwners() {
        #expect(
            SubtitleSegmentBlockTextLayoutPolicy.topInset
                == SegmentTimelineStaticTextGeometry.topInset
        )
        #expect(
            SubtitleSegmentBlockTextLayoutPolicy.lineAdvance(fontSize: fontSize)
                == SegmentTimelineStaticTextGeometry.lineAdvance(
                    fontSize: fontSize
                )
        )
        for index in 0..<4 {
            #expect(
                SubtitleSegmentBlockTextLayoutPolicy.lineTopY(
                    index: index,
                    fontSize: fontSize
                ) == SegmentTimelineStaticTextGeometry.lineTopY(
                    index: index,
                    fontSize: fontSize
                )
            )
        }
        for width in [24, 90, 400] as [CGFloat] {
            #expect(
                SubtitleSegmentBlockTextLayoutPolicy.edgeInset(
                    segmentWidth: width,
                    arrowInset: arrowInset,
                    arrowWidth: arrowWidth
                ) == SubtitleSegmentTextSafeAreaPolicy.edgeInset(
                    segmentWidth: width,
                    arrowInset: arrowInset,
                    arrowWidth: arrowWidth
                )
            )
        }
        #expect(
            SubtitleSegmentBlockTextLayoutPolicy.maximumVisibleLineCount(
                fontSize: fontSize
            ) == TimelineSubtitleSegmentTextPresentationPolicy
                .maximumVisibleLineCount(
                    blockHeight: max(58, ceil(fontSize * 2 + 40)),
                    fontSize: fontSize
                )
        )
    }

    /// The retired vector-scene inset was `showsArrows ? arrowInset +
    /// arrowWidth + 6 : 8`, so subtitle text jumped 40 pt sideways the moment a
    /// zoom step crossed the arrow-visibility width. The shared inset is
    /// continuous across the same threshold.
    @Test func subtitleBlockTextInsetDoesNotStepAtTheArrowVisibilityThreshold() {
        let threshold = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInset
            )
        let below = threshold - 1
        let above = threshold + 1
        #expect(
            !SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: below,
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInset
            )
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: above,
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInset
            )
        )

        let insetBelow = SubtitleSegmentBlockTextLayoutPolicy.edgeInset(
            segmentWidth: below,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
        let insetAbove = SubtitleSegmentBlockTextLayoutPolicy.edgeInset(
            segmentWidth: above,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
        // When the requested arrow clearance no longer fits, each edge tracks
        // half of the block-width delta continuously. This is a 1pt movement
        // over the 2pt fixture span, not the retired 30pt visibility jump.
        #expect(abs(insetAbove - insetBelow) <= abs(above - below) / 2)

        // The retired branch is what a 40 pt step looks like.
        let retiredBelow: CGFloat = 8
        let retiredAbove = arrowInset + arrowWidth + 6
        #expect(retiredAbove - retiredBelow >= 30)
    }

    // MARK: Retained vector scene (the surface that owns pinch)

    @Test func retainedSceneKeepsSubtitleTextTopLeadingAcrossAZoomSweep() {
        let host = makeHost(text: "Fixed glyphs")
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)

        // Low, middle and high zoom in one gesture.
        for scale in [1, 0.5, 2, 4, 8] as [CGFloat] {
            host.applyTimelinePinchGeometry(scaleX: scale, projectFrame: 500)
            let blockWidth = host.firstVisibleNodeWidthForTesting
            let frames = host.firstVisibleNodeTextLineFramesForTesting
            #expect(!frames.isEmpty)
            for (index, frame) in frames.enumerated() {
                let expected = SubtitleSegmentBlockTextLayoutPolicy.lineFrame(
                    index: index,
                    segmentWidth: blockWidth,
                    fontSize: fontSize,
                    arrowInset: arrowInset,
                    arrowWidth: arrowWidth
                )
                #expect(frame.origin == expected.origin)
                #expect(frame.size == expected.size)
                // The whole point of the report: the first line never leaves
                // the top of the block at any zoom.
                #expect(
                    frame.minY
                        == SubtitleSegmentBlockTextLayoutPolicy.lineTopY(
                            index: index,
                            fontSize: fontSize
                        )
                )
            }
        }
    }

    @Test func retainedSceneNeverCentersSubtitleText() {
        let host = makeHost(text: "Fixed glyphs")
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        for scale in [1, 3, 9] as [CGFloat] {
            host.applyTimelinePinchGeometry(scaleX: scale, projectFrame: 500)
            let modes = host.visibleNodeTextAlignmentModesForTesting
            #expect(!modes.isEmpty)
            #expect(modes.allSatisfy { $0 == .left })
            #expect(!modes.contains(.center))
        }
    }

    @Test func retainedScenePresentsTheSettledWrappedLineCount() {
        let text =
            "This subtitle line is long enough that the settled page wraps it"
        let host = makeHost(text: text)
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        let blockWidth = host.firstVisibleNodeWidthForTesting
        let settledLines = SubtitleSegmentBlockTextLayoutPolicy.displayLines(
            text: text,
            segmentWidth: blockWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth,
            fontSize: fontSize
        )
        // Guard the fixture: a single-line wrap would make this vacuous.
        #expect(settledLines.count > 1)
        #expect(host.firstVisibleNodeTextLinesForTesting == settledLines)
        #expect(
            host.firstVisibleNodeTextLineFramesForTesting.count
                == settledLines.count
        )
    }

    @Test func retainedSceneAppliesTheSettledLegibilityGateAtEveryZoom() {
        let wide = makeHost(text: "Fixed glyphs")
        wide.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        #expect(
            SubtitleSegmentBlockTextLayoutPolicy.rendersText(
                segmentWidth: wide.firstVisibleNodeWidthForTesting
            )
        )
        #expect(!wide.firstVisibleNodeTextLineFramesForTesting.isEmpty)

        // 40 pt block: the settled page draws no text at all below 44 pt, so
        // neither may this scene.
        let narrow = makeHost(
            text: "Fixed glyphs",
            startFrame: 480,
            endFrame: 520
        )
        narrow.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        let narrowWidth = narrow.firstVisibleNodeWidthForTesting
        #expect(
            narrowWidth
                < TimelineSubtitleSegmentContentVisibilityPolicy
                    .minimumTextDisplayWidth
        )
        #expect(
            !SubtitleSegmentBlockTextLayoutPolicy.rendersText(
                segmentWidth: narrowWidth
            )
        )
        #expect(narrow.firstVisibleNodeTextLineFramesForTesting.isEmpty)
        #expect(narrow.fixedTextNodeCount == 0)

        // The gate follows the live width inside one gesture, so a block that
        // grows past the threshold gains its text on that input frame instead
        // of waiting for release.
        for scale in [1, 1.5, 2] as [CGFloat] {
            narrow.applyTimelinePinchGeometry(scaleX: scale, projectFrame: 500)
            let width = narrow.firstVisibleNodeWidthForTesting
            #expect(
                !narrow.firstVisibleNodeTextLineFramesForTesting.isEmpty
                    == SubtitleSegmentBlockTextLayoutPolicy.rendersText(
                        segmentWidth: width
                    )
            )
        }
        #expect(!narrow.firstVisibleNodeTextLineFramesForTesting.isEmpty)
    }

    /// Budget contract. Re-running CoreText line breaking on every pinch input
    /// frame would blow the 4.167 ms interaction budget, so the wrap is frozen
    /// for the gesture and resolved again exactly once on commit.
    @Test func pinchInputFramesFreezeTheWrapAndCommitResolvesTheSettledWrap() {
        let text =
            "This subtitle line is long enough that the settled page wraps it"
        let host = makeHost(text: text)
        host.beginTimelinePinchGeometry(scaleX: 1, projectFrame: 500)
        let gestureLines = host.firstVisibleNodeTextLinesForTesting
        #expect(gestureLines.count > 1)

        for scale in [1.2, 1.6, 2.4, 3.2, 4] as [CGFloat] {
            host.applyTimelinePinchGeometry(scaleX: scale, projectFrame: 500)
            // Same strings on every input frame: no re-bake happened.
            #expect(host.firstVisibleNodeTextLinesForTesting == gestureLines)
        }

        host.finishTimelinePinchGeometry(scaleX: 4, projectFrame: 500)
        let committedWidth = host.firstVisibleNodeWidthForTesting
        let settledLines = SubtitleSegmentBlockTextLayoutPolicy.displayLines(
            text: text,
            segmentWidth: committedWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth,
            fontSize: fontSize
        )
        // The commit width is 4x wider, so the settled wrap really is different
        // from the frozen one; the scene hands the SwiftUI page a matching
        // layout instead of one that changes under it.
        #expect(settledLines != gestureLines)
        #expect(host.firstVisibleNodeTextLinesForTesting == settledLines)
    }

    // MARK: Fixtures

    private func makeHost(
        text: String,
        startFrame: Int = 400,
        endFrame: Int = 600
    ) -> TimelineSegmentSurfaceHostUIView {
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        host.configure(
            TimelineSegmentSurfaceLayerConfig(
                topY: 8,
                height: 70,
                gapFillColor: .darkGray,
                subtitleFillColor: .systemBlue,
                selectedFillColor: .systemTeal,
                inactiveStrokeColor: .gray,
                selectedStrokeColor: .white,
                textColor: .white,
                warningTextColor: .systemYellow,
                recognizedVoiceTextColor: .systemGreen,
                arrowFillColor: UIColor.white.withAlphaComponent(0.56),
                arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
                fontSize: fontSize,
                arrowWidth: arrowWidth,
                arrowHeight: 24,
                arrowInset: arrowInset,
                displayScale: 2
            )
        )
        host.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 1_000,
                fps: 30,
                segments: [
                    .init(
                        id: UUID(),
                        startFrame: startFrame,
                        endFrame: endFrame,
                        isGap: false,
                        text: text
                    )
                ],
                clips: []
            ),
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 500,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        return host
    }
}
