import CTaptionVADRuntime

public enum TaptionVADRuntimeError: Error, Equatable {
    case detectorCreateFailed
    case invalidFrame
}

public enum TaptionVADRuntimeContract {
    public static let supportedSampleRates = [8_000, 16_000, 32_000, 48_000]
    public static let supportedFrameDurationsMilliseconds = [10, 20, 30]
    public static let supportedModes = 0...3
}

/// One pinned libfvad handle that classifies exact PCM Int16 mono frames.
///
/// Audio conversion, frame buffering and segment assembly remain app-owned.
public final class TaptionVADDetector {
    private let handle: UnsafeMutableRawPointer

    public init(sampleRate: Int, mode: Int) throws {
        guard TaptionVADRuntimeContract.supportedSampleRates.contains(sampleRate),
              TaptionVADRuntimeContract.supportedModes.contains(mode),
              let handle = AISSVoiceInputWebRTCVADCreate(Int32(sampleRate), Int32(mode))
        else {
            throw TaptionVADRuntimeError.detectorCreateFailed
        }
        self.handle = handle
    }

    deinit {
        AISSVoiceInputWebRTCVADDestroy(handle)
    }

    public func process(_ samples: [Int16]) throws -> Bool {
        try samples.withUnsafeBufferPointer(process)
    }

    public func process(_ samples: UnsafeBufferPointer<Int16>) throws -> Bool {
        guard !samples.isEmpty,
              let baseAddress = samples.baseAddress
        else {
            throw TaptionVADRuntimeError.invalidFrame
        }
        let result = AISSVoiceInputWebRTCVADProcess(
            handle,
            baseAddress,
            samples.count
        )
        guard result >= 0 else {
            throw TaptionVADRuntimeError.invalidFrame
        }
        return result > 0
    }
}
