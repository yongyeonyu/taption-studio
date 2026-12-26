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
    static let minimumDotDurationSeconds = 0.055
    static let attackFadeSeconds = 0.008
    static let releaseFadeSeconds = 0.018

    nonisolated struct VelocitySample: Equatable, Sendable {
        let fraction: Double
        let gain: Float
    }

    nonisolated struct StrokeAudioSpan: Equatable, Sendable {
        let strokeIndex: Int
        let startSeconds: Double
        let endSeconds: Double
        let velocityProfile: [VelocitySample]

        var durationSeconds: Double {
            max(0, endSeconds - startSeconds)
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

    /// Computes exact per-stroke audio spans aligned 1-to-1 with
    /// `DecorDrawingPlayback.inkTimes(_:)` and `DecorInkDrawing.draw(...)`.
    /// Pen-lift pauses between strokes are left strictly absent (pure silence).
    static func strokeSpans(for item: DecorItem, fps: Double) -> [StrokeAudioSpan] {
        guard !item.isHidden,
              item.frameCount > 0,
              case .drawing(let rawDrawing) = item.content else {
            return []
        }
        let drawing = rawDrawing.normalized()
        guard !drawing.strokes.isEmpty else { return [] }
        let rate = max(1, fps)
        let itemDurationSeconds = Double(item.frameCount) / rate
        let (times, totalMS) = DecorDrawingPlayback.inkTimes(drawing)

        let effectiveEntranceFrames = min(
            max(1, item.animation.entranceFrames),
            max(1, item.frameCount / 2)
        )
        let scaleSecondsPerMS: Double
        switch drawing.playback {
        case .asWritten:
            scaleSecondsPerMS = 1.0 / (1_000.0 * drawing.speed)
        case .fitEntrance:
            let entranceSeconds = Double(effectiveEntranceFrames) / rate
            scaleSecondsPerMS = totalMS > 0 ? entranceSeconds / Double(totalMS) : 0
        case .none:
            guard item.animation.entrance == .writeOn else {
                return []
            }
            let entranceSeconds = Double(effectiveEntranceFrames) / rate
            scaleSecondsPerMS = totalMS > 0 ? entranceSeconds / Double(totalMS) : 0
        }

        var spans: [StrokeAudioSpan] = []
        spans.reserveCapacity(drawing.strokes.count)
        for (index, stroke) in drawing.strokes.enumerated() {
            guard index < times.count else { break }
            let strokeTimes = times[index]
            guard let firstMS = strokeTimes.first, let lastMS = strokeTimes.last else {
                continue
            }
            let rawStart = Double(firstMS) * scaleSecondsPerMS
            var rawEnd = Double(lastMS) * scaleSecondsPerMS
            if rawEnd - rawStart < 0.045 {
                rawEnd = rawStart + minimumDotDurationSeconds
            }
            guard rawStart < itemDurationSeconds else { continue }
            let clampedStart = max(0, rawStart)
            let clampedEnd = min(itemDurationSeconds, rawEnd)
            guard clampedEnd > clampedStart + 0.005 else { continue }

            let profile = buildVelocityProfile(
                stroke: stroke,
                strokeTimes: strokeTimes,
                aspectRatio: drawing.aspectRatio
            )
            spans.append(StrokeAudioSpan(
                strokeIndex: index,
                startSeconds: clampedStart,
                endSeconds: clampedEnd,
                velocityProfile: profile
            ))
        }
        return spans
    }

    /// Total duration covering the end of the last active stroke.
    static func totalDuration(of spans: [StrokeAudioSpan]) -> Double {
        spans.map(\.endSeconds).max() ?? 0
    }

    /// Realistic 3-stroke preview pattern (with crisp pen-lift silence gaps)
    /// used in handwriting settings preview.
    static func previewStrokeSpans() -> [StrokeAudioSpan] {
        [
            StrokeAudioSpan(
                strokeIndex: 0,
                startSeconds: 0.00,
                endSeconds: 0.22,
                velocityProfile: [
                    .init(fraction: 0.0, gain: 0.72),
                    .init(fraction: 0.45, gain: 0.96),
                    .init(fraction: 1.0, gain: 0.74),
                ]
            ),
            StrokeAudioSpan(
                strokeIndex: 1,
                startSeconds: 0.33,
                endSeconds: 0.66,
                velocityProfile: [
                    .init(fraction: 0.0, gain: 0.62),
                    .init(fraction: 0.5, gain: 0.86),
                    .init(fraction: 1.0, gain: 0.58),
                ]
            ),
            StrokeAudioSpan(
                strokeIndex: 2,
                startSeconds: 0.76,
                endSeconds: 1.02,
                velocityProfile: [
                    .init(fraction: 0.0, gain: 0.75),
                    .init(fraction: 0.4, gain: 1.00),
                    .init(fraction: 1.0, gain: 0.68),
                ]
            ),
        ]
    }

    /// Renders a stroke-synchronized 44.1 kHz mono 16-bit PCM WAV buffer where
    /// audio plays strictly during active strokes and is exact zero between them.
    static func renderStrokeSyncedWAV(
        spans: [StrokeAudioSpan],
        soundEffectID: String,
        sampleRate: Int = sampleRate,
        bundle: Bundle = .main
    ) -> Data? {
        guard !spans.isEmpty,
              let bank = PCMBankCache.shared.samples(for: soundEffectID, bundle: bundle),
              bank.count > 128 else {
            return nil
        }
        let duration = totalDuration(of: spans)
        guard duration > 0.005 else { return nil }
        let totalSamples = max(1, Int(ceil(duration * Double(sampleRate))))
        var output = [Int16](repeating: 0, count: totalSamples)
        let attackSamples = max(1, Int(Double(sampleRate) * attackFadeSeconds))
        let releaseSamples = max(1, Int(Double(sampleRate) * releaseFadeSeconds))
        let bankCount = bank.count

        for span in spans {
            let startIdx = max(0, min(totalSamples, Int((span.startSeconds * Double(sampleRate)).rounded())))
            let endIdx = max(startIdx, min(totalSamples, Int((span.endSeconds * Double(sampleRate)).rounded())))
            let length = endIdx - startIdx
            guard length > 0 else { continue }

            // Vary starting offset per stroke so consecutive strokes sound natural.
            let baseOffset = (span.strokeIndex * 19_123) % bankCount
            let effectiveAttack = min(attackSamples, max(1, length / 3))
            let effectiveRelease = min(releaseSamples, max(1, length / 3))

            for local in 0..<length {
                let fraction = length > 1 ? Double(local) / Double(length - 1) : 0
                let velocityGain = interpolateGain(profile: span.velocityProfile, at: fraction)
                var envelope: Double = 1.0
                if local < effectiveAttack {
                    envelope = Double(local + 1) / Double(effectiveAttack)
                } else if local >= length - effectiveRelease {
                    envelope = Double(length - local) / Double(effectiveRelease)
                }
                let srcSample = Double(bank[(baseOffset + local) % bankCount])
                let mixed = Double(output[startIdx + local]) + srcSample * Double(velocityGain) * envelope
                output[startIdx + local] = Int16(max(-32_767.0, min(32_767.0, mixed.rounded())))
            }
        }
        return encodeWAV(pcm: output, sampleRate: sampleRate)
    }

    static func cacheKey(item: DecorItem, soundEffectID: String, fps: Double) -> String {
        guard case .drawing(let drawing) = item.content else {
            return "\(item.id)|\(soundEffectID)"
        }
        let d = drawing.normalized()
        var hasher = Hasher()
        hasher.combine(item.id)
        hasher.combine(item.frameCount)
        hasher.combine(item.animation.entrance.rawValue)
        hasher.combine(item.animation.entranceFrames)
        hasher.combine(soundEffectID)
        hasher.combine(Int((fps * 1_000).rounded()))
        hasher.combine(d.playback.rawValue)
        hasher.combine(d.speed)
        hasher.combine(d.aspectRatio)
        hasher.combine(d.strokes.count)
        for stroke in d.strokes {
            hasher.combine(stroke.points.count)
            if let first = stroke.points.first {
                hasher.combine(first.x)
                hasher.combine(first.y)
                hasher.combine(first.timeMS)
                hasher.combine(first.force)
            }
            if let last = stroke.points.last {
                hasher.combine(last.x)
                hasher.combine(last.y)
                hasher.combine(last.timeMS)
                hasher.combine(last.force)
            }
        }
        return "\(item.id)|\(soundEffectID)|\(hasher.finalize())"
    }

    // MARK: - Helpers

    private static func buildVelocityProfile(
        stroke: DecorDrawing.Stroke,
        strokeTimes: [Int],
        aspectRatio: Double
    ) -> [VelocitySample] {
        guard stroke.points.count >= 2, strokeTimes.count == stroke.points.count else {
            let force = stroke.points.first?.force ?? 1.0
            let gain = Float(0.65 + 0.30 * max(0, min(1, force)))
            return [.init(fraction: 0, gain: gain), .init(fraction: 1, gain: gain)]
        }
        let totalMS = max(1, (strokeTimes.last ?? 0) - (strokeTimes.first ?? 0))
        let firstMS = strokeTimes[0]
        let aspect = max(0.05, aspectRatio)
        var rawSamples: [VelocitySample] = []
        rawSamples.reserveCapacity(stroke.points.count - 1)
        for i in 1..<stroke.points.count {
            let p0 = stroke.points[i - 1]
            let p1 = stroke.points[i]
            let dtSec = max(0.004, Double(strokeTimes[i] - strokeTimes[i - 1]) / 1_000.0)
            let dx = (p1.x - p0.x) * aspect
            let dy = p1.y - p0.y
            let speed = hypot(dx, dy) / dtSec // normalized units / sec
            // Fast sweeps (~2.5+/s) approach 1.0; slow curves (~0.3/s) sit ~0.46.
            let speedFactor = max(0.0, min(1.0, (speed - 0.15) / 2.2))
            let pressureFactor = 0.72 + 0.28 * max(0.0, min(1.0, p1.force))
            let gain = Float(max(0.42, min(1.0, (0.42 + 0.58 * speedFactor) * pressureFactor)))
            let fraction = Double(strokeTimes[i] - firstMS) / Double(totalMS)
            rawSamples.append(VelocitySample(fraction: max(0, min(1, fraction)), gain: gain))
        }
        // Smooth velocity curve lightly (3-tap moving average) to avoid zipper noise.
        var smoothed = rawSamples
        if rawSamples.count >= 3 {
            for i in 1..<(rawSamples.count - 1) {
                let avg = (rawSamples[i - 1].gain + rawSamples[i].gain * 2 + rawSamples[i + 1].gain) * 0.25
                smoothed[i] = VelocitySample(fraction: rawSamples[i].fraction, gain: avg)
            }
        }
        var result: [VelocitySample] = [VelocitySample(fraction: 0, gain: smoothed.first?.gain ?? 0.7)]
        result.append(contentsOf: smoothed)
        if result.last?.fraction ?? 0 < 1 {
            result.append(VelocitySample(fraction: 1, gain: smoothed.last?.gain ?? 0.7))
        }
        return result
    }

    private static func interpolateGain(profile: [VelocitySample], at fraction: Double) -> Float {
        guard !profile.isEmpty else { return 0.75 }
        guard fraction > profile[0].fraction else { return profile[0].gain }
        for i in 1..<profile.count {
            let prev = profile[i - 1]
            let next = profile[i]
            if fraction <= next.fraction {
                let span = next.fraction - prev.fraction
                guard span > 1e-6 else { return next.gain }
                let t = Float((fraction - prev.fraction) / span)
                return prev.gain + (next.gain - prev.gain) * t
            }
        }
        return profile.last?.gain ?? 0.75
    }

    private static func encodeWAV(pcm: [Int16], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let blockAlign = numChannels * (bitsPerSample / 8)
        let byteRate = UInt32(sampleRate) * UInt32(blockAlign)
        let dataSize = UInt32(pcm.count * 2)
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
        pcm.withUnsafeBufferPointer { buffer in
            if let base = buffer.baseAddress {
                data.append(UnsafeBufferPointer(start: UnsafeRawPointer(base).assumingMemoryBound(to: UInt8.self), count: Int(dataSize)))
            }
        }
        return data
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
