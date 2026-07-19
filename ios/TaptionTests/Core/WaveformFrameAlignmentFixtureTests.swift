import AVFoundation
import XCTest
@testable import Taption

final class WaveformFrameAlignmentFixtureTests: XCTestCase {
    private struct Manifest: Decodable {
        let fpsNumerator: Int
        let fpsDenominator: Int
        let totalVideoFrames: Int
        let audioEndFrame: Int
        let pulseFrames: [Int]

        enum CodingKeys: String, CodingKey {
            case fpsNumerator = "fps_numerator"
            case fpsDenominator = "fps_denominator"
            case totalVideoFrames = "total_video_frames"
            case audioEndFrame = "audio_end_frame"
            case pulseFrames = "pulse_frames"
        }
    }

    func testGeneratedVideoWaveformAndVADStayOnExactVideoFrames() async throws {
        let fixture = try fixtureURL(
            named: "waveform_frame_alignment_5994",
            extension: "mov"
        )
        let manifestURL = try fixtureURL(
            named: "waveform_frame_alignment_5994",
            extension: "json"
        )
        let manifest = try JSONDecoder().decode(
            Manifest.self,
            from: Data(contentsOf: manifestURL)
        )
        let fps = Double(manifest.fpsNumerator) / Double(manifest.fpsDenominator)
        let asset = AVURLAsset(
            url: fixture,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        let assetDuration = FrameTimeQuantizer.seconds(
            from: try await asset.load(.duration)
        )
        XCTAssertEqual(
            FrameTimeQuantizer.frameCount(duration: assetDuration, fps: fps),
            manifest.totalVideoFrames
        )

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let audioTrack = try XCTUnwrap(audioTracks.first)
        let audioRange = try await audioTrack.load(.timeRange)
        XCTAssertEqual(
            FrameTimeQuantizer.frame(
                for: audioRange.end,
                fps: fps
            ),
            manifest.audioEndFrame
        )

        let waveform = await AudioWaveformExtractor.load(
            from: asset,
            framesPerSecondHint: fps,
            extractionPolicyOverride: .init(
                pointsPerSecond: 96,
                frameStride: 1
            )
        )
        XCTAssertEqual(
            FrameTimeQuantizer.frameCount(
                duration: waveform.duration,
                fps: fps
            ),
            manifest.totalVideoFrames
        )

        let cache = WaveformLowResolutionCache.build(
            peaks: waveform.waveform,
            duration: waveform.duration,
            fps: fps,
            sourceID: fixture.lastPathComponent,
            maxLevels: 1
        )
        let columns = cache.columns(
            width: waveform.waveform.count,
            visibleStart: 0,
            visibleEnd: waveform.duration,
            maxHeight: 14
        )
        let observedPulseFrames = leadingPulseFrames(
            columns: columns,
            totalFrames: manifest.totalVideoFrames
        )
        let activeColumnDiagnostics = columns.indices.compactMap { index -> String? in
            guard columns[index].peak >= 0.05 else { return nil }
            return "\(index):\(String(format: "%.3f", columns[index].peak))"
        }
        XCTAssertEqual(
            observedPulseFrames,
            manifest.pulseFrames,
            "column_count=\(columns.count) active_columns=\(activeColumnDiagnostics)"
        )

        let mapper = await AudioVideoAbsoluteFrameMapper.resolve(
            for: asset,
            audioTrack: audioTrack,
            durationHint: assetDuration,
            framesPerSecondHint: fps
        )
        let vadInputFrames = [(60, 120), (300, 360)]
        let mappedVAD = mapper.normalizing(
            AudioSpeechRegionExtractionResult(
                speechRanges: vadInputFrames.map { startFrame, endFrame in
                    WaveformSpeechRange(
                        start: FrameTimeQuantizer.time(
                            for: startFrame,
                            fps: fps
                        ),
                        end: FrameTimeQuantizer.time(
                            for: endFrame,
                            fps: fps
                        )
                    )
                },
                duration: assetDuration,
                detectorLabel: "fixture",
                detectorSource: "fixture"
            )
        )
        let mappedVADFrames = mappedVAD.speechRanges.map { range in
            (
                FrameTimeQuantizer.frame(
                    for: range.start,
                    fps: fps,
                    mode: .floor
                ),
                FrameTimeQuantizer.frame(
                    for: range.end,
                    fps: fps,
                    mode: .ceil
                )
            )
        }
        XCTAssertEqual(
            mappedVADFrames.map(\.0),
            vadInputFrames.map(\.0)
        )
        XCTAssertEqual(
            mappedVADFrames.map(\.1),
            vadInputFrames.map(\.1)
        )
    }

    private func leadingPulseFrames(
        columns: [WaveformCacheColumn],
        totalFrames: Int
    ) -> [Int] {
        let activeIndices = columns.indices.filter {
            columns[$0].peak >= 0.35
        }
        var groups: [[Int]] = []
        for index in activeIndices {
            if let last = groups.indices.last,
               groups[last].last.map({ index <= $0 + 1 }) == true {
                groups[last].append(index)
            } else {
                groups.append([index])
            }
        }

        return groups.compactMap { group in
            guard let leadingIndex = group.first else {
                return nil
            }
            let normalizedCenter = (Double(leadingIndex) + 0.5)
                / Double(max(1, columns.count))
            return FrameTimeQuantizer.frame(
                forNormalizedPosition: normalizedCenter,
                totalFrames: totalFrames
            )
        }
    }

    private func fixtureURL(
        named name: String,
        extension pathExtension: String
    ) throws -> URL {
        let bundle = Bundle(for: Self.self)
        return try XCTUnwrap(
            bundle.url(
                forResource: name,
                withExtension: pathExtension,
                subdirectory: "Fixtures/WaveformFrameAlignment"
            ) ?? bundle.url(
                forResource: name,
                withExtension: pathExtension
            ),
            "Missing generated waveform frame fixture: \(name).\(pathExtension)"
        )
    }
}
