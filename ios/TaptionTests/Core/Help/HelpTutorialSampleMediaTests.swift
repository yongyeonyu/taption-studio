import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct HelpTutorialSampleMediaTests {
    private typealias Variant = HelpTutorialSampleMedia.Variant

    @Test func bundledVideoMatchesTheDocumentedFacts() async throws {
        #expect(Variant.all.count == 4)
        for variant in Variant.all {
            let url = try #require(HelpTutorialSampleMedia.bundledVideoURL(variant: variant), "\(variant)")
            let asset = AVURLAsset(url: url)
            let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
            #expect(try await asset.loadTracks(withMediaType: .audio).count == 1, "\(variant)")
            let rate = try await video.load(.nominalFrameRate)
            #expect(Int(rate.rounded()) == HelpTutorialSampleMedia.framesPerSecond, "\(variant)")
            let size = try await video.load(.naturalSize)
            #expect(size == variant.pixelSize, "\(variant)")
            let seconds = try await asset.load(.duration).seconds
            let frames = Int((seconds * Double(HelpTutorialSampleMedia.framesPerSecond)).rounded())
            #expect(frames == variant.totalFrames, "\(variant)")
        }
    }

    @Test func eachDeviceShowsItsLanguageAndShape() {
        #expect(Variant.resolved(displayLanguage: .korean, isPad: true) == Variant(language: .korean, shape: .landscape))
        #expect(Variant.resolved(displayLanguage: .korean, isPad: false) == Variant(language: .korean, shape: .portrait))
        #expect(Variant.resolved(displayLanguage: .english, isPad: true) == Variant(language: .english, shape: .landscape))
        #expect(Variant.resolved(displayLanguage: .japanese, isPad: false) == Variant(language: .english, shape: .portrait))
    }

    @Test func referenceSubtitlesAreTheEighteenNarratedLinesInsideTheVideo() throws {
        for variant in Variant.all {
            let url = try #require(HelpTutorialSampleMedia.bundledReferenceSubtitleURL(variant: variant), "\(variant)")
            let segments = SRTParser.parse(try String(contentsOf: url, encoding: .utf8))
            #expect(segments.count == 18, "\(variant)")
            let limit = Double(variant.totalFrames) / Double(HelpTutorialSampleMedia.framesPerSecond)
            var previousEnd = 0.0
            for segment in segments {
                #expect(!segment.text.isEmpty)
                #expect(segment.start >= previousEnd)
                #expect(segment.end > segment.start && segment.end <= limit)
                previousEnd = segment.end
            }
            // Line 4 is where the narrator names the app.
            #expect(segments.count > 3 && segments[3].text.contains("FINALiER"), "\(variant)")
        }
    }

    @Test func openingTheVideoDoesNotPullTheReferenceSubtitlesAlong() throws {
        for variant in Variant.all {
            let video = try #require(HelpTutorialSampleMedia.bundledVideoURL(variant: variant))
            let expanded = PairedFileResolver.expandedImportURLs(
                for: [video], startsSecurityScopedAccess: false, allowsFileCoordination: false
            )
            #expect(expanded.map(\.lastPathComponent) == [video.lastPathComponent], "\(variant)")
        }
    }

    @Test func provenanceDocumentNamesTheShippedFiles() throws {
        let anyVideo = try #require(HelpTutorialSampleMedia.bundledVideoURL(variant: Variant.all[0]))
        let provenance = anyVideo.deletingLastPathComponent()
            .appendingPathComponent(HelpTutorialSampleMedia.provenanceFileName)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: provenance)) as? [String: Any]
        #expect(object?["personalData"] as? String == "none")
        let assets = try #require(object?["assets"] as? [[String: Any]])
        for variant in Variant.all {
            let asset = assets.first { $0["video"] as? String == variant.videoFileName }
            #expect(asset != nil, "\(variant)")
            #expect(asset?["totalFrames"] as? Int == variant.totalFrames, "\(variant)")
            #expect(asset?["referenceSubtitleFile"] as? String
                == "\(variant.referenceSubtitleResourceName).\(HelpTutorialSampleMedia.referenceSubtitleExtension)",
                "\(variant)")
            #expect(asset?["sceneCutFrames"] as? [Int] == HelpStartStateCatalog.sceneCutFrames(for: variant), "\(variant)")
        }
    }
}
