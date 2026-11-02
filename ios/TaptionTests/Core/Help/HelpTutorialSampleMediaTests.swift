import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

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
