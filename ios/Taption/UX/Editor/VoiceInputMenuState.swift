import Foundation

struct VoiceInputMenuState: Equatable, Sendable {
    enum RouteAvailability: String, Equatable, Sendable {
        case ready = "Ready"
        case next = "Next"
        case blocked = "Blocked"
    }

    struct Route: Identifiable, Equatable, Sendable {
        enum Kind: String, Equatable, Sendable {
            case voiceInput
            case script
            case voiceSegment
            case liveVAD
        }

        let kind: Kind
        let title: String
        let detail: String
        let availability: RouteAvailability

        var id: Kind { kind }
    }

    let isVideoReady: Bool
    let isPlayheadInGap: Bool
    let hasSelectedPlaceholder: Bool
    let hasMarkedStart: Bool
    let hasCandidateRange: Bool
    let overlapsExistingSubtitle: Bool

    var helperText: String {
        if !isVideoReady {
            return AppUIStrings.voiceMenuLoadVideoDetail
        }
        if hasSelectedPlaceholder {
            return AppUIStrings.voiceMenuSelectedPlaceholderDetail
        }
        if overlapsExistingSubtitle {
            return AppUIStrings.voiceSegmentOverlapDetail
        }
        if hasMarkedStart && !hasCandidateRange {
            return AppUIStrings.voiceSegmentMinimumSpanDetail
        }
        if hasMarkedStart {
            return AppUIStrings.voiceSegmentCreatePlaceholderDetail
        }
        if isPlayheadInGap {
            return AppUIStrings.voiceMenuGapReadyDetail
        }
        return AppUIStrings.voiceMenuMovePlayheadIntoGapDetail
    }

    var shouldShowOpenVideoAction: Bool {
        !isVideoReady
    }

    var canMarkStart: Bool {
        isVideoReady && isPlayheadInGap && !hasMarkedStart
    }

    var canCreateSegment: Bool {
        isVideoReady && hasMarkedStart && hasCandidateRange && !overlapsExistingSubtitle
    }

    var canStartLiveVAD: Bool {
        isVideoReady
    }

    var routes: [Route] {
        [
            Route(
                kind: .voiceInput,
                title: AppUIStrings.voiceInputSpeechPanelTitle,
                detail: voiceInputRouteDetail,
                availability: voiceInputRouteAvailability
            ),
            Route(
                kind: .script,
                title: AppUIStrings.voiceScriptRouteTitle,
                detail: scriptRouteDetail,
                availability: scriptRouteAvailability
            ),
            Route(
                kind: .voiceSegment,
                title: AppUIStrings.voiceSegmentRouteTitle,
                detail: voiceSegmentRouteDetail,
                availability: voiceSegmentRouteAvailability
            ),
            Route(
                kind: .liveVAD,
                title: AppUIStrings.voiceInputLiveVADQuickStartTitle,
                detail: liveVADRouteDetail,
                availability: liveVADRouteAvailability
            )
        ]
    }

    var accessibilityValue: String {
        if !isVideoReady {
            return "needs_video"
        }
        if hasSelectedPlaceholder {
            return "placeholder_selected"
        }
        if canCreateSegment {
            return "segment_ready"
        }
        if hasMarkedStart {
            return "start_marked"
        }
        if isPlayheadInGap {
            return "gap_ready"
        }
        return "move_into_gap"
    }

    private var voiceInputRouteAvailability: RouteAvailability {
        if hasSelectedPlaceholder {
            return .ready
        }
        if !isVideoReady {
            return .blocked
        }
        return .next
    }

    private var voiceInputRouteDetail: String {
        if hasSelectedPlaceholder {
            return AppUIStrings.voiceInputRouteSelectedPlaceholderDetail
        }
        if !isVideoReady {
            return AppUIStrings.voiceInputRouteNeedsVideoDetail
        }
        return AppUIStrings.voiceInputRouteCreatePlaceholderDetail
    }

    private var voiceSegmentRouteAvailability: RouteAvailability {
        if !isVideoReady {
            return .blocked
        }
        if canCreateSegment {
            return .ready
        }
        return .next
    }

