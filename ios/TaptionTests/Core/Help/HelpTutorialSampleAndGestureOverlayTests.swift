import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct HelpGestureOverlayPolicyTests {
    @Test func trackpadStepsMapToTheirGestures() {
        #expect(HelpGestureOverlayPolicy.kinds(forStepID: "help-tutorial-06-zoom") == [.pinchZoom])
        #expect(HelpGestureOverlayPolicy.kinds(forStepID: "help-tutorial-07-scrub") == [.oneFingerScrub])
        #expect(HelpGestureOverlayPolicy.kinds(forStepID: "help-tutorial-08-precise-scrub") == [.holdPreciseScrub])
        #expect(HelpGestureOverlayPolicy.kinds(forStepID: "help-tutorial-19-trackpad-gestures")
            == HelpGestureOverlayKind.allCases)
        // Steps without a trackpad gesture keep the generic position dot.
        #expect(HelpGestureOverlayPolicy.kinds(forStepID: "help-tutorial-24-save-subtitles").isEmpty)
    }

    @Test func referenceStepCyclesOneGesturePerCycle() {
        let kinds = HelpGestureOverlayKind.allCases
        let cycle = HelpGestureOverlayPolicy.cycleDuration
        #expect(HelpGestureOverlayPolicy.pose(kinds: kinds, elapsed: 0)?.kind == kinds[0])
        #expect(HelpGestureOverlayPolicy.pose(kinds: kinds, elapsed: cycle * 1.5)?.kind == kinds[1])
        let wrapped = HelpGestureOverlayPolicy.pose(kinds: kinds, elapsed: cycle * (Double(kinds.count) + 0.25))
        #expect(wrapped?.kind == kinds[0])
        #expect(abs((wrapped?.progress ?? 0) - 0.25) < 0.0001)
        #expect(HelpGestureOverlayPolicy.pose(kinds: [], elapsed: 1) == nil)
    }

    @Test func overlayFollowsTheAspectFitImageNotTheContainer() {
        // 4:3 capture inside a portrait card is letterboxed top and bottom.
        let rect = HelpGestureOverlayPolicy.fittedImageRect(
            imageSize: CGSize(width: 1280, height: 960),
            in: CGSize(width: 400, height: 600)
        )
        #expect(rect == CGRect(x: 0, y: 150, width: 400, height: 300))
        #expect(HelpGestureOverlayPolicy.fittedImageRect(imageSize: .zero, in: CGSize(width: 1, height: 1)) == .zero)
    }

    @Test func everyOverlayLabelIsCataloged() {
        for kind in HelpGestureOverlayKind.allCases {
            for language in [HelpLanguage.english, .korean] {
                let text = AppUILocalization(language: language).text(key: kind.labelKey, source: "")
                #expect(!text.isEmpty, "\(kind) \(language)")
                #expect(text != kind.labelKey)
            }
        }
    }
}

struct HelpTutorialSampleMediaTests {
    @Test func narrationIsKoreanOnlyForKorean() {
        #expect(HelpTutorialSampleMedia.narrationLanguage(for: .korean) == .korean)
        #expect(HelpTutorialSampleMedia.narrationLanguage(for: .english) == .english)
        for language in HelpLanguage.allCases where language != .korean {
            #expect(HelpTutorialSampleMedia.narrationLanguage(for: language) == .english)
        }
    }

    @Test func everyNarrationLineIsAuthored() {
        for language in [HelpLanguage.english, .korean] {
            let localization = AppUILocalization(language: language)
            for key in HelpTutorialSampleMedia.lineKeys {
                let text = localization.text(key: key, source: "")
                #expect(!text.isEmpty && text != key, "\(key) \(language)")
            }
        }
    }

    @Test(.enabled(if: AVSpeechSynthesisVoice(language: "en-US") != nil))
    func buildsAPlayableSpokenSample() async throws {
        let output = try HelpTutorialSampleMedia.outputURL(for: .english)
        try? FileManager.default.removeItem(at: output)
        let url = try await HelpTutorialSampleMedia.prepare(for: .english)
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        #expect(duration > 10 && duration < 60)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        #expect(try await asset.loadTracks(withMediaType: .audio).count == 1)
        // A second request reuses the cached file.
        let again = try await HelpTutorialSampleMedia.prepare(for: .english)
        #expect(again == url)
    }
}
