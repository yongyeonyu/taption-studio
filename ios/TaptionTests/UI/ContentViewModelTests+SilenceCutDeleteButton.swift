import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// The 컷 분석 tab's 「무음 컷 삭제 시작」 button.
///
/// Two things are worth testing here, and one deliberately is not. The
/// button's own behaviour is testable directly: a press deletes even though
/// 무음 컷 분할 is off, and it refuses without media instead of half-doing the
/// job. The routing decision — "reuse the VAD result that is already here, or
/// run one first" — is testable as a pure function, which is why it was pulled
/// out into `SilenceCutDeleteRoutingPolicy`.
///
/// What is not re-tested is the VAD run itself. The handoff this button uses
/// is the combined Auto Caption run's VAD stage (deferred start, then a
/// request-qualified terminal wait), which that run's tests already cover;
/// running a real detector over a silent fixture here would only prove the
/// fixture is silent, and would put an unbounded wait inside the suite.
@MainActor
extension ContentViewModelTests {

    // MARK: - Routing

    @Test func deleteRoutingReusesOnlyAMatchingVADResult() {
        let requestID = UUID()
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .loaded(requestID: requestID, rangeCount: 3, detectorLabel: "fixture"),
            speechRangeCount: 3
        ) == .applyNow)
        // A result whose range count no longer matches the ranges the app is
        // holding is stale. Deleting from it would cut the timeline at
        // boundaries that describe a previous media or a previous VAD pass.
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .loaded(requestID: requestID, rangeCount: 3, detectorLabel: "fixture"),
            speechRangeCount: 2
        ) == .runVADFirst)
        // Zero ranges is a completed "no speech found", not a usable result:
        // the apply refuses on `count > 0`, so routing must ask for a run.
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .loaded(requestID: requestID, rangeCount: 0, detectorLabel: "fixture"),
            speechRangeCount: 0
        ) == .runVADFirst)
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .idle, speechRangeCount: 0
        ) == .runVADFirst)
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .loading(requestID: requestID, progress: 0.4),
            speechRangeCount: 0
        ) == .runVADFirst)
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .empty(requestID: requestID, detectorLabel: "fixture"),
            speechRangeCount: 0
        ) == .runVADFirst)
        #expect(SilenceCutDeleteRoutingPolicy.step(
            loadState: .cancelled(requestID: requestID),
            speechRangeCount: 0
        ) == .runVADFirst)
    }

    // MARK: - Behaviour

    @Test func deleteButtonTurnsSplitOnAndDeletesWithAnExistingVADResult() async throws {
        let url = temporaryNLEVideoURL(filename: "silence-delete-existing-vad.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 60)
        // The press persists 무음 컷 분할 = on, which is the point of it, so the
        // model gets a throwaway defaults domain instead of polluting the
        // shared one that every other test in this suite reads from.
        let suiteName = "silence-cut-delete-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = ContentViewModel(
            previewMode: false,
            autoCaptionPreferenceDefaults: defaults
        )
        model.selectedVideoURL = url
        model.videoState = VideoPresentationState(
            currentTime: 1.5, duration: 2, currentFrame: 45,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "silence-delete-source", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0,
            sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.5, end: 1.5)]
        model.waveformSpeechRegionLoadState = .loaded(
            requestID: UUID(), rangeCount: 1, detectorLabel: "fixture"
        )
        // Both silence-cut switches are off. The automatic post-VAD step has to
        // respect that, but a press on the delete button *is* the request, so
        // it must not be refused by the same gate.
        model.silenceCutSplitEnabled = false
        model.silenceCutAutoDeleteEnabled = false
        model.silenceCutMinimumSeconds = 0.3
        model.silenceCutSpeechGuardSeconds = 0.1
        let undoCount = model.subtitleEditHistory.undoCount

        let outcome = await model.runSilenceCutDeleteFromCutAnalysis()

        #expect(outcome == .applied(removedFrameCount: 24))
        // The switch is left on afterwards, so the tab describes the timeline
        // the press just produced.
        #expect(model.silenceCutSplitEnabled)
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [36])
        #expect(model.nleTimelineClips[0].sourceStartFrame == 12)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 48)
        #expect(model.videoState.totalFrames == 36)
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)
        #expect(model.silenceCutDeleteInProgress == false)
        model.exitEditorSession()
    }

    @Test func deleteButtonReportsNothingToDeleteWithoutEditingTheTimeline() async throws {
        let url = temporaryNLEVideoURL(filename: "silence-delete-nothing-qualifies.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 60)
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = url
        model.videoState = VideoPresentationState(
            currentTime: 1, duration: 2, currentFrame: 30,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "silence-delete-nothing", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0,
            sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        // Speech across the whole clip: no silence qualifies at any threshold.
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0, end: 2)]
        model.waveformSpeechRegionLoadState = .loaded(
            requestID: UUID(), rangeCount: 1, detectorLabel: "fixture"
        )
        model.silenceCutSplitEnabled = true
        model.silenceCutAutoDeleteEnabled = true
        model.silenceCutMinimumSeconds = 0.3
        model.silenceCutSpeechGuardSeconds = 0.1
        let undoCount = model.subtitleEditHistory.undoCount

        let outcome = await model.runSilenceCutDeleteFromCutAnalysis()

        // A press that changes nothing must say so. Reporting `.applied` here
        // would make it indistinguishable from a press that worked.
        #expect(outcome == .nothingToDelete)
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [60])
        #expect(model.videoState.totalFrames == 60)
        #expect(model.subtitleEditHistory.undoCount == undoCount)
        #expect(model.statusMessage == AppUIStrings.silenceCutDeleteNoSilenceMessage)
        model.exitEditorSession()
    }

    @Test func deleteButtonRefusesWithoutMediaAndLeavesTheSettingsAlone() async {
        let model = ContentViewModel(previewMode: false)
        model.waveformSpeechRanges = []
        model.waveformSpeechRegionLoadState = .idle
        model.silenceCutSplitEnabled = false
        model.silenceCutAutoDeleteEnabled = false
        let undoCount = model.subtitleEditHistory.undoCount

        let outcome = await model.runSilenceCutDeleteFromCutAnalysis()

        #expect(outcome == .refused)
        // The media check runs before anything is switched on, so a press with
        // nothing loaded does not leave the tab's settings changed behind it.
        #expect(model.silenceCutSplitEnabled == false)
        #expect(model.silenceCutAutoDeleteEnabled == false)
        #expect(model.nleTimelineClips.isEmpty)
        #expect(model.subtitleEditHistory.undoCount == undoCount)
        #expect(model.silenceCutDeleteInProgress == false)
        #expect(model.statusMessage == AppUIStrings.waveformVADNeedsVideoMessage)
    }

    // MARK: - Placement

    /// The button has to sit *under* the 무음 컷 분할 switch, because that is
    /// where a user looks for "do it now" after reading what the switch does.
    /// The switch must not gate it either: pressing it is the request that
    /// turns the switch on, so wiring it to `isEnabled: silenceCutSplitEnabled`
    /// would make the button dead exactly when it is most useful.
    @Test func deleteButtonSitsUnderTheSplitSwitchAndIgnoresItsGate() throws {
        let source = try sourceText("Taption/UI/Release/WaveformVADRunPopupView.swift")
        let splitDescription = try #require(source.range(
            of: "accessibilityID: \"text.auto_caption_menu.description.silence_cut_split\""
        ))
        let deleteButton = try #require(source.range(
            of: "\"button.waveform_vad_run.silence_cut_delete\""
        ))
        let autoDeleteDescription = try #require(source.range(
            of: "accessibilityID: \"text.auto_caption_menu.description.silence_cut_delete\""
        ))
        #expect(splitDescription.lowerBound < deleteButton.lowerBound)
        #expect(deleteButton.lowerBound < autoDeleteDescription.lowerBound)

        let gate = try #require(source.range(of: "private var canStartSilenceCutDelete"))
        let gateBody = source[gate.lowerBound...].prefix(320)
        #expect(!gateBody.contains("silenceCutSplitEnabled"))
        // It also must not be gated on a VAD result: the press runs VAD when
        // there is none.
        #expect(!gateBody.contains("case .loaded"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }
}
