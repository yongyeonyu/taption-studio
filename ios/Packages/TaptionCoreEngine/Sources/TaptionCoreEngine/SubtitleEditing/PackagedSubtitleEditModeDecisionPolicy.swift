import Foundation

public enum PackagedSubtitleEditModeTrigger: Equatable, Sendable {
    case pencil
    case f2
}

public enum PackagedSubtitleEditModeInputScene: Equatable, Sendable {
    case externalPlayback
    case externalEditing
    case internalPlayback
    case internalEditing

    public var isEditing: Bool {
        self == .externalEditing || self == .internalEditing
    }
}

public enum PackagedSubtitleEditModeSurface: Equatable, Sendable {
    case timeline
    case subtitleEditor
}

public struct PackagedSubtitleEditModeSegment: Equatable, Sendable {
    public let id: UUID
    public let range: PackagedSubtitleSegmentFrameRange
    public let isGap: Bool

    public init(
        id: UUID,
        range: PackagedSubtitleSegmentFrameRange,
        isGap: Bool
    ) {
        self.id = id
        self.range = range
        self.isGap = isGap
    }
}

public enum PackagedSubtitleEditModeTargetSource: Equatable, Sendable {
    case playheadSubtitle
    case playheadGap
    case selectedSubtitleFallback
    case emptyProjectPlayhead
}

public enum PackagedSubtitleEditModeNoOpReason: Equatable, Sendable {
    case f2PreservesActiveSession
    case noEditableTarget
}

public enum PackagedSubtitleEditModeCommitIntent: Equatable, Sendable {
    case none
    case commitAndExit
}

public enum PackagedSubtitleEditModeAction: Equatable, Sendable {
    case noOp(reason: PackagedSubtitleEditModeNoOpReason)
    case enterExisting(
        segmentID: UUID,
        source: PackagedSubtitleEditModeTargetSource
    )
    case createFromGap(
        gapID: UUID,
        range: PackagedSubtitleSegmentFrameRange
    )
    case createFirstSubtitle(
        range: PackagedSubtitleSegmentFrameRange
    )
    case exitTerminally(targetSegmentID: UUID?)
}

public struct PackagedSubtitleEditModeInput: Equatable, Sendable {
    public let trigger: PackagedSubtitleEditModeTrigger
    public let inputScene: PackagedSubtitleEditModeInputScene
    public let activeEditingSegmentID: UUID?
    public let currentFrame: Int
    public let totalFrames: Int
    public let selectedSegmentID: UUID?
    public let segments: [PackagedSubtitleEditModeSegment]
    public let requestedSurface: PackagedSubtitleEditModeSurface
    public let emptyProjectTargetDurationFrames: Int
    public let isPlaying: Bool

    public init(
        trigger: PackagedSubtitleEditModeTrigger,
        inputScene: PackagedSubtitleEditModeInputScene,
        activeEditingSegmentID: UUID?,
        currentFrame: Int,
        totalFrames: Int,
        selectedSegmentID: UUID?,
        segments: [PackagedSubtitleEditModeSegment],
        requestedSurface: PackagedSubtitleEditModeSurface,
        emptyProjectTargetDurationFrames: Int,
        isPlaying: Bool
    ) {
        self.trigger = trigger
        self.inputScene = inputScene
        self.activeEditingSegmentID = activeEditingSegmentID
        self.currentFrame = currentFrame
        self.totalFrames = totalFrames
        self.selectedSegmentID = selectedSegmentID
        self.segments = segments
        self.requestedSurface = requestedSurface
        self.emptyProjectTargetDurationFrames = emptyProjectTargetDurationFrames
        self.isPlaying = isPlaying
    }
}

public struct PackagedSubtitleEditModePlan: Equatable, Sendable {
    public let action: PackagedSubtitleEditModeAction
    public let requestedSurface: PackagedSubtitleEditModeSurface
    public let shouldPausePlayback: Bool
    public let preservesZoom: Bool
    public let recentersSynchronizedSurfaces: Bool
    public let shouldResumeExplicitKeyboardHide: Bool
    public let shouldRestorePlaybackIfEntryFails: Bool
    public let commitIntent: PackagedSubtitleEditModeCommitIntent

