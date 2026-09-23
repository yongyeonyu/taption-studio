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
        var result = source.interleavedSamples
        guard try processFrames(
            sampleRate: source.sampleRate, channelCount: source.channelCount,
            frameCount: source.frameCount, noiseStrength: noiseStrength, speechGain: speechGain,
            run: run, readChannel: { range, channel in
                range.map { source.interleavedSamples[$0 * source.channelCount + channel] }
            }, writeChannel: { start, channel, samples in
                for (offset, value) in samples.enumerated() {
                    result[(start + offset) * source.channelCount + channel] = value
                }
            }, onProgress: onProgress
        ) else { return nil }
        return result
    }

    /// The caller supplies bounded windows and consumes finalized hops. All FFT,
    /// overlap and noise-estimator state survives for the complete channel.
    static func processFrames(
        sampleRate: Int, channelCount: Int, frameCount: Int,
        noiseStrength: Double, speechGain: Double, run: AudioEnhancementRunToken,
        readChannel: (Range<Int>, Int) throws -> [Int16],
        writeChannel: (Int, Int, [Int16]) throws -> Void,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> Bool {
        // hop = 10 ms; the power-of-two FFT overlaps by slightly more than 50%.
        let hop = sampleRate / 100
        guard hop > 0, frameCount >= hop * 2, channelCount > 0 else { return false }
        let fftSize = nextPowerOfTwo(hop * 2)
        let log2n = vDSP_Length(log2(Double(fftSize)).rounded())
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return false
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        let binCount = fftSize / 2
        let window = hannWindow(fftSize)
        let lowBin = max(1, Int((speechBandLowHz / Double(sampleRate)) * Double(fftSize)))
        let highBin = min(binCount - 1, Int((speechBandHighHz / Double(sampleRate)) * Double(fftSize)))
        let clampedSpeechGain = min(maxEmphasis, max(1, speechGain))

        let hops = (frameCount + hop - 1) / hop

        for channel in 0..<channelCount {
            try run.check()
            // Only unfinished overlap samples are retained; memory is independent of duration.
            var output = [Double](repeating: 0, count: fftSize)
            var weights = [Double](repeating: 0, count: fftSize)
            var noiseFloor = [Double](repeating: 1e-6, count: binCount)
            var averagedMagnitude = [Double](repeating: 0, count: binCount)
            var smoothedGain = [Double](repeating: 1, count: binCount)

            var real = [Float](repeating: 0, count: fftSize)
            var imag = [Float](repeating: 0, count: fftSize)
            var windowed = [Float](repeating: 0, count: fftSize)
            var time = [Float](repeating: 0, count: fftSize)

            let leadingHops = (fftSize - 1) / hop
            for hopIndex in -leadingHops..<hops {
                if hopIndex.isMultiple(of: 16) { try run.check() }
                let start = hopIndex * hop
                let lower = max(0, start)
                let upper = min(start + fftSize, frameCount)
                let sourceWindow = try readChannel(lower..<upper, channel)
                guard sourceWindow.count == upper - lower else { throw AudioEnhancementError.sourceReadFailed }
                for i in 0..<fftSize {
                    let idx = start + i
                    windowed[i] = idx >= 0 && idx < frameCount
                        ? Float(Double(sourceWindow[idx - lower]) / 32_768.0 * window[i]) : 0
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
                            if hopIndex == 0 {
                                noiseFloor[bin] = max(1e-6, magnitude)
                                averagedMagnitude[bin] = magnitude
                            } else if hopIndex > 0 {
                                // Individual FFT bins fluctuate near zero even in steady
                                // broadband noise. Track their smoothed magnitude so random
                                // troughs do not collapse the estimate; retain the speech guard.
                                averagedMagnitude[bin] = 0.8 * averagedMagnitude[bin] + 0.2 * magnitude
                                if averagedMagnitude[bin] < noiseFloor[bin] * 1.5 {
                                    let rate = averagedMagnitude[bin] < noiseFloor[bin] ? 0.05 : 0.005
                                    noiseFloor[bin] = max(1e-6, noiseFloor[bin] * (1 - rate) + averagedMagnitude[bin] * rate)
                                }
                            }
                            let threshold = noiseFloor[bin] * (1.5 + 4 * noiseStrength)
                            let ratio = magnitude / max(threshold, 1e-9)
                            let target = noiseStrength == 0 || hopIndex < 0 || ratio >= 1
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
                    guard idx >= 0, idx < frameCount else { continue }
                    let slot = idx % fftSize
                    output[slot] += Double(time[i]) * scale * window[i]
                    weights[slot] += window[i] * window[i]
                }
                // A later window cannot contribute before start + hop.
                if start >= 0 {
                    var finalized: [Int16] = []
                    finalized.reserveCapacity(hop)
                    for idx in start..<min(start + hop, frameCount) {
                        let slot = idx % fftSize
                        let sample = weights[slot] > 1e-9 ? output[slot] / weights[slot] : 0
                        let value = max(-0.98, min(0.98, sample))
                        finalized.append(Int16((value * 32_768.0).rounded()))
                        output[slot] = 0
                        weights[slot] = 0
                    }
                    try writeChannel(start, channel, finalized)
                    if hopIndex.isMultiple(of: max(1, hops / 100)) || hopIndex == hops - 1 {
                        let completed = channel * hops + hopIndex + 1
                        onProgress?(AudioEnhancementProgress(
                            processedFrameCount: completed / channelCount,
                            totalFrameCount: hops,
                            fractionComplete: Double(completed) / Double(channelCount * hops)
                        ))
                    }
                }
            }
        }

        onProgress?(AudioEnhancementProgress(
            processedFrameCount: hops,
            totalFrameCount: hops,
            fractionComplete: 1
        ))
        try run.check()
        return true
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
