import AVFoundation
import FinalierDecorKit
import Foundation

/// Plays stroke-synchronized handwriting sound effects for settings preview and
/// live editor playback (HWSFX1226).
@MainActor
final class DecorHandwritingSoundPlayer {
    static let shared = DecorHandwritingSoundPlayer()
    static let defaultVolume: Float = DecorHandwritingStrokeAudioEngine.defaultVolume
    private typealias Foley = DecorHandwritingStrokeAudioEngine
    @MainActor
    private final class Playback {
        let item: DecorItem
        let fps: Double
        let bundle: Bundle
        var render: Task<Data?, Never>?
        private var frame: Int
        private var player: AVAudioPlayer?

        init(item: DecorItem, fps: Double, bundle: Bundle, frame: Int) {
            self.item = item
            self.fps = fps
            self.bundle = bundle
            self.frame = frame
        }

        func load(_ data: Data) {
            guard let player = try? AVAudioPlayer(data: data) else { return }
            player.volume = Foley.defaultVolume
            player.prepareToPlay()
            self.player = player
            sync(frame: frame)
        }

        func sync(frame: Int) {
            self.frame = frame
            guard let player else { return }
            let elapsed = Double(frame - item.startFrame) / fps
            guard elapsed >= 0, elapsed < player.duration else {
                if player.isPlaying { player.stop() }
                return
            }
            if !player.isPlaying || abs(player.currentTime - elapsed) > max(1.25 / fps, 0.032) {
                player.currentTime = elapsed
                if !player.isPlaying { player.play() }
            }
        }

        func stop() {
            render?.cancel()
            player?.stop()
        }
    }

    private var previewPlayer: AVAudioPlayer?
    private var playing: [String: Playback] = [:]
    private let wavCache = NSCache<NSString, NSData>()

    private init() {
        wavCache.totalCostLimit = 12 * 1_024 * 1_024
        wavCache.countLimit = 24
    }

    /// Include every simultaneous drawing. Skip hidden and silent items.
    nonisolated static func audibleItems(frame: Int, items: [DecorItem], lookahead: Int = 0) -> [DecorItem] {
        items.filter {
            guard $0.startFrame <= frame + lookahead, $0.isActive(atFrame: max(frame, $0.startFrame)),
                  $0.opacity > 0.001,
                  case .drawing(let ink) = $0.content else { return false }
            return (ink.playback != .none || $0.animation.entrance == .writeOn)
                && DecorHandwritingSoundCatalog.preset(for: ink.soundEffectID) != nil
        }
    }

    /// Pure cue lookup used by both live playback and unit tests.
    nonisolated static func activeSoundCue(
        atFrame frame: Int,
        fps: Double,
        items: [DecorItem]
    ) -> (item: DecorItem, soundEffectID: String, spans: [DecorHandwritingStrokeAudioEngine.StrokeAudioSpan], elapsedSeconds: Double)? {
        let rate = max(1, fps)
        for item in DecorTimeline.activeItems(in: DecorDocument(items: items), atFrame: frame).reversed() {
            guard !item.isHidden, item.opacity > 0.001, case .drawing(let drawing) = item.content else { continue }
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
        guard isPlaying else { stopPlayback(); return }
        let rate = max(1, fps)
        let active = Self.audibleItems(frame: frame, items: items, lookahead: Int(ceil(rate * 0.4)))
        for (id, cue) in playing where !active.contains(where: { $0.id == id }) {
            cue.stop()
            playing.removeValue(forKey: id)
        }
        for item in active {
            if let cue = playing[item.id], cue.item == item, cue.fps == rate, cue.bundle === bundle {
                cue.sync(frame: frame)
                continue
            }
            playing[item.id]?.stop()
            let cue = Playback(item: item, fps: rate, bundle: bundle, frame: frame)
            playing[item.id] = cue
            prepare(cue)
        }
    }

    /// Decode and render off the playhead callback. Discard completions after
    /// a stop, seek outside the item, sound change or project switch.
    private func prepare(_ cue: Playback) {
        let item = cue.item
        let rate = cue.fps
        let bundle = cue.bundle
        guard case .drawing(let ink) = item.content,
              let id = DecorHandwritingSoundCatalog.preset(for: ink.soundEffectID)?.id else { return }
        let key = (bundle.bundleURL.path + "|" + Foley.cacheKey(
            item: item, soundEffectID: id, fps: rate)) as NSString
        if let cached = wavCache.object(forKey: key) {
            cue.load(cached as Data)
            return
        }
        let task = Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled, let sound = Self.activeSoundCue(
                atFrame: item.startFrame, fps: rate, items: [item]) else { return nil as Data? }
            return Foley.renderStrokeSyncedWAV(spans: sound.spans, soundEffectID: id, bundle: bundle)
        }
        cue.render = task
        Task { [weak self, weak cue] in
            guard let wave = await task.value, let self, let cue,
                  playing[item.id] === cue else { return }
            cue.render = nil
            wavCache.setObject(wave as NSData, forKey: key, cost: wave.count)
            cue.load(wave)
        }
    }

    func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
    }

    func stopPlayback() {
        for cue in playing.values { cue.stop() }
        playing.removeAll(keepingCapacity: true)
    }

    func stopAll() {
        stopPreview()
        stopPlayback()
    }
}
