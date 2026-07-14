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

        let totalCount = pendingSamples.count + samples.count
        let completeCount = (totalCount / samplesPerFrame) * samplesPerFrame
        guard completeCount > 0 else {
            pendingSamples.append(contentsOf: samples)
            return []
        }

        let remainderCount = totalCount - completeCount
        var output: [Int16]
        if pendingSamples.isEmpty {
            // No carry-over: reuse the input buffer (a single copy-on-write) and split off
            // the sub-frame remainder instead of allocating a separate prefix array.
            output = samples
            if remainderCount > 0 {
                pendingSamples.append(contentsOf: samples.suffix(remainderCount))
                output.removeLast(remainderCount)
            }
        } else {
            // Carry-over: stitch the retained tail onto only the consumed prefix of the new
            // samples, avoiding a full copy of the input into pendingSamples first.
            let consumed = completeCount - pendingSamples.count
            output = pendingSamples
            output.reserveCapacity(completeCount)
            output.append(contentsOf: samples.prefix(consumed))
            pendingSamples.removeAll(keepingCapacity: true)
            if remainderCount > 0 {
                pendingSamples.append(contentsOf: samples.suffix(remainderCount))
            }
        }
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
        var output = try suppressor.append(samples)
        let tail = try suppressor.finalize()
        if !tail.isEmpty {
            output.append(contentsOf: tail)
        }
        return output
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
