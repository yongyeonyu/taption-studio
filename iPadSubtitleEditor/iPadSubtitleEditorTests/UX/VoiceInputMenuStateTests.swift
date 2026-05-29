import Testing
@testable import iPadSubtitleEditor

struct VoiceInputMenuStateTests {
    @Test func noVideoStateShowsLoadVideoGuidanceAndBlocksCaptureRoutes() {
        let state = VoiceInputMenuState(
            isVideoReady: false,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuLoadVideoDetail)
        #expect(state.shouldShowOpenVideoAction)
        #expect(!state.canMarkStart)
        #expect(!state.canCreateSegment)
        #expect(!state.canStartLiveVAD)
        #expect(state.routes.allSatisfy { $0.availability == .blocked })
    }

    @Test func inGapStateGuidesMarkStartAndKeepsLiveVADReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: true,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuGapReadyDetail)
        #expect(state.canMarkStart)
        #expect(!state.canCreateSegment)
        #expect(state.canStartLiveVAD)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.availability == .next)
        #expect(state.routes.first(where: { $0.kind == .liveVAD })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .script })?.availability == .ready)
    }

    @Test func selectedPlaceholderMakesVoiceInputRouteReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: true,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuSelectedPlaceholderDetail)
        #expect(state.routes.first(where: { $0.kind == .voiceInput })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .voiceInput })?.detail == AppUIStrings.voiceInputRouteSelectedPlaceholderDetail)
    }

    @Test func markedStartWithValidRangeMakesCreateReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: true,
            hasSelectedPlaceholder: false,
            hasMarkedStart: true,
            hasCandidateRange: true,
            overlapsExistingSubtitle: false
        )

        #expect(state.canCreateSegment)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.detail == AppUIStrings.voiceSegmentCreatePlaceholderDetail)
        #expect(state.accessibilityValue == "segment_ready")
    }

    @Test func scriptRouteMatchesVideoAvailability() {
        let blocked = VoiceInputMenuState(
            isVideoReady: false,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )
        let ready = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(blocked.routes.first(where: { $0.kind == .script })?.availability == .blocked)
        #expect(blocked.routes.first(where: { $0.kind == .script })?.detail == AppUIStrings.voiceScriptRouteNeedsVideoDetail)
        #expect(ready.routes.first(where: { $0.kind == .script })?.availability == .ready)
        #expect(ready.routes.first(where: { $0.kind == .script })?.detail == AppUIStrings.voiceScriptRouteReadyDetail)
    }
}
