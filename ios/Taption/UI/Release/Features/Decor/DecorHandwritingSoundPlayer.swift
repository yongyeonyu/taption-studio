import AVFoundation
import FinalierDecorKit
import Foundation

/// Plays stroke-synchronized handwriting sound effects for settings preview and
/// live editor playback (HWSFX1226).
@MainActor
final class DecorHandwritingSoundPlayer {
    static let shared = DecorHandwritingSoundPlayer()
    static let defaultVolume: Float = DecorHandwritingStrokeAudioEngine.defaultVolume
    private static let maximumDriftSeconds: TimeInterval = 0.09

    private var previewPlayer: AVAudioPlayer?
    private var playbackPlayer: AVAudioPlayer?
    private var activeCueKey: String?
    private var wavCache: [String: Data] = [:]

    private init() {}

    /// Pure cue lookup used by both live playback and unit tests.
    nonisolated static func activeSoundCue(
        atFrame frame: Int,
        fps: Double,
        items: [DecorItem]
    ) -> (item: DecorItem, soundEffectID: String, spans: [DecorHandwritingStrokeAudioEngine.StrokeAudioSpan], elapsedSeconds: Double)? {
        let rate = max(1, fps)
        for item in DecorTimeline.activeItems(in: DecorDocument(items: items), atFrame: frame).reversed() {
            guard !item.isHidden, case .drawing(let drawing) = item.content else { continue }
            guard let preset = DecorHandwritingSoundCatalog.preset(for: drawing.soundEffectID) else { continue }
            let spans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: item, fps: rate)
            let totalDuration = DecorHandwritingStrokeAudioEngine.totalDuration(of: spans)
            guard !spans.isEmpty, totalDuration > 0.005 else { continue }
            let elapsedSeconds = Double(frame - item.startFrame) / rate
            if elapsedSeconds >= 0 && elapsedSeconds < totalDuration {
                return (item, preset.id, spans, elapsedSeconds)
            }
        }
        return nil
    }

    func preview(soundEffectID: String?, bundle: Bundle = .main) {
        stopPreview()
        guard let preset = DecorHandwritingSoundCatalog.preset(for: soundEffectID),
              let wavData = DecorHandwritingStrokeAudioEngine.renderStrokeSyncedWAV(
                spans: DecorHandwritingStrokeAudioEngine.previewStrokeSpans(),
                soundEffectID: preset.id,
                bundle: bundle
              ),
              let player = try? AVAudioPlayer(data: wavData) else {
            return
        }
        player.volume = Self.defaultVolume
        player.numberOfLoops = 0
        player.prepareToPlay()
        player.play()
        previewPlayer = player
    }

    func syncPlayback(
        isPlaying: Bool,
        frame: Int,
        fps: Double,
        items: [DecorItem],
        bundle: Bundle = .main
    ) {
        guard isPlaying, let cue = Self.activeSoundCue(atFrame: frame, fps: fps, items: items) else {
            stopPlayback()
            return
        }
        let key = DecorHandwritingStrokeAudioEngine.cacheKey(
            item: cue.item,
            soundEffectID: cue.soundEffectID,
            fps: fps
        )
        if activeCueKey == key, let player = playbackPlayer {
            if abs(player.currentTime - cue.elapsedSeconds) > Self.maximumDriftSeconds {
                player.currentTime = min(max(0, cue.elapsedSeconds), max(0, player.duration - 0.005))
            }
            if !player.isPlaying {
                player.play()
            }
            return
        }
        stopPlayback()
        let wavData: Data?
        if let cached = wavCache[key] {
            wavData = cached
        } else {
            wavData = DecorHandwritingStrokeAudioEngine.renderStrokeSyncedWAV(
                spans: cue.spans,
                soundEffectID: cue.soundEffectID,
                bundle: bundle
            )
            if let wavData {
                if wavCache.count >= 24 { wavCache.removeAll() }
                wavCache[key] = wavData
            }
        }
        guard let wavData,
              let player = try? AVAudioPlayer(data: wavData) else {
            return
        }
        player.volume = Self.defaultVolume
        player.numberOfLoops = 0
        player.prepareToPlay()
        player.currentTime = min(max(0, cue.elapsedSeconds), max(0, player.duration - 0.005))
        player.play()
        playbackPlayer = player
        activeCueKey = key
    }

    func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
    }

    func stopPlayback() {
        playbackPlayer?.stop()
        playbackPlayer = nil
        activeCueKey = nil
    }

    func stopAll() {
        stopPreview()
        stopPlayback()
    }
}
