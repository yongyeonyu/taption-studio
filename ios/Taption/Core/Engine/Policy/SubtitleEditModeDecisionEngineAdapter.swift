import Foundation
import TaptionCoreEngine

/// App-model conversion seam for the package-owned pencil/F2 decision engine.
/// UI mutation, keyboard ownership and diagnostics remain in the caller.
nonisolated enum SubtitleEditModeDecisionEngineAdapter {
    enum TargetSource: Equatable, Sendable {
        case playheadSubtitle
        case playheadGap
        case selectedSubtitleFallback
        case emptyProjectPlayhead
    }

    enum NoOpReason: Equatable, Sendable {
        case f2PreservesActiveSession
        case noEditableTarget
    }

    enum Action: Equatable, Sendable {
        case noOp(reason: NoOpReason)
        case enterExisting(segmentID: UUID, source: TargetSource)
        case createFromGap(
            gapID: UUID,
            range: SubtitleBoundaryFrameRange
        )
        case createFirstSubtitle(range: SubtitleBoundaryFrameRange)
        case exitTerminally(targetSegmentID: UUID?)
    }

    struct Plan: Equatable, Sendable {
        let action: Action
        let shouldPausePlayback: Bool
        let preservesZoom: Bool
        let recentersSynchronizedSurfaces: Bool
        let shouldResumeExplicitKeyboardHide: Bool
        let shouldRestorePlaybackIfEntryFails: Bool
        let commitsAndExits: Bool
    }

    static func resolve(
        trigger: SubtitleEditingEntryTrigger,
        inputScene: EditorInputScene,
        activeEditingSegmentID: UUID?,
        currentFrame: Int,
        totalFrames: Int,
        selectedSegmentID: UUID?,
        segments: [SubtitleSegment],
        fps: Double,
        requestedSurface: EditorEditingSurface,
        isPlaying: Bool
    ) -> Plan {
        let packaged = PackagedSubtitleEditModeDecisionPolicy.resolve(.init(
            trigger: trigger == .pencil ? .pencil : .f2,
            inputScene: packagedScene(inputScene),
            activeEditingSegmentID: activeEditingSegmentID,
            currentFrame: currentFrame,
            totalFrames: totalFrames,
            selectedSegmentID: selectedSegmentID,
            segments: segments.map { segment in
                let range = FrameClockSync.segmentFrameRange(
                    for: segment,
                    fps: fps
                )
                return PackagedSubtitleEditModeSegment(
                    id: segment.id,
                    range: PackagedSubtitleSegmentFrameRange(
                        startFrame: range.lowerBound,
                        endFrame: range.upperBound,
                        allowsZeroDuration: segment.isGap
                            && range.lowerBound == range.upperBound
                    ),
                    isGap: segment.isGap
                )
            },
            requestedSurface: requestedSurface == .timeline
                ? .timeline
                : .subtitleEditor,
            emptyProjectTargetDurationFrames: max(1, Int(fps.rounded())),
            isPlaying: isPlaying
        ))
        return Plan(
            action: action(packaged.action),
            shouldPausePlayback: packaged.shouldPausePlayback,
            preservesZoom: packaged.preservesZoom,
            recentersSynchronizedSurfaces:
                packaged.recentersSynchronizedSurfaces,
            shouldResumeExplicitKeyboardHide:
                packaged.shouldResumeExplicitKeyboardHide,
            shouldRestorePlaybackIfEntryFails:
                packaged.shouldRestorePlaybackIfEntryFails,
            commitsAndExits: packaged.commitIntent == .commitAndExit
        )
    }

    static func targetSourceLabel(_ source: TargetSource) -> String {
        switch source {
        case .playheadSubtitle: "playhead_subtitle"
        case .playheadGap: "playhead_gap"
        case .selectedSubtitleFallback: "selected_subtitle_fallback"
        case .emptyProjectPlayhead: "empty_project_playhead"
        }
    }

    private static func action(
        _ action: PackagedSubtitleEditModeAction
    ) -> Action {
        switch action {
        case let .noOp(reason):
            return .noOp(reason: reason == .f2PreservesActiveSession
                ? .f2PreservesActiveSession
                : .noEditableTarget)
        case let .enterExisting(segmentID, source):
            return .enterExisting(
                segmentID: segmentID,
                source: targetSource(source)
            )
        case let .createFromGap(gapID, range):
            return .createFromGap(
                gapID: gapID,
                range: appRange(range)
            )
        case let .createFirstSubtitle(range):
            return .createFirstSubtitle(range: appRange(range))
        case let .exitTerminally(targetSegmentID):
            return .exitTerminally(targetSegmentID: targetSegmentID)
        }
    }

    private static func targetSource(
        _ source: PackagedSubtitleEditModeTargetSource
    ) -> TargetSource {
        switch source {
        case .playheadSubtitle: .playheadSubtitle
        case .playheadGap: .playheadGap
        case .selectedSubtitleFallback: .selectedSubtitleFallback
        case .emptyProjectPlayhead: .emptyProjectPlayhead
        }
    }

    private static func appRange(
        _ range: PackagedSubtitleSegmentFrameRange
    ) -> SubtitleBoundaryFrameRange {
        SubtitleBoundaryFrameRange(
            startFrame: range.startFrame,
            endFrame: range.endFrame,
            allowsZeroDuration: range.startFrame == range.endFrame
        )
    }

    private static func packagedScene(
        _ scene: EditorInputScene
    ) -> PackagedSubtitleEditModeInputScene {
        switch scene {
        case .externalPlayback: .externalPlayback
        case .externalEditing: .externalEditing
        case .internalPlayback: .internalPlayback
        case .internalEditing: .internalEditing
        }
    }
}
