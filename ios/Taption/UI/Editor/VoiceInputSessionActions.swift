import Foundation

@MainActor
protocol VoiceInputSessionActionRouting: AnyObject {
    var surfaceMode: ProductSurfaceMode { get }
    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool
    func presentVoiceInputSpeechSession(for segmentID: UUID)
    func presentVoiceInputLiveVADSession()
    func startVoiceInputSpeechSession()
    func stopVoiceInputSpeechSession()
    func confirmVoiceInputSpeechSession()
    func cancelVoiceInputSpeechSession()
    func startVoiceInputLiveVADSession()
    func stopVoiceInputLiveVADSession()
    func cancelVoiceInputLiveVADSession()
    func startVoiceScriptAuthoring()
    func stopVoiceScriptAuthoring()
    func selectAdjacentVoiceScriptSegment(direction: Int)
    func selectAdjacentSubtitleSegment(direction: Int)
    func restartVoiceScriptRecordingFromSpecialArea()
    func toggleVoiceScriptRecordingFromSpecialArea()
}

struct VoiceInputSessionActions {
    let onCreateTemporaryVoiceInputSegment: (Int, Int) -> Bool
    let onPresentVoiceInputSpeechSession: (UUID) -> Void
    let onPresentVoiceInputLiveVADSession: () -> Void
    let onStartVoiceInputSpeechSession: () -> Void
    let onStopVoiceInputSpeechSession: () -> Void
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onCancelVoiceInputSpeechSession: () -> Void
    let onStartVoiceInputLiveVADSession: () -> Void
    let onStopVoiceInputLiveVADSession: () -> Void
    let onCancelVoiceInputLiveVADSession: () -> Void
    let onStartVoiceScriptAuthoring: () -> Void
    let onStopVoiceScriptAuthoring: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void

    @MainActor
    static func make(router: VoiceInputSessionActionRouting) -> Self {
        Self(
            onCreateTemporaryVoiceInputSegment: { startFrame, endFrame in
                router.createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            },
            onPresentVoiceInputSpeechSession: { segmentID in
                router.presentVoiceInputSpeechSession(for: segmentID)
            },
            onPresentVoiceInputLiveVADSession: {
                router.presentVoiceInputLiveVADSession()
            },
            onStartVoiceInputSpeechSession: {
                router.startVoiceInputSpeechSession()
            },
            onStopVoiceInputSpeechSession: {
                router.stopVoiceInputSpeechSession()
            },
            onConfirmVoiceInputSpeechSession: {
                router.confirmVoiceInputSpeechSession()
            },
            onCancelVoiceInputSpeechSession: {
                router.cancelVoiceInputSpeechSession()
            },
            onStartVoiceInputLiveVADSession: {
                router.startVoiceInputLiveVADSession()
            },
            onStopVoiceInputLiveVADSession: {
                router.stopVoiceInputLiveVADSession()
            },
            onCancelVoiceInputLiveVADSession: {
                router.cancelVoiceInputLiveVADSession()
            },
            onStartVoiceScriptAuthoring: {
                router.startVoiceScriptAuthoring()
            },
            onStopVoiceScriptAuthoring: {
                router.stopVoiceScriptAuthoring()
            },
            onSelectPreviousVoiceScriptSegment: {
                if router.surfaceMode == .beta {
                    router.selectAdjacentVoiceScriptSegment(direction: -1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: -1)
                }
            },
            onSelectNextVoiceScriptSegment: {
                if router.surfaceMode == .beta {
                    router.selectAdjacentVoiceScriptSegment(direction: 1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: 1)
                }
            },
            onRestartVoiceScriptRecording: {
                router.restartVoiceScriptRecordingFromSpecialArea()
            },
            onToggleVoiceScriptRecording: {
                router.toggleVoiceScriptRecordingFromSpecialArea()
            }
        )
    }
}

@MainActor
extension ContentViewModel: VoiceInputSessionActionRouting {
    func startVoiceScriptAuthoring() {
        self.startVoiceScriptAuthoring(preferredSegmentID: nil)
    }
}
