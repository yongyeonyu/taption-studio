import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// TRN015D: every projected transition reaches the FCPXML, either as its
/// justified Final Cut Pro transition or as a counted Cross Dissolve
/// substitute. Final Cut Pro acceptance itself is not proven here.
struct FinalCutProjectTransitionExportTests {
    private let video = FinalCutProjectExportVideo(
        displayName: "transition",
        duration: 30,
        fps: 30,
        width: 1920,
        height: 1080
    )

    private func clips(_ count: Int) -> [FinalCutProjectExportClip] {
        (0..<count).map { index in
            FinalCutProjectExportClip(
                stableClipID: "clip-\(index)",
                fileURL: URL(fileURLWithPath: "/m/\(index).mov"),
                displayName: "C\(index)",
                timelineStart: Double(index) * 10,
                sourceStart: 0,
                duration: 10
            )
        }
    }

    private func transition(
        _ kind: NLEClipTransition.Kind,
        _ left: Int,
        audio: NLEClipTransition.AudioMode = .equalPower
    ) -> NLEClipTransition {
        NLEClipTransition(
            leftClipID: "clip-\(left)",
            rightClipID: "clip-\(left + 1)",
            kind: kind,
            audioMode: audio,
            durationFrames: 15
        )
    }

    private func xml(
        _ transitions: [NLEClipTransition],
        clipCount: Int
    ) throws -> String {
        try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "Cap")],
            srtSidecarURL: URL(fileURLWithPath: "/m/t.srt"),
            clips: clips(clipCount),
            clipTransitions: transitions
        )
    }

    private func occurrences(_ needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    @Test func everyKnownEffectWritesExactlyOneTransitionElement() throws {
        for kind in NLEClipTransition.Kind.allCases {
            let output = try xml([transition(kind, 0)], clipCount: 2)
            #expect(occurrences("<transition ", in: output) == 1, "\(kind.rawValue)")
            #expect(output.contains(#"offset="19/2s" duration="1/2s">"#), "\(kind.rawValue)")
            #expect(output.contains(#"<filter-audio ref="#), "\(kind.rawValue)")
        }
    }

    @Test func mappedEffectsUseObservedFinalCutResources() throws {
        let expected: [(NLEClipTransition.Kind, String, String)] = [
            (.dissolve, "Cross Dissolve", "FxPlug:4731E73A-8DAC-4113-9A30-AE85B1761265"),
            (.push, "Push", ".../Transitions.localized/Movements.localized/Push.localized/Push.motr"),
            (.slide, "Slide", "FxPlug:6AAB0D54-FCD8-4EBD-A62D-D352A5ED1648"),
            (.blurDissolve, "Gaussian", ".../Transitions.localized/Blurs.localized/Gaussian.localized/Gaussian.motr")
        ]
        for (kind, name, uid) in expected {
            let output = try xml([transition(kind, 0)], clipCount: 2)
            #expect(output.contains(#"<effect id="r4" name="\#(name)" uid="\#(uid)"/>"#))
            #expect(output.contains(#"<transition name="\#(name)" offset="19/2s""#))
            #expect(!output.contains(FinalCutProjectExport.transitionSubstitutionMarker))
            #expect(FinalCutProjectExport.transitionSubstitutionCount(inFCPXMLHead: output) == 0)
        }
        let dissolve = try xml([transition(.dissolve, 0)], clipCount: 2)
        #expect(dissolve.contains(#"<effect id="r5" name="Audio Crossfade" uid="FFAudioTransition"/>"#))
    }

    @Test func unmappedEffectsExportAsCountedCrossDissolveSubstitutes() throws {
        let unmapped: [NLEClipTransition.Kind] = [
            .dipToColor, .linearWipe, .crossZoom, .lumaFade, .circleIris,
            .reveal, .splitWipe, .boxIris, .diagonalWipe
        ]
        for kind in unmapped {
            let output = try xml([transition(kind, 0)], clipCount: 2)
            #expect(output.contains(#"<transition name="Cross Dissolve" offset="19/2s" duration="1/2s">"#), "\(kind.rawValue)")
            #expect(FinalCutProjectExport.transitionSubstitutionCount(inFCPXMLHead: output) == 1, "\(kind.rawValue)")
            #expect(output.contains("(\(kind.rawValue))"))
        }
    }

    @Test func substitutesShareOneCrossDissolveResourceAndAreCountedPerTransition() throws {
        let transitions = [
            transition(.circleIris, 0),
            transition(.dissolve, 1),
            transition(.circleIris, 2),
            transition(.push, 3)
        ]
        let output = try xml(transitions, clipCount: 5)
        #expect(occurrences("<transition ", in: output) == 4)
        #expect(occurrences(#"name="Cross Dissolve" uid="#, in: output) == 1)
        #expect(occurrences(#"name="Push" uid="#, in: output) == 1)
        #expect(FinalCutProjectExport.transitionSubstitutionCount(inFCPXMLHead: output) == 2)

        let summary = FinalCutProjectExport.transitionSubstitutionSummary(
            clips: clips(5),
            clipTransitions: transitions,
            fps: 30
        )
        #expect(summary.substitutedTransitionCount == 2)
        #expect(summary.substitutedKinds == [.circleIris])
    }

    @Test func preparedFileHeadCarriesTheCountForTheExportResult() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TRN015D-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("t.fcpxml")
        try xml([transition(.splitWipe, 0), transition(.boxIris, 1)], clipCount: 3)
            .write(to: url, atomically: true, encoding: .utf8)
        #expect(FinalCutProjectExport.transitionSubstitutionCount(preparedFCPXMLAt: url) == 2)
        #expect(FinalCutProjectExport.transitionSubstitutionCount(
            preparedFCPXMLAt: directory.appendingPathComponent("missing.fcpxml")
        ) == 0)
        let message = AppUIStrings.fcpxmlExportReadyWithTransitionSubstitutesMessage("t.fcpxml", 2)
        #expect(message.contains("2 transitions"))
        #expect(message.contains("Cross Dissolve"))
    }

    @Test func unknownFutureEffectStaysAHardCutWithoutTransitionOrNotice() throws {
        let future = try #require(NLEClipTransition.Kind(rawValue: "futurePageCurl"))
        let output = try xml([transition(future, 0)], clipCount: 2)
        #expect(!output.contains("<transition "))
        #expect(FinalCutProjectExport.transitionSubstitutionCount(inFCPXMLHead: output) == 0)
    }

    @Test func importRecognizesMappedNamesAndFinalCutAudioCrossfade() throws {
        #expect(NLEClipTransitionFCPXMLCodec.kind(matchingVideoEffectName: "Push") == .push)
        #expect(NLEClipTransitionFCPXMLCodec.kind(matchingVideoEffectName: "Slide") == .slide)
        #expect(NLEClipTransitionFCPXMLCodec.kind(matchingVideoEffectName: "Gaussian") == .blurDissolve)
        #expect(NLEClipTransitionFCPXMLCodec.hasSupportedAudioCrossfade(named: "Audio Crossfade"))

        let output = try xml([transition(.push, 0)], clipCount: 2)
        let parsed = FinalCutProjectImport.parse(output)
        let imported = try #require(parsed.transitions.first)
        #expect(imported.supportedVideoKind == .push)
        #expect(imported.hasSupportedAudioCrossfade)
        #expect(imported.durationFrame == 15)
    }
}
