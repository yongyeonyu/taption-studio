import AVFoundation
import FinalierDecorKit
import Foundation

/// Synchronizes real CC0 writing foley banks to the exact strokes, velocity,
/// pressure, and pen-lift pauses of a `DecorDrawing` (HWSFX1226).
///
/// Both live editor playback (`DecorHandwritingSoundPlayer`) and video export
/// (`DecorHandwritingAudioMixComposer`) call this engine so preview and export
/// emit identical stroke-by-stroke sound.
nonisolated enum DecorHandwritingStrokeAudioEngine {
    static let sampleRate = 44_100
    static let defaultVolume: Float = 0.85
    // generate_handwriting_sfx.py stores six tip contacts followed by two
    // circular beds of real light and firm writing. All offsets are PCM frames.
    static let contactFrames = 3_528
    static let bedFrames = 88_200
    static let bedStart = 6 * contactFrames
    static let bankFrames = bedStart + 2 * bedFrames

    nonisolated struct Motion: Equatable, Sendable {
        var level: Double
        var blend: Double
        var rate: Double
        var tangentX = 0.0
        var tangentY = 0.0

        static let still = Motion(level: 0, blend: 0, rate: 1)

        // dx and dy are fractions of the full canvas width, independent of
        // how tightly the finished drawing was cropped.
        static func writing(dx: Double, dy: Double, seconds: Double, force: Double) -> Motion {
            let distance = hypot(dx, dy)
            let speed = distance / max(0.001, seconds)
            guard speed > 0.002 else { return .still }
            let v = speed / (speed + 0.38)
            let p = min(1, max(0, force))
            let direction = (dy + 0.45 * dx) / distance
            return Motion(
                level: min(1, speed / 0.035) * (0.28 + 0.82 * v) * (0.5 + 0.5 * p),
                blend: max(0, min(1, 0.66 * p + 0.32 * v + 0.15 * direction - 0.17)),
                rate: 0.79 + 0.43 * v + 0.06 * direction - 0.04 * p,
                tangentX: dx / distance, tangentY: dy / distance
            )
        }
    }

    nonisolated struct VelocitySample: Equatable, Sendable {
        let untilSeconds: Double
        let motion: Motion
    }

    nonisolated struct StrokeAudioSpan: Equatable, Sendable {
        let strokeIndex: Int
        let startSeconds: Double
        let endSeconds: Double
        let contactForce: Double
        let velocityProfile: [VelocitySample]
    }

    nonisolated struct Bank: Sendable {
        let pcm: [Int16]
        let impact: Double
        let dragGain: Double

        init?(id: String, bundle: Bundle = .main) {
            guard let preset = DecorHandwritingSoundCatalog.preset(for: id),
                  let samples = PCMBankCache.shared.samples(for: preset.id, bundle: bundle),
                  samples.count == bankFrames else { return nil }
            pcm = samples
            dragGain = preset.id == "chalk" ? 0.75 : 0.90
            switch preset.id {
            case "chalk": impact = 0.97
            case "ballpoint_pen", "whiteboard_marker": impact = 0.50
            case "pencil_soft": impact = 0.22
            default: impact = 0.32
            }
        }
    }

    /// Shared by the live pen monitor and the offline timeline renderer.
    /// No file I/O, random numbers or per-sample searches in the render path.
    nonisolated struct Voice {
        private let contact: Int
        private let hitGain: Double
        private var age = 0
        private var previous = Motion.still
        private var turn = 0.0
        private var soft: Double
        private var firm: Double
        private var current = Motion.still
        private let variation: Double

        init(index: Int, force: Double) {
            contact = (index % 6) * contactFrames
            hitGain = 0.45 + 0.55 * force
            soft = Double(index * 33_689 % bedFrames)
            firm = Double(index * 19_123 % bedFrames)
            variation = 0.976 + 0.008 * Double((index * 5 + 3) % 7)
        }

        private func texture(_ samples: [Int16], _ base: Int, _ phase: Double) -> Double {
            let i = Int(phase)
            let a = Double(samples[base + i])
            let b = Double(samples[base + (i + 1 == bedFrames ? 0 : i + 1)])
            return a + (b - a) * (phase - Double(i))
        }

        mutating func next(bank: Bank, motion: Motion) -> Double {
            // Smooth velocity, surface and pitch over a few milliseconds.
            // Snap the last fraction of a fade to zero during a held pen.
            if previous.tangentX != motion.tangentX || previous.tangentY != motion.tangentY {
                if previous.level > 0 && motion.level > 0 {
                    let dot = previous.tangentX * motion.tangentX + previous.tangentY * motion.tangentY
                    turn = max(turn, min(1, max(0, (1 - dot) * 0.72)))
                }
                previous = motion
            }
            // The tip briefly slows on a corner before sweeping out again.
            let target = motion.level * (1 - 0.68 * turn)
            current.level += (target - current.level) * (target < current.level ? 0.009 : 0.0032)
            turn *= 0.9986
            current.blend += (motion.blend - current.blend) * 0.005
            current.rate += (motion.rate - current.rate) * 0.005
            var sample = 0.0
            if age < contactFrames {
                sample = Double(bank.pcm[contact + age]) * hitGain * bank.impact
            }
            if current.level > 0.0001 {
                let a = texture(bank.pcm, bedStart, soft)
                let b = texture(bank.pcm, bedStart + bedFrames, firm)
                let mix = current.blend
                let power = 1 + 1.55 * mix * (1 - mix)
                let onset = min(1, Double(age) / 950)
                sample += (a + (b - a) * mix) * current.level * power * bank.dragGain * onset
                soft += current.rate * variation
                firm += current.rate * (2.026 - variation)
                if soft >= Double(bedFrames) { soft -= Double(bedFrames) }
                if firm >= Double(bedFrames) { firm -= Double(bedFrames) }
            }
            if age < contactFrames { age += 1 }
            // Leave ordinary samples untouched. Round only overlapping peaks.
            let excess = abs(sample) - 24_000
            if excess <= 0 { return sample }
            let limited = 24_000 + 8_000 * excess / (8_000 + excess)
            return sample < 0 ? -limited : limited
        }
    }

    private final class PCMBankCache: @unchecked Sendable {
        static let shared = PCMBankCache()
        private let lock = NSLock()
        private var samplesByKey: [String: [Int16]] = [:]

        func samples(for soundEffectID: String, bundle: Bundle) -> [Int16]? {
            guard let preset = DecorHandwritingSoundCatalog.preset(for: soundEffectID) else {
                return nil
            }
            let key = "\(bundle.bundleURL.path)|\(preset.id)"
            lock.lock()
            if let cached = samplesByKey[key] {
                lock.unlock()
                return cached
            }
            lock.unlock()

            guard let url = DecorHandwritingSoundCatalog.audioURL(for: preset.id, in: bundle),
                  let file = try? AVAudioFile(forReading: url) else {
                return nil
            }
            let format = file.processingFormat
            guard file.length == AVAudioFramePosition(bankFrames),
                  format.sampleRate == Double(sampleRate), format.channelCount == 1 else { return nil }
            let frameCount = AVAudioFrameCount(file.length)
            guard frameCount > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                return nil
            }
            do {
                try file.read(into: buffer)
            } catch {
                return nil
            }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return nil }
            var pcm = [Int16](repeating: 0, count: count)
            if let floatData = buffer.floatChannelData?[0] {
                for i in 0..<count {
                    let clamped = max(-1.0, min(1.0, floatData[i]))
                    pcm[i] = Int16((clamped * 32_767.0).rounded())
                }
            } else if let int16Data = buffer.int16ChannelData?[0] {
                for i in 0..<count {
                    pcm[i] = int16Data[i]
                }
            } else {
                return nil
            }

            lock.lock()
            samplesByKey[key] = pcm
            lock.unlock()
            return pcm
        }
    }

    /// Reuse the drawing's shortened inter-stroke pauses and the same clock
    /// that DecorInkDrawing uses for each replay mode.
    static func strokeSpans(for item: DecorItem, fps: Double) -> [StrokeAudioSpan] {
        guard !item.isHidden, item.opacity > 0.001, item.frameCount > 0, case .drawing(let ink) = item.content else { return [] }
        let drawing = ink.normalized()
        let rate = max(1, fps)
        let limit = Double(item.frameCount) / rate
        let (times, totalMS) = DecorDrawingPlayback.inkTimes(drawing)
        let scale: Double
        switch drawing.playback {
        case .asWritten:
            scale = 0.001 / drawing.speed
        case .fitEntrance:
            // The drawing owns this clock, independent of the exit animation.
            scale = Double(max(1, item.animation.entranceFrames)) / rate / Double(max(1, totalMS))
        case .none:
            guard item.animation.entrance == .writeOn else { return [] }
            let frames = min(max(1, item.animation.entranceFrames), max(1, item.frameCount / 2))
            scale = Double(frames) / rate / Double(max(1, totalMS))
        }

        var spans: [StrokeAudioSpan] = []
        for (index, stroke) in drawing.strokes.enumerated() {
            let clock = times[index]
            guard let first = clock.first, let last = clock.last, let tip = stroke.points.first else { continue }
            let start = Double(first) * scale
            guard start < limit else { break }
            // A tap with no measured duration gets only a contact. Never
            // extend a real short stroke, or let a tap cover the next onset.
            let next = index + 1 < times.count ? times[index + 1].first : nil
            let end = last > first ? Double(last) * scale
                : min(start + 0.044, next.map { Double($0) * scale } ?? limit)
            guard end > start else { continue }
            var profile: [VelocitySample] = []
            profile.reserveCapacity(clock.count)
            for i in clock.indices.dropFirst() where clock[i] > clock[i - 1] {
                let a = stroke.points[i - 1]
                let b = stroke.points[i]
                let elapsed = Double(clock[i] - clock[i - 1]) * scale
                let motion = Motion.writing(
                    dx: (b.x - a.x) * drawing.widthFraction,
                    dy: (b.y - a.y) * drawing.widthFraction / drawing.aspectRatio,
                    seconds: elapsed, force: (a.force + b.force) * 0.5)
                let until = Double(clock[i] - first) * scale
                profile.append(VelocitySample(untilSeconds: until, motion: motion))
                if start + until >= limit { break }
            }
            spans.append(StrokeAudioSpan(
                strokeIndex: index, startSeconds: start, endSeconds: min(limit, end),
                contactForce: tip.force, velocityProfile: profile))
        }
        return spans
    }

    static func totalDuration(of spans: [StrokeAudioSpan]) -> Double {
        spans.last?.endSeconds ?? 0
    }

    /// A turn, a small mark, a dot and a longer sweep. Preview goes through
    /// the same motion and contact code as an actual saved drawing.
    static func previewStrokeSpans() -> [StrokeAudioSpan] {
        let ink = DecorDrawing(strokes: [
            .init(points: [
                .init(x: 0, y: 0.2, timeMS: 0, force: 0.65),
                .init(x: 0.42, y: 0.1, timeMS: 155, force: 0.85),
                .init(x: 0.4, y: 0.68, timeMS: 305, force: 0.45)
            ]),
            .init(points: [
                .init(x: 0.52, y: 0, timeMS: 408, force: 0.84),
                .init(x: 0.54, y: 0.65, timeMS: 545, force: 0.7)
            ]),
            .init(points: [.init(x: 0.72, y: 0.2, timeMS: 686, force: 0.65)]),
            .init(points: [
                .init(x: 0, y: 0.8, timeMS: 850, force: 0.32),
                .init(x: 0.2, y: 0.86, timeMS: 1050, force: 0.56),
                .init(x: 0.8, y: 0.92, timeMS: 1190, force: 0.98),
                .init(x: 1, y: 0.88, timeMS: 1270, force: 0.35)
            ])
        ], aspectRatio: 1.8, playback: .asWritten)
        return strokeSpans(for: DecorItem(
            id: "preview", startFrame: 0, endFrameExclusive: 60, content: .drawing(ink)), fps: 30)
    }

    static func renderStrokeSyncedWAV(
        spans: [StrokeAudioSpan], soundEffectID: String,
        sampleRate: Int = sampleRate, bundle: Bundle = .main
    ) -> Data? {
        guard sampleRate == Self.sampleRate, !spans.isEmpty,
              let bank = Bank(id: soundEffectID, bundle: bundle) else { return nil }
        let rate = Double(sampleRate)
        let duration = totalDuration(of: spans)
        // Validate every span before converting to frames or allocating the WAV.
        guard !Task.isCancelled, duration > 0,
              let total = Int(exactly: ceil(duration * rate)), total <= Int((UInt32.max - 36) / 2),
              spans.allSatisfy({
                  $0.startSeconds >= 0 && $0.startSeconds <= $0.endSeconds && $0.endSeconds <= duration
                      && $0.strokeIndex >= 0 && $0.strokeIndex <= Int.max / 33_689
              }) else { return nil }
        // Render into the final zero-filled payload. Gaps stay silent without a
        // second full-length PCM array or a copy when writing the header.
        var wave = silentWAV(frameCount: total, sampleRate: sampleRate)
        let completed = wave.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) -> Bool in
            for span in spans {
                guard !Task.isCancelled else { return false }
                let start = Int((span.startSeconds * rate).rounded())
                let end = min(total, Int((span.endSeconds * rate).rounded()))
                let count = end - start
                guard count > 1 else { continue }
                var voice = Voice(index: span.strokeIndex, force: span.contactForce)
                let release = Double(min(1_235, max(1, count / 3)))
                var cursor = 0
                for i in 0..<count {
                    if i.isMultiple(of: 4_096), Task.isCancelled { return false }
                    while cursor < span.velocityProfile.count,
                          Double(i) >= span.velocityProfile[cursor].untilSeconds * rate {
                        cursor += 1
                    }
                    let motion = cursor < span.velocityProfile.count ? span.velocityProfile[cursor].motion : .still
                    let sample = voice.next(bank: bank, motion: motion)
                    let envelope = min(1, Double(i) / 16, Double(count - 1 - i) / release)
                    let value = Int16((sample * envelope).rounded()).littleEndian
                    bytes.storeBytes(of: value, toByteOffset: 44 + 2 * (start + i), as: Int16.self)
                }
            }
            return true
        }
        return completed ? wave : nil
    }

    static func cacheKey(item: DecorItem, soundEffectID: String, fps: Double) -> String {
        guard case .drawing(let drawing) = item.content else {
            return "\(item.id)|\(soundEffectID)"
        }
        let d = drawing
        var hasher = Hasher()
        hasher.combine(item.id)
        hasher.combine(item.frameCount)
        hasher.combine(item.animation.entrance.rawValue)
        hasher.combine(item.animation.entranceFrames)
        hasher.combine(soundEffectID)
        hasher.combine(fps)
        hasher.combine(d.playback.rawValue)
        hasher.combine(d.speed)
        hasher.combine(d.aspectRatio)
        hasher.combine(d.widthFraction)
        hasher.combine(d.strokes.count)
        for stroke in d.strokes {
            hasher.combine(stroke.points.count)
            for point in stroke.points {
                hasher.combine(point.x)
                hasher.combine(point.y)
                hasher.combine(point.timeMS)
                hasher.combine(point.force)
            }
        }
        return "\(item.id)|\(soundEffectID)|\(hasher.finalize())"
    }

    private static func silentWAV(frameCount: Int, sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let blockAlign = numChannels * (bitsPerSample / 8)
        let byteRate = UInt32(sampleRate) * UInt32(blockAlign)
        let dataSize = UInt32(frameCount * 2)
        let riffSize = 36 + dataSize

        var data = Data(capacity: 44 + Int(dataSize))
        data.append(contentsOf: "RIFF".utf8)
        data.appendLE(riffSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.appendLE(UInt32(16))
        data.appendLE(UInt16(1)) // PCM
        data.appendLE(numChannels)
        data.appendLE(UInt32(sampleRate))
        data.appendLE(byteRate)
        data.appendLE(blockAlign)
        data.appendLE(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        data.appendLE(dataSize)
        data.count += Int(dataSize)
        return data
    }
}

private extension Data {
    nonisolated mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
