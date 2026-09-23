import Accelerate
import Foundation

/// Applies WebRTC APM's smoothed magnitude reduction to the original phase.
///
/// APM's native output can rotate speech phase, especially for high-SNR fan
/// noise. This bounded STFT keeps the useful per-bin attenuation while
/// reconstructing from the dry signal's complex spectrum. Reads are limited to
/// one FFT window and writes to one finalized hop, so memory does not grow with
/// media duration.
nonisolated enum WebRTCPhasePreservingPostprocessor {
    static let fftSize = 1_024
    static let hopSize = 256

    static func processFrames(
        sampleRate: Int,
        channelCount: Int,
        frameCount: Int,
        wetMix: Double,
        speechGain: Double,
        run: AudioEnhancementRunToken,
        readDryChannel: (Range<Int>, Int) throws -> [Int16],
        readWetChannel: (Range<Int>, Int) throws -> [Int16],
        writeChannel: (Int, Int, [Int16]) throws -> Void,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws {
        guard [16_000, 32_000, 48_000].contains(sampleRate),
              channelCount > 0, frameCount > 0,
              wetMix.isFinite, (0...1).contains(wetMix),
              speechGain.isFinite, speechGain > 0 else {
            throw AudioEnhancementError.invalidSampleCount
        }

        let log2n = vDSP_Length(log2(Double(fftSize)).rounded())
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            throw AudioEnhancementError.outputWriteFailed
        }
        defer { vDSP_destroy_fftsetup(setup) }

        let padding = fftSize / 2
        let extendedLength = frameCount + padding * 2
        let remainder = (extendedLength - fftSize) % hopSize
        let rightPadding = (hopSize - remainder) % hopSize
        let transformCount = (extendedLength + rightPadding - fftSize) / hopSize + 1
        let outputStart = padding
        let outputEnd = padding + frameCount
        let binCount = fftSize / 2 + 1
        let window = periodicHannWindow()

        for channel in 0..<channelCount {
            try run.check()
            var dryFrame = [Float](repeating: 0, count: fftSize)
            var wetFrame = [Float](repeating: 0, count: fftSize)
            var dryReal = [Float](repeating: 0, count: fftSize / 2)
            var dryImag = [Float](repeating: 0, count: fftSize / 2)
            var wetReal = [Float](repeating: 0, count: fftSize / 2)
            var wetImag = [Float](repeating: 0, count: fftSize / 2)
            var timeDomain = [Float](repeating: 0, count: fftSize)
            var rawMask = [Float](repeating: 0, count: binCount)
            var frequencySmoothed = [Float](repeating: 0, count: binCount)
            var previousMask = [Float](repeating: 0, count: binCount)
            var overlap = [Double](repeating: 0, count: fftSize)
            var weights = [Double](repeating: 0, count: fftSize)

            for transformIndex in 0..<transformCount {
                try run.check()
                let start = transformIndex * hopSize
                let sourceStart = start - padding
                let sourceRange = max(0, sourceStart)..<min(frameCount, sourceStart + fftSize)
                let drySamples = try readDryChannel(sourceRange, channel)
                let wetSamples = try readWetChannel(sourceRange, channel)
                guard drySamples.count == sourceRange.count,
                      wetSamples.count == sourceRange.count else {
                    throw AudioEnhancementError.sourceReadFailed
                }

                dryFrame.withUnsafeMutableBufferPointer { buffer in
                    vDSP_vclr(buffer.baseAddress!, 1, vDSP_Length(buffer.count))
                }
                wetFrame.withUnsafeMutableBufferPointer { buffer in
                    vDSP_vclr(buffer.baseAddress!, 1, vDSP_Length(buffer.count))
                }
                for index in 0..<fftSize {
                    let sourceIndex = start + index - padding
                    guard sourceRange.contains(sourceIndex) else { continue }
                    let local = sourceIndex - sourceRange.lowerBound
                    dryFrame[index] = Float(drySamples[local]) / 32_768 * window[index]
                    wetFrame[index] = Float(wetSamples[local]) / 32_768 * window[index]
                }

                forwardRealFFT(dryFrame, real: &dryReal, imag: &dryImag,
                               setup: setup, log2n: log2n)
                forwardRealFFT(wetFrame, real: &wetReal, imag: &wetImag,
                               setup: setup, log2n: log2n)

                for bin in 0..<binCount {
                    let dryMagnitude = packedMagnitude(real: dryReal, imag: dryImag, bin: bin)
                    let wetMagnitude = packedMagnitude(real: wetReal, imag: wetImag, bin: bin)
                    rawMask[bin] = min(1, max(0.05, wetMagnitude / (dryMagnitude + 1e-6)))
                }
                for bin in 0..<binCount {
                    var sum: Float = 0
                    for offset in -2...2 {
                        sum += rawMask[reflected(bin + offset, count: binCount)]
                    }
                    frequencySmoothed[bin] = sum / 5
                }
                if transformIndex == 0 {
                    previousMask = frequencySmoothed
                } else {
                    for bin in 0..<binCount {
                        previousMask[bin] = 0.6 * previousMask[bin] + 0.4 * frequencySmoothed[bin]
                    }
                }

                // vDSP's real FFT packs DC in real[0] and Nyquist in imag[0].
                dryReal[0] *= previousMask[0]
                dryImag[0] *= previousMask[fftSize / 2]
                for bin in 1..<(fftSize / 2) {
                    dryReal[bin] *= previousMask[bin]
                    dryImag[bin] *= previousMask[bin]
                }
                inverseRealFFT(real: &dryReal, imag: &dryImag, output: &timeDomain,
                               setup: setup, log2n: log2n)

                for index in 0..<fftSize {
                    let extendedIndex = start + index
                    guard extendedIndex < extendedLength + rightPadding else { continue }
                    let slot = extendedIndex % fftSize
                    overlap[slot] += Double(timeDomain[index]) * Double(window[index])
                    weights[slot] += Double(window[index]) * Double(window[index])
                }

                let finalizedStart = start
                let finalizedEnd = min(start + hopSize, outputEnd)
                if finalizedEnd > max(finalizedStart, outputStart) {
                    let keepStart = max(finalizedStart, outputStart)
                    let sourceOffset = keepStart - outputStart
                    let filtered = try finalizedSamples(
                        start: keepStart, end: finalizedEnd,
                        overlap: &overlap, weights: &weights
                    )
                    let mixed = try mix(
                        filtered: filtered, start: sourceOffset, channel: channel,
                        wetMix: wetMix, speechGain: speechGain,
                        readDryChannel: readDryChannel
                    )
                    try writeChannel(sourceOffset, channel, mixed)
                    let completed = sourceOffset + mixed.count
                    if shouldReportProgress(completed: completed, frameCount: frameCount) {
                        reportProgress(channel: channel, completed: completed,
                                       channelCount: channelCount, frameCount: frameCount,
                                       onProgress: onProgress)
                    }
                } else {
                    clearSlots(start: finalizedStart,
                               end: min(start + hopSize, extendedLength + rightPadding),
                               overlap: &overlap, weights: &weights)
                }
            }

            let tailStart = max(outputStart, (transformCount - 1) * hopSize + hopSize)
            if outputEnd > tailStart {
                try run.check()
                let sourceOffset = tailStart - outputStart
                let filtered = try finalizedSamples(
                    start: tailStart, end: outputEnd,
                    overlap: &overlap, weights: &weights
                )
                let mixed = try mix(
                    filtered: filtered, start: sourceOffset, channel: channel,
                    wetMix: wetMix, speechGain: speechGain,
                    readDryChannel: readDryChannel
                )
                try writeChannel(sourceOffset, channel, mixed)
                reportProgress(channel: channel, completed: frameCount,
                               channelCount: channelCount, frameCount: frameCount,
                               onProgress: onProgress)
            }
        }
        try run.check()
        let totalFrameCount = frameCount * channelCount
        onProgress?(.init(processedFrameCount: totalFrameCount, totalFrameCount: totalFrameCount,
                          fractionComplete: 1))
    }

    private static func mix(
        filtered: [Float], start: Int, channel: Int,
        wetMix: Double, speechGain: Double,
        readDryChannel: (Range<Int>, Int) throws -> [Int16]
    ) throws -> [Int16] {
        let dry = try readDryChannel(start..<(start + filtered.count), channel)
        guard dry.count == filtered.count else { throw AudioEnhancementError.sourceReadFailed }
        return filtered.indices.map { index in
            let dryValue = Double(dry[index]) / 32_768
            let sample = (dryValue * (1 - wetMix) + Double(filtered[index]) * wetMix) * speechGain
            return Int16(max(Double(Int16.min), min(Double(Int16.max), sample * 32_768)).rounded())
        }
    }

    private static func reportProgress(
        channel: Int, completed: Int, channelCount: Int, frameCount: Int,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)?
    ) {
        let total = frameCount * channelCount
        let value = channel * frameCount + completed
        onProgress?(.init(processedFrameCount: value, totalFrameCount: total,
                          fractionComplete: Double(value) / Double(total)))
    }

    private static func shouldReportProgress(completed: Int, frameCount: Int) -> Bool {
        guard completed < frameCount else { return true }
        let hopCount = (frameCount + hopSize - 1) / hopSize
        let reportEvery = max(1, hopCount / 100)
        return (completed / hopSize).isMultiple(of: reportEvery)
    }

    private static func periodicHannWindow() -> [Float] {
        (0..<fftSize).map {
            Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(fftSize)))
        }
    }

    private static func forwardRealFFT(
        _ frame: [Float], real: inout [Float], imag: inout [Float],
        setup: FFTSetup, log2n: vDSP_Length
    ) {
        frame.withUnsafeBufferPointer { framePointer in
            real.withUnsafeMutableBufferPointer { realPointer in
                imag.withUnsafeMutableBufferPointer { imagPointer in
                    var split = DSPSplitComplex(realp: realPointer.baseAddress!,
                                                imagp: imagPointer.baseAddress!)
                    framePointer.baseAddress!.withMemoryRebound(
                        to: DSPComplex.self, capacity: fftSize / 2
                    ) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(fftSize / 2))
                    }
                    vDSP_fft_zrip(setup, &split, 1, log2n,
                                  FFTDirection(kFFTDirection_Forward))
                }
            }
        }
    }

    private static func inverseRealFFT(
        real: inout [Float], imag: inout [Float], output: inout [Float],
        setup: FFTSetup, log2n: vDSP_Length
    ) {
        real.withUnsafeMutableBufferPointer { realPointer in
            imag.withUnsafeMutableBufferPointer { imagPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!,
                                            imagp: imagPointer.baseAddress!)
                vDSP_fft_zrip(setup, &split, 1, log2n,
                              FFTDirection(kFFTDirection_Inverse))
                output.withUnsafeMutableBufferPointer { outputPointer in
                    outputPointer.baseAddress!.withMemoryRebound(
                        to: DSPComplex.self, capacity: fftSize / 2
                    ) {
                        vDSP_ztoc(&split, 1, $0, 2, vDSP_Length(fftSize / 2))
                    }
                }
            }
        }
        var scale = Float(1.0 / Double(2 * fftSize))
        vDSP_vsmul(output, 1, &scale, &output, 1, vDSP_Length(fftSize))
    }

    private static func packedMagnitude(real: [Float], imag: [Float], bin: Int) -> Float {
        if bin == fftSize / 2 { return abs(imag[0]) }
        let realValue = real[bin]
        let imaginaryValue = bin == 0 ? 0 : imag[bin]
        return sqrt(realValue * realValue + imaginaryValue * imaginaryValue)
    }

    private static func reflected(_ index: Int, count: Int) -> Int {
        var value = index
        while value < 0 || value >= count {
            if value < 0 { value = -value }
            if value >= count { value = 2 * count - 2 - value }
        }
        return value
    }

    private static func clearSlots(
        start: Int, end: Int,
        overlap: inout [Double], weights: inout [Double]
    ) {
        guard end > start else { return }
        for index in start..<end {
            let slot = index % fftSize
            overlap[slot] = 0
            weights[slot] = 0
        }
    }

    private static func finalizedSamples(
        start: Int, end: Int,
        overlap: inout [Double], weights: inout [Double]
    ) throws -> [Float] {
        guard end > start, end - start <= hopSize else {
            throw AudioEnhancementError.outputWriteFailed
        }
        var result = [Float](repeating: 0, count: end - start)
        for index in start..<end {
            let slot = index % fftSize
            result[index - start] = Float(weights[slot] > 1e-12 ? overlap[slot] / weights[slot] : 0)
            overlap[slot] = 0
            weights[slot] = 0
        }
        return result
    }
}