    private var voiceSegmentRouteDetail: String {
        if !isVideoReady {
            return AppUIStrings.voiceSegmentRouteNeedsVideoDetail
        }
        if overlapsExistingSubtitle {
            return AppUIStrings.voiceSegmentOverlapDetail
        }
        if hasMarkedStart && !hasCandidateRange {
            return AppUIStrings.voiceSegmentMinimumSpanDetail
        }
        if hasMarkedStart {
            return AppUIStrings.voiceSegmentCreatePlaceholderDetail
        }
        if isPlayheadInGap {
            return AppUIStrings.voiceSegmentReadyDetail
        }
        return AppUIStrings.voiceSegmentMoveIntoGapDetail
    }

    private var scriptRouteAvailability: RouteAvailability {
        isVideoReady ? .ready : .blocked
    }

    private var scriptRouteDetail: String {
        isVideoReady
            ? AppUIStrings.voiceScriptRouteReadyDetail
            : AppUIStrings.voiceScriptRouteNeedsVideoDetail
    }

    private var liveVADRouteAvailability: RouteAvailability {
        isVideoReady ? .ready : .blocked
    }

    private var liveVADRouteDetail: String {
        isVideoReady
            ? AppUIStrings.voiceInputLiveVADReadyDetail
            : AppUIStrings.voiceInputLiveVADNeedsVideoDetail
    }
}

struct VoiceInputPresentationState: Equatable, Sendable {
    let selectedPendingPlaceholderID: UUID?
    let isBoundaryPanelVisible: Bool
    let directTargetSegmentID: UUID?
    let shouldPresentForcedBoundaryPanel: Bool
    let forcedSpeechTargetID: UUID?
    let shouldPresentForcedLiveVADPanel: Bool
}

struct VoiceInputMenuContext: Equatable, Sendable {
    let menuState: VoiceInputMenuState
    let presentationState: VoiceInputPresentationState
    let overlapsExistingSubtitle: Bool
}

struct VoiceInputMenuContextResolver {
    static func selectedPendingPlaceholderID(
        selectedSubtitleID: UUID?,
        subtitles: [SubtitleSegment]
    ) -> UUID? {
        subtitles.first {
            $0.id == selectedSubtitleID && VoiceInputPlaceholderPolicy.isPendingPlaceholder($0)
        }?.id
    }

    static func isPlayheadInGap(
        currentFrame: Int,
        fps: Double,
        subtitles: [SubtitleSegment]
    ) -> Bool {
        subtitles.contains { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return currentFrame >= range.lowerBound && currentFrame <= range.upperBound
        }
    }

    static func overlapsExistingSubtitle(
        candidateRange: ClosedRange<Int>?,
        fps: Double,
        subtitles: [SubtitleSegment]
    ) -> Bool {
        guard let candidateRange else { return false }
        return subtitles.contains { segment in
            guard !segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return candidateRange.lowerBound < range.upperBound
                && candidateRange.upperBound > range.lowerBound
        }
    }

    static func resolveState(
        isVideoLoaded: Bool,
        totalFrames: Int,
        selectedSubtitleID: UUID?,
        subtitles: [SubtitleSegment],
        draftState: VoiceInputBoundaryDraftState
    ) -> VoiceInputMenuState {
        let selectedPlaceholderID = selectedPendingPlaceholderID(
            selectedSubtitleID: selectedSubtitleID,
            subtitles: subtitles
        )
        let playheadInGap = isPlayheadInGap(
            currentFrame: draftState.currentFrame,
            fps: draftState.fps,
            subtitles: subtitles
        )
        let overlapsExistingSubtitle = overlapsExistingSubtitle(
            candidateRange: draftState.candidateRange,
            fps: draftState.fps,
            subtitles: subtitles
        )
        return VoiceInputMenuState(
            isVideoReady: isVideoLoaded && totalFrames > 0,
            isPlayheadInGap: playheadInGap,
            hasSelectedPlaceholder: selectedPlaceholderID != nil,
            hasMarkedStart: draftState.hasMarkedStart,
            hasCandidateRange: draftState.candidateRange != nil,
            overlapsExistingSubtitle: overlapsExistingSubtitle
        )
    }

