import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// SOLGAP1127: a freshly loaded video with no captions shows one gap over the
/// whole timeline, and its "+" adds one caption over that whole span from both
/// the editor and the timeline segment.
@MainActor
struct SoleSilenceRowAddPolicyTests {
    @Test func onlyTheSoleGapIsTheSoleSilenceRow() {
        #expect(SoleSilenceRowAddPolicy.isSoleSilenceRow(isGap: true, rowCount: 1))
        #expect(!SoleSilenceRowAddPolicy.isSoleSilenceRow(isGap: true, rowCount: 2))
        #expect(!SoleSilenceRowAddPolicy.isSoleSilenceRow(isGap: false, rowCount: 1))
    }

    @Test func soleGapPlusSitsAfterItsStartAndOtherGapsStayCentred() {
        let offset = SoleSilenceRowAddPolicy.leadingGlyphCenterOffset
        // A 40 s gap at ~49 pt/s is ~2000 pt wide: centred "+" is off screen.
        #expect(
            SoleSilenceRowAddPolicy.glyphCenterOffset(blockWidth: 2000, isSoleSilenceRow: true)
                == offset
        )
        #expect(
            SoleSilenceRowAddPolicy.glyphCenterOffset(blockWidth: 2000, isSoleSilenceRow: false)
                == 1000
        )
        // A narrow sole gap never puts the "+" past its own middle.
        #expect(
            SoleSilenceRowAddPolicy.glyphCenterOffset(blockWidth: 60, isSoleSilenceRow: true)
                == 30
        )
        // The "+" and its 44 pt hit target stay clear of the playhead at x = 0.
        let hitWidth = TimelineSubtitleSegmentTouchSelectionPolicy.gapAddHitTargetWidth(blockWidth: 2000)
        #expect(offset - hitWidth / 2 > 0)
    }

    @Test func soleGapPlusIsDrawnActiveWithoutASelection() {
        #expect(SoleSilenceRowAddPolicy.drawsActiveAdd(isSelectedOrFocused: false, isSoleSilenceRow: true))
        #expect(!SoleSilenceRowAddPolicy.drawsActiveAdd(isSelectedOrFocused: false, isSoleSilenceRow: false))
        #expect(SoleSilenceRowAddPolicy.drawsActiveAdd(isSelectedOrFocused: true, isSoleSilenceRow: false))
        let presentation = SubtitleEditorSilenceAddPresentation.resolve(
            actionState: .enabled,
            isVisuallyActive: SoleSilenceRowAddPolicy.drawsActiveAdd(
                isSelectedOrFocused: false,
                isSoleSilenceRow: true
            )
        )
        #expect(presentation == .active)
    }

    @Test func freshVideoAddsOneCaptionOverTheWholeVideo() {
        let model = ContentViewModel(previewMode: false)
        let fps = 59.94
        let totalFrames = 2435
        let duration = Double(totalFrames) / fps
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: duration,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "IMG_2157.MOV"
        )
        #expect(model.subtitles.isEmpty)

        let rows = model.timelineSubtitles
        #expect(
            rows.count == 1,
            "rows: \(rows.map { "\($0.isGap) \($0.start)-\($0.end)" }) total \(model.canvasVideoState.totalFrames)"
        )
        guard let gap = rows.first, rows.count == 1 else { return }
        #expect(gap.isGap)
        #expect(SoleSilenceRowAddPolicy.isSoleSilenceRow(isGap: gap.isGap, rowCount: rows.count))
        let gapRange = FrameClockSync.segmentFrameRange(for: gap, fps: model.canvasVideoState.normalizedFPS)
        #expect(gapRange.lowerBound == 0)

        #expect(model.addSubtitleFromSilenceSegment(gap) == gap.id)
        #expect(model.subtitles.isEmpty)
        #expect(!model.canUndoSubtitleEdit)
        model.updateSubtitleText(for: gap.id, to: "첫 자막")

        #expect(model.subtitles.count == 1)
        let caption = model.subtitles.first
        #expect(caption?.isGap == false)
        #expect(caption?.start == gap.start)
        #expect(caption?.end == gap.end)
        #expect(model.timelineSubtitles.allSatisfy { !$0.isGap })

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.isEmpty)
    }
}
