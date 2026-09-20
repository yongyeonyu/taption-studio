import Accelerate
import Foundation

/// STFT-based sub-band noise gate for Taption Clear Voice.
///
/// It replaces the broadband time-domain gate with per-bin, minima-following
/// noise-floor tracking and a soft spectral gate, which suppresses stationary
/// noise (fan, wind, room hum) far better while keeping musical noise down via
/// a gain floor and time smoothing. The gate decision is weighted toward the
/// 300-3400 Hz speech band so recognition-relevant energy is preserved, and a
/// bounded voice-band emphasis lifts intelligibility without ringing.
///
/// It is deterministic, processes each channel independently, and reconstructs
/// exactly `frameCount` samples per channel via COLA overlap-add, so it never
/// changes the source frame/channel truth. Returns `nil` when the input is too
/// short or the sample rate does not admit a stable transform, so the caller
/// keeps its time-domain fallback.
nonisolated enum TaptionClearVoiceSpectralGate {
    /// Gain floor (~-12 dB): the strongest suppression still lets this fraction
    /// of a gated bin through, which is what keeps the residual natural instead
    /// of producing musical-noise artifacts.
    private static let gainFloor = 0.25
    private static let speechBandLowHz = 300.0
    private static let speechBandHighHz = 3400.0
    /// Voice-band emphasis is capped at +3 dB regardless of the speech level.
    private static let maxEmphasis = 1.4125 // 10^(3/20)

    static func process(
        _ source: AudioEnhancementPCM,
        noiseStrength: Double,
        speechGain: Double,
        run: AudioEnhancementRunToken,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> [Int16]? {
        let channelCount = source.channelCount
        let frameCount = source.frameCount
        let sampleRate = source.sampleRate
        // hop = 10 ms; FFT size = next power of two >= 2*hop, 50% overlap.
        let hop = sampleRate / 100
        guard hop > 0, frameCount >= hop * 2, channelCount > 0 else { return nil }
        let fftSize = nextPowerOfTwo(hop * 2)
        let log2n = vDSP_Length(log2(Double(fftSize)).rounded())
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return nil
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        let binCount = fftSize / 2
        let window = hannWindow(fftSize)
        // COLA normalization for a Hann window at 50% overlap.
        var normalization = [Double](repeating: 0, count: fftSize)
        for start in stride(from: 0, to: fftSize, by: hop) {
            for i in 0..<fftSize where start + i < fftSize {
                normalization[start + i] += window[start + i] * window[start + i]
            }
        }

        let lowBin = max(1, Int((speechBandLowHz / Double(sampleRate)) * Double(fftSize)))
        let highBin = min(binCount - 1, Int((speechBandHighHz / Double(sampleRate)) * Double(fftSize)))
        let clampedSpeechGain = min(maxEmphasis, max(1, speechGain))

        var interleaved = source.interleavedSamples
        let hops = (frameCount + hop - 1) / hop

        for channel in 0..<channelCount {
            try run.check()
            var signal = [Double](repeating: 0, count: frameCount)
            for frame in 0..<frameCount {
                signal[frame] = Double(interleaved[frame * channelCount + channel]) / 32_768.0
            }
            var output = [Double](repeating: 0, count: frameCount)
            var noiseFloor = [Double](repeating: 1e-6, count: binCount)
            var smoothedGain = [Double](repeating: 1, count: binCount)

            var real = [Float](repeating: 0, count: fftSize)
            var imag = [Float](repeating: 0, count: fftSize)
            var windowed = [Float](repeating: 0, count: fftSize)

            for hopIndex in 0..<hops {
                if hopIndex.isMultiple(of: 16) { try run.check() }
                let start = hopIndex * hop
                for i in 0..<fftSize {
                    let idx = start + i
                    windowed[i] = idx < frameCount ? Float(signal[idx] * window[i]) : 0
                }
                real.withUnsafeMutableBufferPointer { realPtr in
                    imag.withUnsafeMutableBufferPointer { imagPtr in
                        var split = DSPSplitComplex(
                            realp: realPtr.baseAddress!,
                            imagp: imagPtr.baseAddress!
                        )
                        windowed.withUnsafeBufferPointer { winPtr in
                            winPtr.baseAddress!.withMemoryRebound(
                                to: DSPComplex.self,
                                capacity: fftSize / 2
                            ) { complexPtr in
                                vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(fftSize / 2))
                            }
                        }
                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))

                        // Per-bin magnitude, floor tracking and soft gate.
                        for bin in 1..<binCount {
                            let re = Double(realPtr[bin])
                            let im = Double(imagPtr[bin])
                            let magnitude = sqrt(re * re + im * im)
                            if magnitude < noiseFloor[bin] * 2.5 {
                                noiseFloor[bin] = min(1e3, noiseFloor[bin] * 0.95 + magnitude * 0.05)
                            } else {
                                noiseFloor[bin] = max(1e-6, noiseFloor[bin] * 0.999)
                            }
                            let threshold = noiseFloor[bin] * (1.5 + 4 * noiseStrength)
                            let ratio = magnitude / max(threshold, 1e-9)
                            let target = ratio >= 1
                                ? 1.0
                                : max(gainFloor, gainFloor + (1 - gainFloor) * ratio)
                            // Time smoothing to suppress musical noise.
                            smoothedGain[bin] = smoothedGain[bin] * 0.6 + target * 0.4
                            var gain = smoothedGain[bin]
                            if bin >= lowBin && bin <= highBin {
                                gain *= clampedSpeechGain
                            }
                            realPtr[bin] = Float(re * gain)
                            imagPtr[bin] = Float(im * gain)
                        }
                        // DC and Nyquist (packed in realp[0]/imagp[0]) pass through.

                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(kFFTDirection_Inverse))
                    }
                }
                // zrip inverse is scaled by 2*fftSize; undo and overlap-add.
                let scale = 1.0 / Double(2 * fftSize)
                var time = [Float](repeating: 0, count: fftSize)
                real.withUnsafeMutableBufferPointer { realPtr in
                    imag.withUnsafeMutableBufferPointer { imagPtr in
                        var split = DSPSplitComplex(
                            realp: realPtr.baseAddress!,
                            imagp: imagPtr.baseAddress!
                        )
                        time.withUnsafeMutableBufferPointer { timePtr in
                            timePtr.baseAddress!.withMemoryRebound(
                                to: DSPComplex.self,
                                capacity: fftSize / 2
                            ) { complexPtr in
                                vDSP_ztoc(&split, 1, complexPtr, 2, vDSP_Length(fftSize / 2))
                            }
                        }
                    }
                }
                for i in 0..<fftSize {
                    let idx = start + i
                    guard idx < frameCount, normalization[i] > 1e-9 else { continue }
                    output[idx] += Double(time[i]) * scale * window[i] / normalization[i]
                }
                onProgress?(AudioEnhancementProgress(
                    processedFrameCount: min(hops, hopIndex + 1),
                    totalFrameCount: hops,
                    fractionComplete: min(1, Double(start + fftSize) / Double(frameCount))
                ))
            }

            for frame in 0..<frameCount {
                let value = max(-0.98, min(0.98, output[frame]))
                interleaved[frame * channelCount + channel] = Int16((value * 32_767.0).rounded())
            }
        }

        onProgress?(AudioEnhancementProgress(
            processedFrameCount: hops,
            totalFrameCount: hops,
            fractionComplete: 1
        ))
        return interleaved
    }

    private static func nextPowerOfTwo(_ value: Int) -> Int {
        var result = 1
        while result < value { result <<= 1 }
        return result
    }

    private static func hannWindow(_ size: Int) -> [Double] {
        guard size > 1 else { return [Double](repeating: 1, count: max(1, size)) }
        var window = [Double](repeating: 0, count: size)
        for i in 0..<size {
            window[i] = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(size - 1))
        }
        return window
    }
}
