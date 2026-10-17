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
    @Test func bundledVideoMatchesTheDocumentedFacts() async throws {
        let url = try #require(HelpTutorialSampleMedia.bundledVideoURL())
        let asset = AVURLAsset(url: url)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await asset.loadTracks(withMediaType: .audio).count == 1)
        let rate = try await video.load(.nominalFrameRate)
        #expect(Int(rate.rounded()) == HelpTutorialSampleMedia.framesPerSecond)
        let size = try await video.load(.naturalSize)
        #expect(size == CGSize(width: 960, height: 540))
        let seconds = try await asset.load(.duration).seconds
        let frames = Int((seconds * Double(HelpTutorialSampleMedia.framesPerSecond)).rounded())
        #expect(frames == HelpTutorialSampleMedia.totalFrames)
    }

    @Test func referenceSubtitlesAreTheTenNarratedLinesInsideTheVideo() throws {
        let url = try #require(HelpTutorialSampleMedia.bundledReferenceSubtitleURL())
        let segments = SRTParser.parse(try String(contentsOf: url, encoding: .utf8))
        #expect(segments.count == 10)
        let limit = Double(HelpTutorialSampleMedia.totalFrames) / Double(HelpTutorialSampleMedia.framesPerSecond)
        var previousEnd = 0.0
        for segment in segments {
            #expect(!segment.text.isEmpty)
            #expect(segment.start >= previousEnd)
            #expect(segment.end > segment.start && segment.end <= limit)
            previousEnd = segment.end
        }
        #expect(segments.first?.text.contains("FINALiER") == true)
    }

    @Test func openingTheVideoDoesNotPullTheReferenceSubtitlesAlong() throws {
        let video = try #require(HelpTutorialSampleMedia.bundledVideoURL())
        let expanded = PairedFileResolver.expandedImportURLs(
            for: [video], startsSecurityScopedAccess: false, allowsFileCoordination: false
        )
        #expect(expanded.map(\.lastPathComponent) == [video.lastPathComponent])
    }

    @Test func provenanceDocumentNamesTheShippedFiles() throws {
        let video = try #require(HelpTutorialSampleMedia.bundledVideoURL())
        let provenance = video.deletingLastPathComponent()
            .appendingPathComponent("finalier_sample_intro.provenance.json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: provenance)) as? [String: Any]
        #expect(object?["asset"] as? String == video.lastPathComponent)
        #expect(object?["personalData"] as? String == "none")
    }
}
