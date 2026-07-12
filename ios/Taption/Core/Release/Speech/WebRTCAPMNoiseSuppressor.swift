import Foundation

enum WebRTCAPMNoiseSuppressorError: Error, Equatable {
    case unsupportedSampleRate(Int)
    case initializationFailed
    case processingFailed(Int32)
}

/// Stateful 10 ms mono PCM adapter for WebRTC APM noise suppression.
/// Echo cancellation and both automatic gain controllers are disabled in the C++ bridge.
final class WebRTCAPMNoiseSuppressor {
    enum Level: Int32, Sendable {
        case low = 0
        case moderate = 1
        case high = 2
        case veryHigh = 3
    }

    static let defaultLevel: Level = .moderate

    let sampleRate: Int
    let samplesPerFrame: Int

    private let handle: TaptionWebRTCAPMHandle
    private var pendingSamples: [Int16] = []

    init(sampleRate: Int, level: Level = defaultLevel) throws {
        guard [16_000, 32_000, 48_000].contains(sampleRate) else {
            throw WebRTCAPMNoiseSuppressorError.unsupportedSampleRate(sampleRate)
        }
        guard let handle = taption_webrtc_apm_create(Int32(sampleRate), level.rawValue) else {
            throw WebRTCAPMNoiseSuppressorError.initializationFailed
        }
        let frameCount = Int(taption_webrtc_apm_samples_per_frame(handle))
        guard frameCount == sampleRate / 100 else {
            taption_webrtc_apm_destroy(handle)
            throw WebRTCAPMNoiseSuppressorError.initializationFailed
        }
        self.sampleRate = sampleRate
        self.samplesPerFrame = frameCount
        self.handle = handle
        pendingSamples.reserveCapacity(frameCount)
    }

    deinit {
        taption_webrtc_apm_destroy(handle)
    }

    func append(_ samples: [Int16]) throws -> [Int16] {
        guard !samples.isEmpty else { return [] }

        pendingSamples.append(contentsOf: samples)
        let completeCount = (pendingSamples.count / samplesPerFrame) * samplesPerFrame
        guard completeCount > 0 else { return [] }

        var output = Array(pendingSamples.prefix(completeCount))
        pendingSamples.removeFirst(completeCount)
        try processCompleteFrames(&output)
        return output
    }

    func finalize() throws -> [Int16] {
        guard !pendingSamples.isEmpty else { return [] }

        let originalCount = pendingSamples.count
        var finalFrame = pendingSamples
        finalFrame.append(contentsOf: repeatElement(0, count: samplesPerFrame - originalCount))
        pendingSamples.removeAll(keepingCapacity: true)
        try processCompleteFrames(&finalFrame)
        return Array(finalFrame.prefix(originalCount))
    }

    static func process(
        _ samples: [Int16],
        sampleRate: Int,
        level: Level = defaultLevel
    ) throws -> [Int16] {
        let suppressor = try WebRTCAPMNoiseSuppressor(sampleRate: sampleRate, level: level)
        return try suppressor.append(samples) + suppressor.finalize()
    }

    private func processCompleteFrames(_ samples: inout [Int16]) throws {
        guard samples.count.isMultiple(of: samplesPerFrame) else {
            throw WebRTCAPMNoiseSuppressorError.processingFailed(-1)
        }
        for offset in stride(from: 0, to: samples.count, by: samplesPerFrame) {
            let status = samples.withUnsafeMutableBufferPointer { buffer -> Int32 in
                guard let baseAddress = buffer.baseAddress else { return -1 }
                return taption_webrtc_apm_process_10ms(
                    handle,
                    baseAddress.advanced(by: offset),
                    samplesPerFrame
                )
            }
            guard status == 0 else {
                throw WebRTCAPMNoiseSuppressorError.processingFailed(status)
            }
        }
    }
}
