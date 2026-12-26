import Foundation

public nonisolated struct StreamingLoudnessMeasurement: Codable, Equatable, Sendable {
    public let integratedLUFS: Double
    public let truePeakDBTP: Double
    public let frameCount: Int64
    public let sampleRate: Int
    public let channelCount: Int

    public init(
        integratedLUFS: Double,
        truePeakDBTP: Double,
        frameCount: Int64,
        sampleRate: Int,
        channelCount: Int
    ) {
        self.integratedLUFS = integratedLUFS
        self.truePeakDBTP = truePeakDBTP
        self.frameCount = frameCount
        self.sampleRate = sampleRate
        self.channelCount = channelCount
    }

    public var isValid: Bool {
        integratedLUFS.isFinite && truePeakDBTP.isFinite
            && frameCount > 0 && sampleRate > 0 && (1...2).contains(channelCount)
    }
}

public nonisolated struct StreamingLoudnessNormalizationPlan: Equatable, Sendable {
    // A 4x Annex-2 meter can under-read a hard-edged transient compared with
    // an independent oversampling meter. The controlled 8/15/19 kHz onset
    // fixtures differed by up to 0.8 dB; reserve 1 dB before the -1 dBTP cap.
    public static let truePeakSafetyReserveDB = 1.0

    public let targetLUFS: Double
    public let maximumTruePeakDBTP: Double
    public let appliedGainDB: Double
    public let targetWasLimitedByTruePeak: Bool

    public static func make(
        measurement: StreamingLoudnessMeasurement,
        targetLUFS: Double,
        maximumTruePeakDBTP: Double = -1
    ) -> StreamingLoudnessNormalizationPlan? {
        guard measurement.isValid,
              targetLUFS.isFinite, (-24 ... -14).contains(targetLUFS),
              maximumTruePeakDBTP.isFinite, (-12 ... 0).contains(maximumTruePeakDBTP) else {
            return nil
        }
        let loudnessGain = targetLUFS - measurement.integratedLUFS
        let peakGain = maximumTruePeakDBTP - measurement.truePeakDBTP - truePeakSafetyReserveDB
        let gain = min(loudnessGain, peakGain)
        guard gain.isFinite, (-96 ... 96).contains(gain) else { return nil }
        return StreamingLoudnessNormalizationPlan(
            targetLUFS: targetLUFS,
            maximumTruePeakDBTP: maximumTruePeakDBTP,
            appliedGainDB: gain,
            targetWasLimitedByTruePeak: peakGain < loudnessGain
        )
    }
}