    static func directTargetSegmentID(
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        subtitles: [SubtitleSegment]
    ) -> UUID? {
        if let selectedSubtitleID,
           subtitles.contains(where: { $0.id == selectedSubtitleID && !$0.isGap }) {
            return selectedSubtitleID
        }
        if let activeSubtitleID,
           subtitles.contains(where: { $0.id == activeSubtitleID && !$0.isGap }) {
            return activeSubtitleID
        }
        return subtitles.first(where: { !$0.isGap })?.id
    }

    static func isBoundaryPanelVisible(
        isVoiceInputPanelPresented: Bool,
        startFrame: Int?
    ) -> Bool {
        isVoiceInputPanelPresented || startFrame != nil
    }

    static func shouldPresentForcedBoundaryPanel(
        forceVoiceInputPanel: Bool,
        didRequestForcedVoiceInputPanel: Bool
    ) -> Bool {
        forceVoiceInputPanel && !didRequestForcedVoiceInputPanel
    }

    static func forcedSpeechTargetID(
        forceVoiceInputSpeechPanel: Bool,
        didRequestForcedVoiceInputSpeechPanel: Bool,
        hasActiveSpeechSession: Bool,
        selectedPendingPlaceholderID: UUID?
    ) -> UUID? {
        guard forceVoiceInputSpeechPanel,
              !didRequestForcedVoiceInputSpeechPanel,
              !hasActiveSpeechSession else {
            return nil
        }
        return selectedPendingPlaceholderID
    }

    static func shouldPresentForcedLiveVADPanel(
        forceVoiceInputLiveVADPanel: Bool,
        didRequestForcedVoiceInputLiveVADPanel: Bool,
        hasActiveLiveVADSession: Bool,
        isVideoLoaded: Bool,
        totalFrames: Int
    ) -> Bool {
        forceVoiceInputLiveVADPanel
            && !didRequestForcedVoiceInputLiveVADPanel
            && !hasActiveLiveVADSession
            && isVideoLoaded
            && totalFrames > 0
    }

    static func resolvePresentationState(
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        subtitles: [SubtitleSegment],
        isVoiceInputPanelPresented: Bool,
        startFrame: Int?,
        forceVoiceInputPanel: Bool,
        didRequestForcedVoiceInputPanel: Bool,
        forceVoiceInputSpeechPanel: Bool,
        didRequestForcedVoiceInputSpeechPanel: Bool,
        hasActiveSpeechSession: Bool,
        forceVoiceInputLiveVADPanel: Bool,
        didRequestForcedVoiceInputLiveVADPanel: Bool,
        hasActiveLiveVADSession: Bool,
        isVideoLoaded: Bool,
        totalFrames: Int
    ) -> VoiceInputPresentationState {
        let selectedPendingPlaceholderID = selectedPendingPlaceholderID(
            selectedSubtitleID: selectedSubtitleID,
            subtitles: subtitles
        )
        return VoiceInputPresentationState(
            selectedPendingPlaceholderID: selectedPendingPlaceholderID,
            isBoundaryPanelVisible: isBoundaryPanelVisible(
                isVoiceInputPanelPresented: isVoiceInputPanelPresented,
                startFrame: startFrame
            ),
            directTargetSegmentID: directTargetSegmentID(
                selectedSubtitleID: selectedSubtitleID,
                activeSubtitleID: activeSubtitleID,
                subtitles: subtitles
            ),
            shouldPresentForcedBoundaryPanel: shouldPresentForcedBoundaryPanel(
                forceVoiceInputPanel: forceVoiceInputPanel,
                didRequestForcedVoiceInputPanel: didRequestForcedVoiceInputPanel
            ),
            forcedSpeechTargetID: forcedSpeechTargetID(
                forceVoiceInputSpeechPanel: forceVoiceInputSpeechPanel,
                didRequestForcedVoiceInputSpeechPanel: didRequestForcedVoiceInputSpeechPanel,
                hasActiveSpeechSession: hasActiveSpeechSession,
                selectedPendingPlaceholderID: selectedPendingPlaceholderID
            ),
            shouldPresentForcedLiveVADPanel: shouldPresentForcedLiveVADPanel(
                forceVoiceInputLiveVADPanel: forceVoiceInputLiveVADPanel,
                didRequestForcedVoiceInputLiveVADPanel: didRequestForcedVoiceInputLiveVADPanel,
                hasActiveLiveVADSession: hasActiveLiveVADSession,
                isVideoLoaded: isVideoLoaded,
                totalFrames: totalFrames
            )
        )
    }

