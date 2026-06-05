import Foundation
import Testing
@testable import Taption

@MainActor
private final class VoiceInputSessionActionRouterProbe: VoiceInputSessionActionRouting {
    var surfaceMode: ProductSurfaceMode = .release
    var createdTemporarySegmentArgs: (Int, Int)?
    var shouldCreateTemporarySegment = true
    var presentedSpeechSessionSegmentID: UUID?
    var didPresentLiveVADSession = false
    var didStartSpeechSession = false
    var didStopSpeechSession = false
    var didConfirmSpeechSession = false
    var didCancelSpeechSession = false
    var didStartLiveVADSession = false
    var didStopLiveVADSession = false
    var didCancelLiveVADSession = false
    var didStartVoiceScriptAuthoring = false
    var didStopVoiceScriptAuthoring = false
    var selectedVoiceScriptDirection: Int?
    var selectedSubtitleDirection: Int?
    var didRestartVoiceScriptRecording = false
    var didToggleVoiceScriptRecording = false

    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool {
        createdTemporarySegmentArgs = (startFrame, endFrame)
        return shouldCreateTemporarySegment
    }

    func presentVoiceInputSpeechSession(for segmentID: UUID) {
        presentedSpeechSessionSegmentID = segmentID
    }

    func presentVoiceInputLiveVADSession() {
        didPresentLiveVADSession = true
    }

    func startVoiceInputSpeechSession() {
        didStartSpeechSession = true
    }

    func stopVoiceInputSpeechSession() {
        didStopSpeechSession = true
    }

    func confirmVoiceInputSpeechSession() {
        didConfirmSpeechSession = true
    }

    func cancelVoiceInputSpeechSession() {
        didCancelSpeechSession = true
    }

    func startVoiceInputLiveVADSession() {
        didStartLiveVADSession = true
    }

    func stopVoiceInputLiveVADSession() {
        didStopLiveVADSession = true
    }

    func cancelVoiceInputLiveVADSession() {
        didCancelLiveVADSession = true
    }

    func startVoiceScriptAuthoring() {
        didStartVoiceScriptAuthoring = true
    }

    func stopVoiceScriptAuthoring() {
        didStopVoiceScriptAuthoring = true
    }

    func selectAdjacentVoiceScriptSegment(direction: Int) {
        selectedVoiceScriptDirection = direction
    }

    func selectAdjacentSubtitleSegment(direction: Int) {
        selectedSubtitleDirection = direction
    }

    func restartVoiceScriptRecordingFromSpecialArea() {
        didRestartVoiceScriptRecording = true
    }

    func toggleVoiceScriptRecordingFromSpecialArea() {
        didToggleVoiceScriptRecording = true
    }
}

@MainActor
struct VoiceInputSessionActionsTests {
    @Test func forwardsSpeechAndLiveVADActionsToRouter() {
        let router = VoiceInputSessionActionRouterProbe()
        let actions = VoiceInputSessionActions.make(router: router)
        let segmentID = UUID()

        let created = actions.onCreateTemporaryVoiceInputSegment(10, 20)
        actions.onPresentVoiceInputSpeechSession(segmentID)
        actions.onPresentVoiceInputLiveVADSession()
        actions.onStartVoiceInputSpeechSession()
        actions.onStopVoiceInputSpeechSession()
        actions.onConfirmVoiceInputSpeechSession()
        actions.onCancelVoiceInputSpeechSession()
        actions.onStartVoiceInputLiveVADSession()
        actions.onStopVoiceInputLiveVADSession()
        actions.onCancelVoiceInputLiveVADSession()

        #expect(created)
        #expect(router.createdTemporarySegmentArgs?.0 == 10)
        #expect(router.createdTemporarySegmentArgs?.1 == 20)
        #expect(router.presentedSpeechSessionSegmentID == segmentID)
        #expect(router.didPresentLiveVADSession)
        #expect(router.didStartSpeechSession)
        #expect(router.didStopSpeechSession)
        #expect(router.didConfirmSpeechSession)
        #expect(router.didCancelSpeechSession)
        #expect(router.didStartLiveVADSession)
        #expect(router.didStopLiveVADSession)
        #expect(router.didCancelLiveVADSession)
    }

    @Test func voiceScriptNavigationUsesVoiceScriptTargetsInBetaMode() {
        let router = VoiceInputSessionActionRouterProbe()
        router.surfaceMode = .beta
        let actions = VoiceInputSessionActions.make(router: router)

        actions.onSelectPreviousVoiceScriptSegment()
        actions.onSelectNextVoiceScriptSegment()

        #expect(router.selectedVoiceScriptDirection == 1)
        #expect(router.selectedSubtitleDirection == nil)
    }

    @Test func voiceScriptNavigationFallsBackToSubtitleTargetsOutsideBetaMode() {
        let router = VoiceInputSessionActionRouterProbe()
        router.surfaceMode = .release
        let actions = VoiceInputSessionActions.make(router: router)

        actions.onSelectPreviousVoiceScriptSegment()
        #expect(router.selectedSubtitleDirection == -1)
        #expect(router.selectedVoiceScriptDirection == nil)

        actions.onSelectNextVoiceScriptSegment()
        #expect(router.selectedSubtitleDirection == 1)
    }

    @Test func forwardsVoiceScriptRecordingActionsToRouter() {
        let router = VoiceInputSessionActionRouterProbe()
        let actions = VoiceInputSessionActions.make(router: router)

        actions.onStartVoiceScriptAuthoring()
        actions.onStopVoiceScriptAuthoring()
        actions.onRestartVoiceScriptRecording()
        actions.onToggleVoiceScriptRecording()

        #expect(router.didStartVoiceScriptAuthoring)
        #expect(router.didStopVoiceScriptAuthoring)
        #expect(router.didRestartVoiceScriptRecording)
        #expect(router.didToggleVoiceScriptRecording)
    }
}
