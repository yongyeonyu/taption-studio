import Foundation
import Testing
@testable import TaptionCoreEngine

struct PackagedSubtitleEditModeDecisionPolicyTests {
    @Test func playheadSubtitleWinsSelectedFallback() {
        let playhead = UUID()
        let selected = UUID()
        let plan = resolve(
            currentFrame: 12,
            selectedSegmentID: selected,
            segments: [
                segment(playhead, 10, 20),
                segment(selected, 30, 40)
            ]
        )

        #expect(plan.action == .enterExisting(
            segmentID: playhead,
            source: .playheadSubtitle
        ))
    }

    @Test func playheadGapRequestsConversion() {
        let gap = UUID()
        let plan = resolve(
            currentFrame: 15,
            segments: [segment(gap, 10, 20, isGap: true)]
        )

        #expect(plan.action == .createFromGap(
            gapID: gap,
            range: .init(startFrame: 10, endFrame: 20)
        ))
    }

    @Test func selectedRealSubtitleIsFallbackOutsidePlayheadRanges() {
        let selected = UUID()
        let plan = resolve(
            currentFrame: 50,
            selectedSegmentID: selected,
            segments: [segment(selected, 10, 20)]
        )

        #expect(plan.action == .enterExisting(
            segmentID: selected,
            source: .selectedSubtitleFallback
        ))
    }

    @Test func emptyProjectCreatesOneSecondTargetClampedToTimeline() {
        let plan = resolve(
            currentFrame: 95,
            totalFrames: 100,
            segments: [],
            emptyDuration: 30
        )

        #expect(plan.action == .createFirstSubtitle(
            range: .init(startFrame: 95, endFrame: 100)
        ))
    }

    @Test func missingTargetIsStrictNoOpWithoutPlaybackMutation() {
        let plan = resolve(
            currentFrame: 50,
            totalFrames: 0,
            isPlaying: true
        )

        #expect(plan.action == .noOp(reason: .noEditableTarget))
        #expect(!plan.shouldPausePlayback)
        #expect(!plan.shouldResumeExplicitKeyboardHide)
    }

    @Test func activePencilCommitsAndExitsTerminally() {
        let active = UUID()
        let plan = resolve(
            scene: .internalEditing,
            activeEditingSegmentID: active
        )

        #expect(plan.action == .exitTerminally(targetSegmentID: active))
        #expect(plan.commitIntent == .commitAndExit)
        #expect(!plan.shouldPausePlayback)
    }

    @Test func activeF2PreservesSessionAsNoOp() {
        let plan = resolve(
            trigger: .f2,
            scene: .externalEditing,
            activeEditingSegmentID: UUID()
        )

        #expect(plan.action == .noOp(reason: .f2PreservesActiveSession))
        #expect(plan.commitIntent == .none)
    }

    @Test func validPlayingEntryDeclaresPauseAndRollback() {
        let plan = resolve(
            isPlaying: true,
            segments: [segment(UUID(), 0, 30)]
        )

        #expect(plan.shouldPausePlayback)
        #expect(plan.shouldRestorePlaybackIfEntryFails)
        #expect(plan.shouldResumeExplicitKeyboardHide)
        #expect(plan.preservesZoom)
    }

    @Test func onlyF2EntryRecentersBothSurfaces() {
        let target = segment(UUID(), 0, 30)
        let pencil = resolve(segments: [target])
        let f2 = resolve(trigger: .f2, segments: [target])

        #expect(!pencil.recentersSynchronizedSurfaces)
        #expect(f2.recentersSynchronizedSurfaces)
    }

    private func resolve(
        trigger: PackagedSubtitleEditModeTrigger = .pencil,
        scene: PackagedSubtitleEditModeInputScene = .internalPlayback,
        activeEditingSegmentID: UUID? = nil,
        currentFrame: Int = 0,
        totalFrames: Int = 100,
        selectedSegmentID: UUID? = nil,
        isPlaying: Bool = false,
        segments: [PackagedSubtitleEditModeSegment] = [],
        emptyDuration: Int = 30
    ) -> PackagedSubtitleEditModePlan {
        PackagedSubtitleEditModeDecisionPolicy.resolve(.init(
            trigger: trigger,
            inputScene: scene,
            activeEditingSegmentID: activeEditingSegmentID,
            currentFrame: currentFrame,
            totalFrames: totalFrames,
            selectedSegmentID: selectedSegmentID,
            segments: segments,
            requestedSurface: .timeline,
            emptyProjectTargetDurationFrames: emptyDuration,
            isPlaying: isPlaying
        ))
    }

    private func segment(
        _ id: UUID,
        _ start: Int,
        _ end: Int,
        isGap: Bool = false
    ) -> PackagedSubtitleEditModeSegment {
        .init(
            id: id,
            range: .init(
                startFrame: start,
                endFrame: end,
                allowsZeroDuration: isGap && start == end
            ),
            isGap: isGap
        )
    }
}