    public init(
        action: PackagedSubtitleEditModeAction,
        requestedSurface: PackagedSubtitleEditModeSurface,
        shouldPausePlayback: Bool,
        preservesZoom: Bool,
        recentersSynchronizedSurfaces: Bool,
        shouldResumeExplicitKeyboardHide: Bool,
        shouldRestorePlaybackIfEntryFails: Bool,
        commitIntent: PackagedSubtitleEditModeCommitIntent
    ) {
        self.action = action
        self.requestedSurface = requestedSurface
        self.shouldPausePlayback = shouldPausePlayback
        self.preservesZoom = preservesZoom
        self.recentersSynchronizedSurfaces = recentersSynchronizedSurfaces
        self.shouldResumeExplicitKeyboardHide = shouldResumeExplicitKeyboardHide
        self.shouldRestorePlaybackIfEntryFails = shouldRestorePlaybackIfEntryFails
        self.commitIntent = commitIntent
    }
}

/// UI-free decision engine for the pencil/F2 subtitle-edit command. All values
/// are frame-native; responder, playback, mutation and presentation work stays
/// in the app adapter.
public enum PackagedSubtitleEditModeDecisionPolicy {
    public static func resolve(
        _ input: PackagedSubtitleEditModeInput
    ) -> PackagedSubtitleEditModePlan {
        if input.inputScene.isEditing {
            if input.trigger == .f2 {
                return plan(
                    action: .noOp(reason: .f2PreservesActiveSession),
                    input: input,
                    isEntry: false,
                    commitIntent: .none
                )
            }
            return plan(
                action: .exitTerminally(
                    targetSegmentID: input.activeEditingSegmentID
                        ?? input.selectedSegmentID
                ),
                input: input,
                isEntry: false,
                commitIntent: .commitAndExit
            )
        }

        let playheadSegment = input.segments.first {
            $0.range.startFrame <= input.currentFrame
                && input.currentFrame < $0.range.endFrame
        }
        if let playheadSegment {
            let action: PackagedSubtitleEditModeAction = playheadSegment.isGap
                ? .createFromGap(
                    gapID: playheadSegment.id,
                    range: playheadSegment.range
                )
                : .enterExisting(
                    segmentID: playheadSegment.id,
                    source: .playheadSubtitle
                )
            return plan(action: action, input: input, isEntry: true)
        }

        if let selectedID = input.selectedSegmentID,
           let selected = input.segments.first(where: {
               $0.id == selectedID && !$0.isGap
           }) {
            return plan(
                action: .enterExisting(
                    segmentID: selected.id,
                    source: .selectedSubtitleFallback
                ),
                input: input,
                isEntry: true
            )
        }

        if input.totalFrames > 0,
           input.segments.allSatisfy(\.isGap) {
            let startFrame = min(
                max(0, input.currentFrame),
                max(0, input.totalFrames - 1)
            )
            let duration = max(1, input.emptyProjectTargetDurationFrames)
            let (candidateEndFrame, overflow) = startFrame.addingReportingOverflow(duration)
            let endFrame = min(
                input.totalFrames,
                overflow ? input.totalFrames : candidateEndFrame
            )
            return plan(
                action: .createFirstSubtitle(
                    range: PackagedSubtitleSegmentFrameRange(
                        startFrame: startFrame,
                        endFrame: max(startFrame + 1, endFrame)
                    )
                ),
                input: input,
                isEntry: true
            )
        }

        return plan(
            action: .noOp(reason: .noEditableTarget),
            input: input,
            isEntry: false,
            commitIntent: .none
        )
    }

    private static func plan(
        action: PackagedSubtitleEditModeAction,
        input: PackagedSubtitleEditModeInput,
        isEntry: Bool,
        commitIntent: PackagedSubtitleEditModeCommitIntent = .none
    ) -> PackagedSubtitleEditModePlan {
        PackagedSubtitleEditModePlan(
            action: action,
            requestedSurface: input.requestedSurface,
            shouldPausePlayback: isEntry && input.isPlaying,
            preservesZoom: true,
            recentersSynchronizedSurfaces: isEntry && input.trigger == .f2,
            shouldResumeExplicitKeyboardHide: isEntry,
            shouldRestorePlaybackIfEntryFails: isEntry && input.isPlaying,
            commitIntent: commitIntent
        )
    }
}