/// Streaming BS.1770 integrated loudness and 4x true-peak measurement for
/// packed interleaved signed 16-bit PCM. PCM buffering is bounded; the gated
/// block summary grows at ten entries per measured second.
public nonisolated struct StreamingLoudnessAnalyzer: Sendable {
    private static let truePeakTapCount = 12
    // BS.1770-5 Annex 2, 48-order/4-phase FIR example (12 taps per phase).
    // Rows are successive causal taps; columns are the oversampled phases.
    private static let truePeakPolyphaseTaps: [[Double]] = [
        [0.0017089843750, -0.0291748046875, -0.0189208984375, -0.0083007812500],
        [0.0109863281250, 0.0292968750000, 0.0330810546875, 0.0148925781250],
        [-0.0196533203125, -0.0517578125000, -0.0582275390625, -0.0266113281250],
        [0.0332031250000, 0.0891113281250, 0.1015625000000, 0.0476074218750],
        [-0.0594482421875, -0.1665039062500, -0.2003173828125, -0.1022949218750],
        [0.1373291015625, 0.4650878906250, 0.7797851562500, 0.9721679687500],
        [0.9721679687500, 0.7797851562500, 0.4650878906250, 0.1373291015625],
        [-0.1022949218750, -0.2003173828125, -0.1665039062500, -0.0594482421875],
        [0.0476074218750, 0.1015625000000, 0.0891113281250, 0.0332031250000],
        [-0.0266113281250, -0.0582275390625, -0.0517578125000, -0.0196533203125],
        [0.0148925781250, 0.0330810546875, 0.0292968750000, 0.0109863281250],
        [-0.0083007812500, -0.0189208984375, -0.0291748046875, 0.0017089843750]
    ]
    private struct Biquad {
        let b0: Double
        let b1: Double
        let b2: Double
        let a1: Double
        let a2: Double
        var x1 = 0.0
        var x2 = 0.0
        var y1 = 0.0
        var y2 = 0.0

        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }

    private let sampleRate: Int
    private let channelCount: Int
    private let windowFrames: Int
    private let hopFrames: Int
    private var shelfFilters: [Biquad]
    private var highPassFilters: [Biquad]
    private var windowEnergy: [[Double]]
    private var windowEnergySums: [Double]
    private var energyCursor = 0
    private var framesSinceHop = 0
    private var blockPowers: [Double] = []
    private var frameCount: Int64 = 0
    private var truePeakHistory: [[Double]]
    private var truePeakCursor: [Int]
    private let truePeakCoefficients: [[Double]]
    private var peakLinear = 0.0
    private var hasFinished = false

    public init?(sampleRate: Int, channelCount: Int) {
        guard (8_000 ... 192_000).contains(sampleRate), (1...2).contains(channelCount) else {
            return nil
        }
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        windowFrames = max(1, Int((Double(sampleRate) * 0.4).rounded()))
        hopFrames = max(1, Int((Double(sampleRate) * 0.1).rounded()))
        // Burned video output is fixed at 48 kHz. Use the published BS.1770
        // reference coefficients there; an RBJ shelf approximation shifts a
        // 1 kHz reference signal by roughly 0.24 LU.
        let shelf: Biquad
        let highPass: Biquad
        if sampleRate == 48_000 {
            shelf = Biquad(
                b0: 1.53512485958697, b1: -2.69169618940638,
                b2: 1.19839281085285, a1: -1.69065929318241,
                a2: 0.73248077421585
            )
            highPass = Biquad(
                b0: 1, b1: -2, b2: 1,
                a1: -1.99004745483398, a2: 0.99007225036621
            )
        } else {
            shelf = Self.highShelf(
                sampleRate: Double(sampleRate),
                frequency: 1_681.974450955533,
                gainDB: 3.999843853973347,
                q: 0.7071752369554196
            )
            highPass = Self.highPass(
                sampleRate: Double(sampleRate),
                frequency: 38.13547087602444,
                q: 0.5003270373238773
            )
        }
        shelfFilters = Array(repeating: shelf, count: channelCount)
        highPassFilters = Array(repeating: highPass, count: channelCount)
        windowEnergy = Array(repeating: Array(repeating: 0, count: windowFrames), count: channelCount)
        windowEnergySums = Array(repeating: 0, count: channelCount)
        // Mirror each fixed-size ring so all 12 taps can be read contiguously.
        // Silence primes the FIR before the first sample.
        truePeakHistory = Array(
            repeating: Array(repeating: 0, count: 2 * Self.truePeakTapCount),
            count: channelCount
        )
        truePeakCursor = Array(repeating: 0, count: channelCount)
        truePeakCoefficients = (0..<4).map { phase in
            Self.truePeakPolyphaseTaps.map { $0[phase] }
        }
    }

    public mutating func append(interleavedS16LE data: Data) throws {
        guard !hasFinished else { throw StreamingLoudnessError.alreadyFinished }
        let bytesPerFrame = channelCount * MemoryLayout<Int16>.size
        guard !data.isEmpty, data.count.isMultiple(of: bytesPerFrame) else {
            throw StreamingLoudnessError.invalidPCM
        }
        try data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { throw StreamingLoudnessError.invalidPCM }
            let frameTotal = data.count / bytesPerFrame
            for frame in 0..<frameTotal {
                for channel in 0..<channelCount {
                    let offset = (frame * channelCount + channel) * MemoryLayout<Int16>.size
                    let raw = base.loadUnaligned(fromByteOffset: offset, as: Int16.self)
                    let sample = Double(Int16(littleEndian: raw)) / 32_768.0
                    let filtered = highPassFilters[channel].process(shelfFilters[channel].process(sample))
                    let energy = filtered * filtered
                    windowEnergySums[channel] += energy - windowEnergy[channel][energyCursor]
                    windowEnergy[channel][energyCursor] = energy

                    appendTruePeakSample(sample, channel: channel)
                }
                frameCount += 1
                energyCursor = (energyCursor + 1) % windowFrames
                framesSinceHop += 1
                if frameCount >= Int64(windowFrames), framesSinceHop >= hopFrames {
                    blockPowers.append(windowEnergySums.reduce(0, +) / Double(windowFrames))
                    framesSinceHop = 0
                }
            }
        }
    }

    public mutating func finish() -> StreamingLoudnessMeasurement? {
        guard !hasFinished else { return nil }
        hasFinished = true
        guard frameCount > 0 else { return nil }
        for _ in 0..<(Self.truePeakTapCount - 1) {
            for channel in 0..<channelCount {
                appendTruePeakSample(0, channel: channel)
            }
        }
        if frameCount < Int64(windowFrames) {
            let available = Double(frameCount)
            blockPowers.append(windowEnergySums.reduce(0, +) / available)
        } else if framesSinceHop > 0 {
            // Keep a non-silent tail shorter than the 100 ms hop observable.
            blockPowers.append(windowEnergySums.reduce(0, +) / Double(windowFrames))
        }
        let absoluteGate = blockPowers.filter { Self.loudness(forPower: $0) >= -70 }
        guard !absoluteGate.isEmpty else { return nil }
        let absoluteMean = absoluteGate.reduce(0, +) / Double(absoluteGate.count)
        let relativeThreshold = Self.loudness(forPower: absoluteMean) - 10
        let gated = absoluteGate.filter { Self.loudness(forPower: $0) >= relativeThreshold }
        guard !gated.isEmpty else { return nil }
        let integrated = Self.loudness(forPower: gated.reduce(0, +) / Double(gated.count))
        guard integrated.isFinite, peakLinear > 0 else { return nil }
        return StreamingLoudnessMeasurement(
            integratedLUFS: integrated,
            truePeakDBTP: 20 * log10(peakLinear),
            frameCount: frameCount,
            sampleRate: sampleRate,
            channelCount: channelCount
        )
    }

    private static func loudness(forPower power: Double) -> Double {
        guard power > 0, power.isFinite else { return -.infinity }
        return -0.691 + 10 * log10(power)
    }

    private mutating func appendTruePeakSample(_ sample: Double, channel: Int) {
        peakLinear = max(peakLinear, abs(sample))
        let cursor = truePeakCursor[channel]
        truePeakHistory[channel][cursor] = sample
        truePeakHistory[channel][cursor + Self.truePeakTapCount] = sample
        truePeakCursor[channel] = cursor + 1 == Self.truePeakTapCount ? 0 : cursor + 1
        for phase in 0..<4 {
            peakLinear = max(peakLinear, abs(interpolatedPeak(
                truePeakHistory[channel], newestIndex: cursor + Self.truePeakTapCount, phase: phase
            )))
        }
    }

    private static func highShelf(
        sampleRate: Double,
        frequency: Double,
        gainDB: Double,
        q: Double
    ) -> Biquad {
        let a = pow(10, gainDB / 40)
        let omega = 2 * Double.pi * frequency / sampleRate
        let cosine = cos(omega)
        let alpha = sin(omega) / (2 * q)
        let rootA = sqrt(a)
        let b0 = a * ((a + 1) + (a - 1) * cosine + 2 * rootA * alpha)
        let b1 = -2 * a * ((a - 1) + (a + 1) * cosine)
        let b2 = a * ((a + 1) + (a - 1) * cosine - 2 * rootA * alpha)
        let a0 = (a + 1) - (a - 1) * cosine + 2 * rootA * alpha
        let a1 = 2 * ((a - 1) - (a + 1) * cosine)
        let a2 = (a + 1) - (a - 1) * cosine - 2 * rootA * alpha
        return Biquad(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    private static func highPass(sampleRate: Double, frequency: Double, q: Double) -> Biquad {
        let omega = 2 * Double.pi * frequency / sampleRate
        let cosine = cos(omega)
        let alpha = sin(omega) / (2 * q)
        let a0 = 1 + alpha
        return Biquad(
            b0: ((1 + cosine) / 2) / a0,
            b1: (-(1 + cosine)) / a0,
            b2: ((1 + cosine) / 2) / a0,
            a1: (-2 * cosine) / a0,
            a2: (1 - alpha) / a0
        )
    }

    private func interpolatedPeak(_ samples: [Double], newestIndex: Int, phase: Int) -> Double {
        let coefficients = truePeakCoefficients[phase]
        var value = 0.0
        for index in 0..<Self.truePeakTapCount {
            value += samples[newestIndex - index] * coefficients[index]
        }
        return value
    }
}

public nonisolated enum StreamingLoudnessError: Error, Equatable {
    case invalidPCM
    case alreadyFinished
    case gainWouldClip
}

public nonisolated enum StreamingPCMUniformGain {
    public static func apply(decibels: Double, toInterleavedS16LE data: inout Data) throws {
        guard decibels.isFinite, decibels >= -96, decibels <= 96,
              data.count.isMultiple(of: MemoryLayout<Int16>.size) else {
            throw StreamingLoudnessError.invalidPCM
        }
        let scalar = pow(10, decibels / 20)
        let byteCount = data.count
        try data.withUnsafeMutableBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            for offset in stride(from: 0, to: byteCount, by: MemoryLayout<Int16>.size) {
                let stored = base.loadUnaligned(fromByteOffset: offset, as: Int16.self)
                let sample = Double(Int16(littleEndian: stored)) * scalar
                let roundedSample = sample.rounded()
                guard (-32_768 ... 32_767).contains(roundedSample) else {
                    throw StreamingLoudnessError.gainWouldClip
                }
                let rounded = Int16(roundedSample)
                base.storeBytes(of: rounded.littleEndian, toByteOffset: offset, as: Int16.self)
            }
        }
    }
}
