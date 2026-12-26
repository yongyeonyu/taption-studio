import AVFoundation
import FinalierDecorKit
import Foundation

/// One stroke-synchronized handwriting sound effect cue scheduled in exported
/// timeline seconds.
nonisolated struct DecorHandwritingExportAudioCue: Equatable, Sendable {
    let itemID: String
    let soundEffectID: String
    let startSeconds: Double
    let durationSeconds: Double
    let trimStartSeconds: Double
    let spans: [DecorHandwritingStrokeAudioEngine.StrokeAudioSpan]
    let volume: Float
}

/// Mixes exact stroke-synchronized real CC0 writing SFX into the exported video
/// audio track when any visible drawing item carries a `soundEffectID` (HWSFX1226).
nonisolated enum DecorHandwritingAudioMixComposer {
    static let defaultVolume: Float = DecorHandwritingStrokeAudioEngine.defaultVolume

    static func cues(
        from document: DecorDocument,
        fps: Double,
        frameRange: Range<Int>? = nil
    ) -> [DecorHandwritingExportAudioCue] {
        let rate = max(1, fps)
        let originFrame = frameRange?.lowerBound ?? 0
        let rangeUpper = frameRange?.upperBound ?? Int.max
        var result: [DecorHandwritingExportAudioCue] = []
        for item in document.items {
            guard !item.isHidden, item.frameCount > 0,
                  case .drawing(let drawing) = item.content,
                  let preset = DecorHandwritingSoundCatalog.preset(for: drawing.soundEffectID) else {
                continue
            }
            let spans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: item, fps: rate)
            let totalDuration = DecorHandwritingStrokeAudioEngine.totalDuration(of: spans)
            guard !spans.isEmpty, totalDuration > 0.005 else { continue }
            let spanFrames = max(1, Int(ceil(totalDuration * rate)))
            let cueStartFrame = max(item.startFrame, originFrame)
            let cueEndFrame = min(min(item.endFrameExclusive, item.startFrame + spanFrames), rangeUpper)
            guard cueEndFrame > cueStartFrame else { continue }
            let trimStartSeconds = max(0, Double(cueStartFrame - item.startFrame) / rate)
            let relativeStart = Double(cueStartFrame - originFrame) / rate
            let clippedDuration = min(totalDuration - trimStartSeconds, Double(cueEndFrame - cueStartFrame) / rate)
            guard clippedDuration > 0.005 else { continue }
            result.append(DecorHandwritingExportAudioCue(
                itemID: item.id,
                soundEffectID: preset.id,
                startSeconds: relativeStart,
                durationSeconds: clippedDuration,
                trimStartSeconds: trimStartSeconds,
                spans: spans,
                volume: defaultVolume
            ))
        }
        return result.sorted { $0.startSeconds < $1.startSeconds }
    }

    /// Returns a composed audio-only asset + tracks + mix with the exact
    /// stroke-synchronized writing SFX layered over `sourceAsset`, or `nil`
    /// when there are no SFX cues to mix.
    static func composeAudioAsset(
        sourceAsset: AVAsset,
        sourceAudioMix: AVAudioMix?,
        decorData: Data?,
        fps: Double,
        frameRange: Range<Int>? = nil,
        bundle: Bundle = .main
    ) async throws -> (asset: AVAsset, audioTracks: [AVAssetTrack], audioMix: AVAudioMix?)? {
        guard let decorData,
              let document = try? DecorDocumentCodec.decode(decorData) else {
            return nil
        }
        let scheduled = cues(from: document, fps: fps, frameRange: frameRange)
        guard !scheduled.isEmpty else { return nil }

        let composition = AVMutableComposition()
        let timescale: CMTimeScale = Int32(DecorHandwritingStrokeAudioEngine.sampleRate)
        let sourceAudioTracks = (try? await sourceAsset.loadTracks(withMediaType: .audio)) ?? []
        let sourceDuration = (try? await sourceAsset.load(.duration)) ?? .zero
        var inputParameters: [AVMutableAudioMixInputParameters] = []
        var composedTracks: [AVAssetTrack] = []

        for sourceTrack in sourceAudioTracks {
            let trackRange = (try? await sourceTrack.load(.timeRange))
                ?? CMTimeRange(start: .zero, duration: sourceDuration)
            guard trackRange.duration.isValid, trackRange.duration.seconds > 0,
                  let targetTrack = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                  ) else {
                continue
            }
            try targetTrack.insertTimeRange(trackRange, of: sourceTrack, at: trackRange.start)
            composedTracks.append(targetTrack)
            let params = AVMutableAudioMixInputParameters(track: targetTrack)
            if let existing = sourceAudioMix?.inputParameters.first(where: { $0.trackID == sourceTrack.trackID }) {
                var startVol: Float = 1
                var endVol: Float = 1
                var rampRange = CMTimeRange.zero
                var t = CMTime.zero
                while t < CMTimeAdd(trackRange.start, trackRange.duration) {
                    if existing.getVolumeRamp(for: t, startVolume: &startVol, endVolume: &endVol, timeRange: &rampRange) {
                        params.setVolumeRamp(fromStartVolume: startVol, toEndVolume: endVol, timeRange: rampRange)
                        let next = CMTimeRangeGetEnd(rampRange)
                        t = next > t ? next : CMTimeAdd(t, CMTime(seconds: 0.5, preferredTimescale: timescale))
                    } else {
                        params.setVolume(1, at: .zero)
                        break
                    }
                }
            } else {
                params.setVolume(1, at: .zero)
            }
            inputParameters.append(params)
        }

        // Inserting before an existing track ends pushes its tail forward.
        // Reuse a lane only after its last stroke has finished.
        var lanes: [(track: AVMutableCompositionTrack, end: CMTime)] = []

        let stagingDir = TaptionTemporaryWorkspace.exportDirectory()
            .appendingPathComponent("HandwritingStrokeSFX-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        for (index, cue) in scheduled.enumerated() {
            guard let wavData = DecorHandwritingStrokeAudioEngine.renderStrokeSyncedWAV(
                spans: cue.spans,
                soundEffectID: cue.soundEffectID,
                bundle: bundle
            ) else {
                continue
            }
            let cueURL = stagingDir.appendingPathComponent("stroke-\(index)-\(cue.soundEffectID).wav")
            try wavData.write(to: cueURL, options: [.atomic])
            let sfxAsset = AVURLAsset(url: cueURL)
            guard let srcSFXTrack = (try? await sfxAsset.loadTracks(withMediaType: .audio))?.first,
                  let srcDuration = try? await sfxAsset.load(.duration),
                  srcDuration.isValid, srcDuration.seconds > 0.005 else {
                continue
            }
            let safeTrim = min(max(0, cue.trimStartSeconds), max(0, srcDuration.seconds - 0.005))
            let safeDuration = min(cue.durationSeconds, srcDuration.seconds - safeTrim)
            guard safeDuration > 0.005 else { continue }
            let range = CMTimeRange(
                start: CMTime(seconds: safeTrim, preferredTimescale: timescale),
                duration: CMTime(seconds: safeDuration, preferredTimescale: timescale)
            )
            let insertAt = CMTime(seconds: cue.startSeconds, preferredTimescale: timescale)
            if let index = lanes.firstIndex(where: { $0.end <= insertAt }) {
                try lanes[index].track.insertTimeRange(range, of: srcSFXTrack, at: insertAt)
                lanes[index].end = CMTimeAdd(insertAt, range.duration)
            } else {
                guard let track = composition.addMutableTrack(
                    withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid
                ) else { throw CocoaError(.fileWriteUnknown) }
                try track.insertTimeRange(range, of: srcSFXTrack, at: insertAt)
                lanes.append((track, CMTimeAdd(insertAt, range.duration)))
            }
        }

        guard !lanes.isEmpty else {
            try? FileManager.default.removeItem(at: stagingDir)
            return nil
        }
        for lane in lanes {
            let params = AVMutableAudioMixInputParameters(track: lane.track)
            params.setVolume(defaultVolume, at: .zero)
            inputParameters.append(params)
            composedTracks.append(lane.track)
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = inputParameters
        return (composition, composedTracks, audioMix)
    }
}
