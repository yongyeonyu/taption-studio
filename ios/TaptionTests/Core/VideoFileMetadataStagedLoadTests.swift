import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Staged metadata load (media-open latency fix): `loadCore` must deliver the
/// timeline-critical values (duration/fps/resolution) EXACTLY as the combined
/// `load` always did — they feed frame identity (`FrameClockSync.frameCount`,
/// NLE clip `mediaFrameCount`, waveform identity) — while `loadSupplement`
/// carries the display-only extended metadata and source timecode unchanged.
private final class VideoFileMetadataStagedLoadFixtureToken {}

struct VideoFileMetadataStagedLoadTests {
    // MARK: - Parity with the combined load

    @Test func coreLoadMatchesCombinedLoadTimelineValuesExactly() async throws {
        let asset = AVURLAsset(url: try Self.fixtureURL())
        let core = await VideoFileMetadata.loadCore(from: asset)
        let combined = await VideoFileMetadata.load(from: asset)

        #expect(core.hasVideoTrack)
        #expect(core.metadata.duration == combined.duration)
        #expect(core.metadata.fps == combined.fps)
        #expect(core.metadata.resolution == combined.resolution)
        // Stage 1 now carries the identity-stable fields available from the
        // video track load it already performs. Supplement-only fields remain
        // unresolved until stage 2.
        #expect(core.metadata.details.isAwaitingSupplement)
        #expect(core.metadata.details.container == combined.details.container)
        #expect(core.metadata.details.codec == combined.details.codec)
        #expect(core.metadata.details.chromaSubsampling == combined.details.chromaSubsampling)
        #expect(core.metadata.details.pixelFormat == combined.details.pixelFormat)
        #expect(core.metadata.details.hdrSummary == combined.details.hdrSummary)
        #expect(core.metadata.details.videoBitDepth == combined.details.videoBitDepth)
        #expect(core.metadata.details.audioSummary == nil)
        #expect(core.metadata.details.audioTrackCount == nil)
        #expect(core.metadata.sourceTimecode == nil)
        // Frame identity: the frame count derived from core values matches the
        // one derived from the combined load bit-for-bit.
        #expect(
            FrameTimeQuantizer.frameCount(duration: core.metadata.duration, fps: core.metadata.fps)
                == FrameTimeQuantizer.frameCount(duration: combined.duration, fps: combined.fps)
        )
    }

    @Test func supplementMatchesCombinedLoadDetailsAndTimecode() async throws {
        let asset = AVURLAsset(url: try Self.fixtureURL())
        let core = await VideoFileMetadata.loadCore(from: asset)
        let supplement = await VideoFileMetadata.loadSupplement(
            from: asset,
            fps: core.metadata.fps,
            hasVideoTrack: core.hasVideoTrack
        )
        let combined = await VideoFileMetadata.load(from: asset)

        #expect(supplement.details == combined.details)
        #expect(supplement.sourceTimecode == combined.sourceTimecode)
        // The fixture is a real encoded movie: the supplement must resolve a
        // codec label, proving the details actually loaded.
        #expect(supplement.details.codec != nil)
    }

    // MARK: - Stage timings (media_metadata_load_stage instrumentation)

    @Test func coreLoadReportsOrderedStageTimings() async throws {
        let asset = AVURLAsset(url: try Self.fixtureURL())
        let core = await VideoFileMetadata.loadCore(from: asset)
        #expect(
            core.timings.map(\.stage)
                == ["core_asset_properties", "core_video_track_properties"]
        )
        #expect(core.timings.allSatisfy { $0.elapsedMilliseconds >= 0 })
    }

    @Test func supplementLoadReportsOrderedStageTimings() async throws {
        let asset = AVURLAsset(url: try Self.fixtureURL())
        let supplement = await VideoFileMetadata.loadSupplement(
            from: asset,
            fps: 59.94,
            hasVideoTrack: true
        )
        #expect(
            supplement.timings.map(\.stage)
                == ["supplement_metadata_items", "supplement_details", "supplement_source_timecode"]
        )
        #expect(supplement.timings.allSatisfy { $0.elapsedMilliseconds >= 0 })
    }

    // MARK: - Fail-closed paths

    @Test func missingFileFailsClosedWithCombinedLoadParity() async {
        let missingURL = URL(fileURLWithPath: "/tmp/staged-load-missing-\(UUID().uuidString).mp4")
        let core = await VideoFileMetadata.loadCore(from: AVURLAsset(url: missingURL))
        #expect(core.hasVideoTrack == false)
        #expect(core.metadata.duration == 0)
        #expect(core.metadata.fps == 30)
        #expect(core.metadata.resolution == .zero)
        // No-video-track supplement skips the timecode scan (same as the
        // historical early return) but still reports the audio summary stage.
        let supplement = await VideoFileMetadata.loadSupplement(
            from: AVURLAsset(url: missingURL),
            fps: core.metadata.fps,
            hasVideoTrack: core.hasVideoTrack
        )
        #expect(supplement.sourceTimecode == nil)
        #expect(
            supplement.timings.map(\.stage)
                == ["supplement_metadata_items", "supplement_details"]
        )

        let combined = await VideoFileMetadata.load(from: AVURLAsset(url: missingURL))
        #expect(combined.duration == 0)
        #expect(combined.fps == 30)
        #expect(combined.resolution == .zero)
        #expect(combined.sourceTimecode == nil)
    }

    // MARK: - Helpers

    private static func fixtureURL() throws -> URL {
        let bundle = Bundle(for: VideoFileMetadataStagedLoadFixtureToken.self)
        return try #require(
            bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov",
                subdirectory: "Fixtures/WaveformFrameAlignment"
            ) ?? bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov"
            ),
            "Missing waveform frame-alignment fixture movie"
        )
    }
}
