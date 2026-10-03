import AVFoundation
import CoreGraphics
import CoreMedia

/// Reencoding composition for mixed-format collections. Source and output
/// ranges share one exact time axis; neither audio nor video is time-scaled.
nonisolated enum CollectionCutCompositionBuilder {
    static func build(
        segments: [SmartCutVideoSegment],
        renderSize: CGSize,
        fps: Double,
        displayName: String
    ) async throws -> BurnedSubtitleVideoExportRuntimeAsset {
        guard !segments.isEmpty else { throw SmartCutVideoExportError.noSegments }
        guard renderSize.width.isFinite, renderSize.height.isFinite,
              renderSize.width >= 2, renderSize.height >= 2,
              renderSize.width <= 16384, renderSize.height <= 16384,
              fps.isFinite, fps >= 1, fps <= 240 else {
            throw SmartCutVideoExportError.incompatibleSources("collection_render_geometry")
        }
        let composition = AVMutableComposition()
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        let rate = FrameTimeQuantizer.rate(for: fps)
        videoComposition.frameDuration = CMTime(value: Int64(rate.denominator), timescale: rate.numerator)
        var instructions: [AVVideoCompositionInstructionProtocol] = []
        var cursor = CMTime.zero
        var audioTrack: AVMutableCompositionTrack?
        for segment in segments {
            try Task.checkCancellation()
            let duration = CMTimeSubtract(segment.sourceEnd, segment.sourceStart)
            guard segment.sourceStart.isNumeric, segment.sourceEnd.isNumeric,
                  segment.outputStart.isNumeric, segment.outputEnd.isNumeric,
                  segment.sourceStart >= .zero, duration > .zero,
                  CMTimeCompare(segment.outputStart, cursor) == 0,
                  CMTimeCompare(CMTimeSubtract(segment.outputEnd, segment.outputStart), duration) == 0 else {
                throw SmartCutVideoExportError.incompatibleSources("collection_time_mapping")
            }
            let range = CMTimeRange(start: segment.sourceStart, duration: duration)
            guard let sourceVideo = try await segment.asset.loadTracks(withMediaType: .video).first,
                  let videoTrack = composition.addMutableTrack(withMediaType: .video,
                    preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw SmartCutVideoExportError.missingVideoTrack
            }
            let available = try await sourceVideo.load(.timeRange)
            guard CMTimeRangeEqual(CMTimeRangeGetIntersection(range, otherRange: available), range) else {
                throw SmartCutVideoExportError.incompatibleSources("collection_video_range")
            }
            try videoTrack.insertTimeRange(range, of: sourceVideo, at: cursor)
            let size = try await sourceVideo.load(.naturalSize)
            let transform = try await sourceVideo.load(.preferredTransform)
            let bounds = CGRect(origin: .zero, size: size).applying(transform).standardized
            guard bounds.width > 0, bounds.height > 0,
                  bounds.width.isFinite, bounds.height.isFinite else {
                throw SmartCutVideoExportError.incompatibleSources("collection_source_geometry")
            }
            let scale = min(renderSize.width / bounds.width, renderSize.height / bounds.height)
            let fit = CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(
                    translationX: (renderSize.width - bounds.width * scale) / 2,
                    y: (renderSize.height - bounds.height * scale) / 2))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
            layer.setTransform(transform.concatenating(fit), at: cursor)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: cursor, duration: duration)
            instruction.backgroundColor = CGColor(gray: 0, alpha: 1)
            instruction.layerInstructions = [layer]
            instructions.append(instruction)
            if let sourceAudio = try await segment.asset.loadTracks(withMediaType: .audio).first {
                let audioRange = CMTimeRangeGetIntersection(range, otherRange: try await sourceAudio.load(.timeRange))
                if audioRange.isValid, audioRange.duration > .zero {
                    if audioTrack == nil {
                        audioTrack = composition.addMutableTrack(withMediaType: .audio,
                            preferredTrackID: kCMPersistentTrackID_Invalid)
                    }
                    guard let audioTrack else {
                        throw SmartCutVideoExportError.writerFailed("collection_audio_track")
                    }
                    // Preserve a source track's genuine leading offset. Do
                    // not close gaps or stretch audio to the video frame grid.
                    let insertion = CMTimeAdd(cursor, CMTimeSubtract(audioRange.start, range.start))
                    try audioTrack.insertTimeRange(audioRange, of: sourceAudio, at: insertion)
                }
            }
            cursor = segment.outputEnd
        }
        videoComposition.instructions = instructions
        return BurnedSubtitleVideoExportRuntimeAsset(
            sourceID: "collection-cut-\(UUID().uuidString)", displayName: displayName,
            asset: composition, videoComposition: videoComposition,
            qualitySourceAssets: segments.map(\.asset)
        )
    }
}