    static func resolveContext(
        isVideoLoaded: Bool,
        totalFrames: Int,
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        subtitles: [SubtitleSegment],
        draftState: VoiceInputBoundaryDraftState,
        isVoiceInputPanelPresented: Bool,
        forceVoiceInputPanel: Bool,
        didRequestForcedVoiceInputPanel: Bool,
        forceVoiceInputSpeechPanel: Bool,
        didRequestForcedVoiceInputSpeechPanel: Bool,
        hasActiveSpeechSession: Bool,
        forceVoiceInputLiveVADPanel: Bool,
        didRequestForcedVoiceInputLiveVADPanel: Bool,
        hasActiveLiveVADSession: Bool
    ) -> VoiceInputMenuContext {
        let selectedPendingPlaceholderID = selectedPendingPlaceholderID(
            selectedSubtitleID: selectedSubtitleID,
            subtitles: subtitles
        )
        let playheadInGap = isPlayheadInGap(
            currentFrame: draftState.currentFrame,
            fps: draftState.fps,
            subtitles: subtitles
        )
        let overlapsExistingSubtitle = overlapsExistingSubtitle(
            candidateRange: draftState.candidateRange,
            fps: draftState.fps,
            subtitles: subtitles
        )
        let menuState = VoiceInputMenuState(
            isVideoReady: isVideoLoaded && totalFrames > 0,
            isPlayheadInGap: playheadInGap,
            hasSelectedPlaceholder: selectedPendingPlaceholderID != nil,
            hasMarkedStart: draftState.hasMarkedStart,
            hasCandidateRange: draftState.candidateRange != nil,
            overlapsExistingSubtitle: overlapsExistingSubtitle
        )
        let presentationState = VoiceInputPresentationState(
            selectedPendingPlaceholderID: selectedPendingPlaceholderID,
            isBoundaryPanelVisible: isBoundaryPanelVisible(
                isVoiceInputPanelPresented: isVoiceInputPanelPresented,
                startFrame: draftState.startFrame
            ),
            directTargetSegmentID: directTargetSegmentID(
                selectedSubtitleID: selectedSubtitleID,
                activeSubtitleID: activeSubtitleID,
                subtitles: subtitles
            ),
            shouldPresentForcedBoundaryPanel: shouldPresentForcedBoundaryPanel(
                forceVoiceInputPanel: forceVoiceInputPanel,
                didRequestForcedVoiceInputPanel: didRequestForcedVoiceInputPanel
            ),
            forcedSpeechTargetID: forcedSpeechTargetID(
                forceVoiceInputSpeechPanel: forceVoiceInputSpeechPanel,
                didRequestForcedVoiceInputSpeechPanel: didRequestForcedVoiceInputSpeechPanel,
                hasActiveSpeechSession: hasActiveSpeechSession,
                selectedPendingPlaceholderID: selectedPendingPlaceholderID
            ),
            shouldPresentForcedLiveVADPanel: shouldPresentForcedLiveVADPanel(
                forceVoiceInputLiveVADPanel: forceVoiceInputLiveVADPanel,
                didRequestForcedVoiceInputLiveVADPanel: didRequestForcedVoiceInputLiveVADPanel,
                hasActiveLiveVADSession: hasActiveLiveVADSession,
                isVideoLoaded: isVideoLoaded,
                totalFrames: totalFrames
            )
        )
        return VoiceInputMenuContext(
            menuState: menuState,
            presentationState: presentationState,
            overlapsExistingSubtitle: overlapsExistingSubtitle
        )
    }
}
