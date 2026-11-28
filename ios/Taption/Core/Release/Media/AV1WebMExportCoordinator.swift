#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)

import Foundation
import TaptionAOMCodecs
import TaptionVideoOutputKit
import TaptionWebMCodecs

nonisolated struct AV1WebMVideoFrame: Sendable {
    let yPlane: Data
    let uPlane: Data
    let vPlane: Data
    let yStrideBytes: Int32
    let uStrideBytes: Int32
    let vStrideBytes: Int32
    let timestampNanoseconds: Int64
    let durationNanoseconds: Int64
    let forceKeyFrame: Bool
    let bitDepth: Int

    init(
        yPlane: Data,
        uPlane: Data,
        vPlane: Data,
        yStrideBytes: Int32,
        uStrideBytes: Int32,
        vStrideBytes: Int32,
        timestampNanoseconds: Int64,
        durationNanoseconds: Int64,
        forceKeyFrame: Bool = false,
        bitDepth: Int = 8
    ) {
        self.yPlane = yPlane
        self.uPlane = uPlane
        self.vPlane = vPlane
        self.yStrideBytes = yStrideBytes
        self.uStrideBytes = uStrideBytes
        self.vStrideBytes = vStrideBytes
        self.timestampNanoseconds = timestampNanoseconds
        self.durationNanoseconds = durationNanoseconds
        self.forceKeyFrame = forceKeyFrame
        self.bitDepth = bitDepth
    }
}

nonisolated struct AV1WebMOpusPacket: Sendable {
    let data: Data
    let timestampNanoseconds: Int64
    let discardPaddingNanoseconds: Int64
}

nonisolated struct AV1WebMAudioPCMChunk: Sendable {
    let pcmS16LE: Data
    let frameCount: Int
    let timestampNanoseconds: Int64

    init(pcmS16LE: Data, frameCount: Int, timestampNanoseconds: Int64) {
        self.pcmS16LE = pcmS16LE
        self.frameCount = frameCount
        self.timestampNanoseconds = timestampNanoseconds
    }
}

nonisolated struct AV1WebMOpusTrack: Sendable {
    let codecPrivate: Data
    let channels: Int32
    let sampleRate: Int32
    let packets: [AV1WebMOpusPacket]
}

nonisolated struct AV1WebMExportSegment: Sendable {
    let url: URL
    let startTimestampNanoseconds: Int64
    let frameCount: Int
}

nonisolated struct AV1WebMOpusPacketSpoolHeader: Sendable {
    let channels: Int32
    let sampleRate: Int32
    let codecPrivate: Data
}

nonisolated final class AV1WebMOpusPacketSpoolWriter: @unchecked Sendable {
    private static let magic = Data("TPOPS001".utf8)
    private let handle: FileHandle

    init(url: URL, channels: Int32, sampleRate: Int32, codecPrivate: Data) throws {
        guard channels > 0, sampleRate > 0, codecPrivate.count >= 19,
              codecPrivate.count <= Int(UInt32.max) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus spool header is invalid.")
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: url)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus spool could not be created.")
        }
        handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Self.magic)
        try handle.write(contentsOf: Self.bigEndian(UInt32(channels)))
        try handle.write(contentsOf: Self.bigEndian(UInt32(sampleRate)))
        try handle.write(contentsOf: Self.bigEndian(UInt32(codecPrivate.count)))
        try handle.write(contentsOf: codecPrivate)
    }

    func append(_ packet: AV1WebMOpusPacket) throws {
        guard !packet.data.isEmpty, packet.data.count <= Int(UInt32.max) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus packet is invalid.")
        }
        try handle.write(contentsOf: Self.bigEndian(packet.timestampNanoseconds))
        try handle.write(contentsOf: Self.bigEndian(packet.discardPaddingNanoseconds))
        try handle.write(contentsOf: Self.bigEndian(UInt32(packet.data.count)))
        try handle.write(contentsOf: packet.data)
    }

    func finish() throws {
        try handle.synchronize()
        try handle.close()
    }

    deinit {
        try? handle.close()
    }

    private static func bigEndian(_ value: UInt32) -> Data {
        var value = value.bigEndian
        return withUnsafeBytes(of: &value) { Data($0) }
    }

    private static func bigEndian(_ value: Int64) -> Data {
        var value = value.bigEndian
        return withUnsafeBytes(of: &value) { Data($0) }
    }
}

nonisolated final class AV1WebMOpusPacketSpoolReader: @unchecked Sendable {
    private let handle: FileHandle
    let header: AV1WebMOpusPacketSpoolHeader

    init(url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        let fixedHeader = try Self.readExact(handle, count: 20, allowEOF: false)!
        guard Data(fixedHeader.prefix(8)) == Data("TPOPS001".utf8) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus spool version is unsupported.")
        }
        let channels = Int32(Self.readUInt32(fixedHeader[8..<12]))
        let sampleRate = Int32(Self.readUInt32(fixedHeader[12..<16]))
        let codecPrivateCount = Int(Self.readUInt32(fixedHeader[16..<20]))
        guard channels > 0, sampleRate > 0, (19...1_048_576).contains(codecPrivateCount),
              let codecPrivate = try Self.readExact(handle, count: codecPrivateCount, allowEOF: false) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus spool header is truncated.")
        }
        header = AV1WebMOpusPacketSpoolHeader(
            channels: channels,
            sampleRate: sampleRate,
            codecPrivate: codecPrivate
        )
    }

    func nextPacket() throws -> AV1WebMOpusPacket? {
        guard let record = try Self.readExact(handle, count: 20, allowEOF: true) else { return nil }
        let timestamp = Self.readInt64(record[0..<8])
        let discardPadding = Self.readInt64(record[8..<16])
        let byteCount = Int(Self.readUInt32(record[16..<20]))
        guard byteCount > 0, byteCount <= 1_048_576,
              let data = try Self.readExact(handle, count: byteCount, allowEOF: false) else {
            throw AV1WebMExportError.encoderFailure("A continuous Opus packet record is truncated.")
        }
        return AV1WebMOpusPacket(
            data: data,
            timestampNanoseconds: timestamp,
            discardPaddingNanoseconds: discardPadding
        )
    }

    deinit {
        try? handle.close()
    }

    private static func readExact(
        _ handle: FileHandle,
        count: Int,
        allowEOF: Bool
    ) throws -> Data? {
        var data = Data()
        data.reserveCapacity(count)
        while data.count < count {
            guard let next = try handle.read(upToCount: count - data.count), !next.isEmpty else {
                if allowEOF && data.isEmpty { return nil }
                throw AV1WebMExportError.encoderFailure("The continuous Opus spool ended unexpectedly.")
            }
            data.append(next)
        }
        return data
    }

    private static func readUInt32(_ data: Data.SubSequence) -> UInt32 {
        data.reduce(UInt32.zero) { ($0 << 8) | UInt32($1) }
    }

    private static func readInt64(_ data: Data.SubSequence) -> Int64 {
        Int64(bitPattern: data.reduce(UInt64.zero) { ($0 << 8) | UInt64($1) })
    }
}

/// A bounded async channel for rendered frames. `AsyncThrowingStream`'s yield
/// API can drop when its buffer is full; this channel instead suspends the
/// producer until the encoder consumes a slot, preserving every frame and PTS
/// with a fixed two-frame memory bound.
nonisolated struct AV1WebMVideoFrameStream: AsyncSequence, Sendable {
    typealias Element = AV1WebMVideoFrame
    typealias Failure = Error

    private let storage: Storage

    init(capacity: Int = 2) {
        storage = Storage(capacity: Swift.max(1, capacity))
    }

    func makeAsyncIterator() -> Iterator {
        Iterator(storage: storage)
    }

    func send(_ frame: AV1WebMVideoFrame) async throws {
        try await storage.send(frame)
    }

    func finish() async {
        await storage.finish()
    }

    func finish(throwing error: Error) async {
        await storage.finish(throwing: error)
    }

    struct Iterator: AsyncIteratorProtocol {
        private let storage: Storage

        fileprivate init(storage: Storage) {
            self.storage = storage
        }

        mutating func next() async throws -> AV1WebMVideoFrame? {
            try await storage.next()
        }
    }

    fileprivate actor Storage {
        private let capacity: Int
        private var frames: [AV1WebMVideoFrame] = []
        private var consumer: CheckedContinuation<AV1WebMVideoFrame?, Error>?
        private var producer: CheckedContinuation<Void, Error>?
        private var terminalError: Error?
        private var finished = false

        init(capacity: Int) {
            self.capacity = capacity
        }

        func send(_ frame: AV1WebMVideoFrame) async throws {
            while frames.count >= capacity, !finished {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        producer = continuation
                    }
                } onCancel: {
                    Task { await self.cancel() }
                }
            }
            try Task.checkCancellation()
            if let terminalError {
                throw terminalError
            }
            guard !finished else { throw CancellationError() }
            if let consumer {
                self.consumer = nil
                consumer.resume(returning: frame)
            } else {
                frames.append(frame)
            }
        }

        func next() async throws -> AV1WebMVideoFrame? {
            if !frames.isEmpty {
                let frame = frames.removeFirst()
                resumeProducerIfNeeded()
                return frame
            }
            if let terminalError {
                throw terminalError
            }
            if finished { return nil }
            return try await withCheckedThrowingContinuation { continuation in
                consumer = continuation
            }
        }

        func finish(throwing error: Error? = nil) {
            guard !finished else { return }
            finished = true
            terminalError = error
            if let consumer {
                self.consumer = nil
                if let error {
                    consumer.resume(throwing: error)
                } else {
                    consumer.resume(returning: nil)
                }
            }
            if let producer {
                self.producer = nil
                producer.resume(throwing: error ?? CancellationError())
            }
        }

        private func resumeProducerIfNeeded() {
            guard let producer, !finished, frames.count < capacity else { return }
            self.producer = nil
            producer.resume()
        }

        private func cancel() {
            finish(throwing: CancellationError())
        }
    }
}

nonisolated struct AV1WebMExportRequest: Sendable {
    let outputURL: URL
    let width: Int32
    let height: Int32
    let defaultVideoDurationNanoseconds: Int64
    let av1Request: MediaCodecAV1OutputRequest
    let colorMetadata: MediaCodecAV1ColorMetadata
    let opusCodecPrivate: Data?
    let audioChannels: Int32
    let audioSampleRate: Int32

    init(
        outputURL: URL,
        width: Int32,
        height: Int32,
        defaultVideoDurationNanoseconds: Int64,
        av1Request: MediaCodecAV1OutputRequest,
        colorMetadata: MediaCodecAV1ColorMetadata? = nil,
        opusCodecPrivate: Data? = nil,
        audioChannels: Int32 = 0,
        audioSampleRate: Int32 = 0
    ) {
        self.outputURL = outputURL
        self.width = width
        self.height = height
        self.defaultVideoDurationNanoseconds = defaultVideoDurationNanoseconds
        self.av1Request = av1Request
        self.colorMetadata = colorMetadata ?? av1Request.profile.colorMetadata
        self.opusCodecPrivate = opusCodecPrivate
        self.audioChannels = audioChannels
        self.audioSampleRate = audioSampleRate
    }
}

nonisolated struct AV1WebMExportResult: Sendable {
    let outputURL: URL
    let encodedPacketCount: Int
    let readbackPacketCount: Int
    let hasOpusTrack: Bool
    let readback: AV1WebMReadbackMetadata
    let audioMeasurement: StreamingLoudnessMeasurement?
}

nonisolated struct AV1WebMReadbackMetadata: Equatable, Sendable {
    let bitDepth: Int
    let colorPrimaries: Int
    let transferCharacteristics: Int
    let matrixCoefficients: Int
    let colorRange: Int
}

nonisolated enum AV1WebMExportError: Error, Equatable, LocalizedError {
    case invalidVideoDimensions
    case encoderUnavailable(String)
    case encoderFailure(String)
    case muxerUnavailable(String)
    case muxerFailure(String)
    case outputReadbackFailure(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidVideoDimensions:
            return AppUIStrings.av1WebMExportInvalidVideoDimensionsMessage
        case let .encoderUnavailable(message):
            return AppUIStrings.av1WebMExportEncoderUnavailable(message)
        case let .encoderFailure(message):
            return AppUIStrings.av1WebMExportEncoderFailure(message)
        case let .muxerUnavailable(message):
            return AppUIStrings.av1WebMExportMuxerUnavailable(message)
        case let .muxerFailure(message):
            return AppUIStrings.av1WebMExportMuxerFailure(message)
        case let .outputReadbackFailure(message):
            return AppUIStrings.av1WebMExportOutputReadbackFailure(message)
        case .cancelled:
            return AppUIStrings.av1WebMExportCancelledMessage
        }
    }
}

nonisolated private final class AV1WebMReadbackCounter: @unchecked Sendable {
    var packetCount = 0
    var audioAnalyzer: StreamingLoudnessAnalyzer?
    var audioError: String?

    func append(audio: TaptionWebMAudioView) throws {
        guard audio.frameCount > 0, (1...2).contains(audio.channelCount),
              audio.sampleRate > 0, let samples = audio.interleavedSamples else {
            throw StreamingLoudnessError.invalidPCM
        }
        if audioAnalyzer == nil {
            audioAnalyzer = StreamingLoudnessAnalyzer(
                sampleRate: Int(audio.sampleRate),
                channelCount: Int(audio.channelCount)
            )
        }
        guard audioAnalyzer != nil else { throw StreamingLoudnessError.invalidPCM }
        let count = Int(audio.frameCount) * Int(audio.channelCount) * MemoryLayout<Int16>.size
        guard count <= 16 * 1_024 * 1_024 else { throw StreamingLoudnessError.invalidPCM }
        let pcm = Data(bytes: samples, count: count)
        try audioAnalyzer?.append(interleavedS16LE: pcm)
    }

    func finishAudio() -> StreamingLoudnessMeasurement? {
        audioAnalyzer?.finish()
    }
}

nonisolated private func av1WebMReadbackAudioCallback(
    _ context: UnsafeMutableRawPointer?,
    _ audio: UnsafePointer<TaptionWebMAudioView>?
) -> Int32 {
    guard let context, let audio else { return -1 }
    let counter = Unmanaged<AV1WebMReadbackCounter>.fromOpaque(context).takeUnretainedValue()
    do {
        try counter.append(audio: audio.pointee)
        return 0
    } catch {
        counter.audioError = error.localizedDescription
        return -1
    }
}

nonisolated private final class AV1WebMAssemblyCallbackContext: @unchecked Sendable {
    let muxer: OpaquePointer
    let audioReader: AV1WebMOpusPacketSpoolReader?
    var timestampOffsetNanoseconds: Int64
    var pendingAudioPacket: AV1WebMOpusPacket?
    var packetCount = 0
    var segmentPacketCount = 0
    var isFirstVideoPacket = true
    var errorMessage: String?

    init(
        muxer: OpaquePointer,
        audioReader: AV1WebMOpusPacketSpoolReader?,
        timestampOffsetNanoseconds: Int64
    ) {
        self.muxer = muxer
        self.audioReader = audioReader
        self.timestampOffsetNanoseconds = timestampOffsetNanoseconds
    }

    func beginSegment(at timestampOffsetNanoseconds: Int64) {
        self.timestampOffsetNanoseconds = timestampOffsetNanoseconds
        segmentPacketCount = 0
        isFirstVideoPacket = true
    }

    func appendAudio(through timestampNanoseconds: Int64) throws {
        guard let audioReader else { return }
        while true {
            if pendingAudioPacket == nil {
                pendingAudioPacket = try audioReader.nextPacket()
            }
            guard let packet = pendingAudioPacket,
                  packet.timestampNanoseconds <= timestampNanoseconds else {
                return
            }
            let result = packet.data.withUnsafeBytes { bytes in
                taption_webm_muxer_add_opus_frame(
                    muxer,
                    bytes.bindMemory(to: UInt8.self).baseAddress,
                    bytes.count,
                    packet.timestampNanoseconds,
                    packet.discardPaddingNanoseconds
                )
            }
            guard result == 0 else {
                throw AV1WebMExportError.muxerFailure(String(cString: taption_webm_muxer_last_error(muxer)))
            }
            pendingAudioPacket = nil
        }
    }
}

nonisolated private func av1WebMReadbackPacketCallback(
    _ context: UnsafeMutableRawPointer?,
    _ packet: UnsafePointer<TaptionWebMAV1PacketView>?
) -> Int32 {
    guard let context, let packet, packet.pointee.byteCount > 0 else {
        return -1
    }
    Unmanaged<AV1WebMReadbackCounter>
        .fromOpaque(context)
        .takeUnretainedValue()
        .packetCount += 1
    return 0
}

nonisolated private func av1WebMAssemblyPacketCallback(
    _ contextPointer: UnsafeMutableRawPointer?,
    _ packetPointer: UnsafePointer<TaptionWebMAV1PacketView>?
) -> Int32 {
    guard let contextPointer, let packetPointer else { return -1 }
    let context = Unmanaged<AV1WebMAssemblyCallbackContext>
        .fromOpaque(contextPointer)
        .takeUnretainedValue()
    let packet = packetPointer.pointee
    guard let bytes = packet.bytes, packet.byteCount > 0 else {
        context.errorMessage = "The WebM chunk contains an empty AV1 packet."
        return -1
    }
    let (timestamp, overflow) = packet.timestampNanoseconds.addingReportingOverflow(
        context.timestampOffsetNanoseconds
    )
    guard !overflow, timestamp >= 0 else {
        context.errorMessage = "A WebM chunk timestamp overflowed while assembling."
        return -1
    }
    if context.isFirstVideoPacket {
        guard packet.timestampNanoseconds == 0, packet.keyFrame != 0 else {
            context.errorMessage = "A WebM video chunk does not begin with an independent keyframe."
            return -1
        }
    } else {
        do {
            try context.appendAudio(through: timestamp)
        } catch {
            context.errorMessage = error.localizedDescription
            return -1
        }
    }
    let result = taption_webm_muxer_add_av1_frame(
        context.muxer,
        bytes,
        packet.byteCount,
        timestamp,
        packet.keyFrame
    )
    guard result == 0 else {
        context.errorMessage = String(cString: taption_webm_muxer_last_error(context.muxer))
        return -1
    }
    context.isFirstVideoPacket = false
    context.packetCount += 1
    context.segmentPacketCount += 1
    do {
        try context.appendAudio(through: timestamp)
    } catch {
        context.errorMessage = error.localizedDescription
        return -1
    }
    return 0
}

nonisolated final class AV1WebMExportCoordinator: @unchecked Sendable {
    private static let encoderTimescale: Int64 = 90_000
    private static let nanosecondsPerSecond: Int64 = 1_000_000_000
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    static func encodeOpus(
        audioChunks: AsyncThrowingStream<AV1WebMAudioPCMChunk, Error>,
        channels: Int32,
        bitrateBitsPerSecond: Int32 = 192_000
    ) async throws -> AV1WebMOpusTrack {
        let encoder = try AV1WebMOpusEncoder(
            configuration: .audio(
                channels: channels,
                bitrateBitsPerSecond: bitrateBitsPerSecond
            )
        )
        var packets: [AV1WebMOpusPacket] = []
        for try await chunk in audioChunks {
            try Task.checkCancellation()
            packets.append(contentsOf: try encoder.append(
                pcmS16LE: chunk.pcmS16LE,
                frameCount: chunk.frameCount,
                timestampNanoseconds: chunk.timestampNanoseconds
            ))
        }
        packets.append(contentsOf: try encoder.finish())
        return AV1WebMOpusTrack(
            codecPrivate: encoder.codecPrivate,
            channels: channels,
            sampleRate: 48_000,
            packets: packets
        )
    }

    func export(
        request: AV1WebMExportRequest,
        videoFrames: AsyncThrowingStream<AV1WebMVideoFrame, Error>,
        audioPackets: [AV1WebMOpusPacket] = []
    ) async throws -> AV1WebMExportResult {
        try await exportFrames(
            request: request,
            videoFrames: videoFrames,
            audioPackets: audioPackets
        )
    }

    func export(
        request: AV1WebMExportRequest,
        videoFrames: AV1WebMVideoFrameStream,
        audioPackets: [AV1WebMOpusPacket] = []
    ) async throws -> AV1WebMExportResult {
        try await exportFrames(
            request: request,
            videoFrames: videoFrames,
            audioPackets: audioPackets
        )
    }

    func assemble(
        request: AV1WebMExportRequest,
        segments: [AV1WebMExportSegment],
        opusPacketURL: URL? = nil,
        measureAudioLoudness: Bool = false
    ) throws -> AV1WebMExportResult {
        guard !segments.isEmpty,
              request.width > 0, request.height > 0,
              request.width % 2 == 0, request.height % 2 == 0,
              request.av1Request.rateControl.isValid,
              segments.first?.startTimestampNanoseconds == 0,
              segments.allSatisfy({ $0.frameCount > 0 }) else {
            throw AV1WebMExportError.outputReadbackFailure("The WebM assembly inputs are invalid.")
        }
        let firstAssetURL = segments[0].url
        var firstInfo = TaptionWebMMediaInfo()
        guard let firstDecoder = firstAssetURL.path.withCString({
            taption_webm_decoder_open($0, &firstInfo)
        }) else {
            throw AV1WebMExportError.outputReadbackFailure(
                String(cString: taption_webm_last_open_error())
            )
        }
        taption_webm_decoder_close(firstDecoder)
        let expectedBitDepth = request.av1Request.profile.bitDepth
        guard firstInfo.videoCodec == 1,
              firstInfo.width == Int(request.width),
              firstInfo.height == Int(request.height),
              firstInfo.videoBitDepth == expectedBitDepth,
              firstInfo.videoColorPrimaries == Int(request.colorMetadata.primaries),
              firstInfo.videoTransferCharacteristics == Int(request.colorMetadata.transferCharacteristics),
              firstInfo.videoMatrixCoefficients == Int(request.colorMetadata.matrixCoefficients),
              firstInfo.videoColorRange == 1,
              firstInfo.audioCodec == 0 else {
            throw AV1WebMExportError.outputReadbackFailure("The first video chunk does not match the frozen WebM profile.")
        }

        let audioReader: AV1WebMOpusPacketSpoolReader?
        if let opusPacketURL {
            audioReader = try AV1WebMOpusPacketSpoolReader(url: opusPacketURL)
        } else {
            audioReader = nil
        }
        let resolvedRequest = AV1WebMExportRequest(
            outputURL: request.outputURL,
            width: request.width,
            height: request.height,
            defaultVideoDurationNanoseconds: request.defaultVideoDurationNanoseconds,
            av1Request: request.av1Request,
            colorMetadata: request.colorMetadata,
            opusCodecPrivate: audioReader?.header.codecPrivate,
            audioChannels: audioReader?.header.channels ?? 0,
            audioSampleRate: audioReader?.header.sampleRate ?? 0
        )

        try fileManager.createDirectory(
            at: resolvedRequest.outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? fileManager.removeItem(at: resolvedRequest.outputURL)
        do {
            var encoderConfiguration = makeAOMConfiguration(for: resolvedRequest)
            guard let encoder = withUnsafeMutablePointer(to: &encoderConfiguration, {
                taption_aom_encoder_open($0)
            }) else {
                throw AV1WebMExportError.encoderUnavailable(
                    String(cString: taption_aom_last_open_error())
                )
            }
            defer { taption_aom_encoder_close(encoder) }
            var codecPrivateByteCount = 0
            guard let codecPrivateBytes = taption_aom_encoder_codec_private(
                encoder,
                &codecPrivateByteCount
            ), codecPrivateByteCount > 0 else {
                throw AV1WebMExportError.encoderFailure("libaom did not return the assembly CodecPrivate.")
            }
            let codecPrivate = Data(bytes: codecPrivateBytes, count: codecPrivateByteCount)
            let muxer = try openMuxer(request: resolvedRequest, av1CodecPrivate: codecPrivate)
            defer { taption_webm_muxer_close(muxer) }
            let context = AV1WebMAssemblyCallbackContext(
                muxer: muxer,
                audioReader: audioReader,
                timestampOffsetNanoseconds: 0
            )
            for segment in segments {
                try throwIfCancelled()
                var info = TaptionWebMMediaInfo()
                guard let decoder = segment.url.path.withCString({
                    taption_webm_decoder_open($0, &info)
                }) else {
                    throw AV1WebMExportError.outputReadbackFailure(
                        String(cString: taption_webm_last_open_error())
                    )
                }
                defer { taption_webm_decoder_close(decoder) }
                guard info.videoCodec == 1,
                      info.width == Int(resolvedRequest.width),
                      info.height == Int(resolvedRequest.height),
                      info.videoBitDepth == expectedBitDepth,
                      info.videoColorPrimaries == Int(resolvedRequest.colorMetadata.primaries),
                      info.videoTransferCharacteristics == Int(resolvedRequest.colorMetadata.transferCharacteristics),
                      info.videoMatrixCoefficients == Int(resolvedRequest.colorMetadata.matrixCoefficients),
                      info.videoColorRange == 1,
                      info.audioCodec == 0 else {
                    throw AV1WebMExportError.outputReadbackFailure("A video chunk has an incompatible WebM track.")
                }
                context.beginSegment(at: segment.startTimestampNanoseconds)
                let decodeResult = taption_webm_decoder_decode_av1(
                    decoder,
                    av1WebMAssemblyPacketCallback,
                    nil,
                    Unmanaged.passUnretained(context).toOpaque()
                )
                guard decodeResult == 0, context.errorMessage == nil,
                      context.segmentPacketCount == segment.frameCount else {
                    throw AV1WebMExportError.outputReadbackFailure(
                        context.errorMessage
                            ?? String(cString: taption_webm_decoder_last_error(decoder))
                    )
                }
            }
            try context.appendAudio(through: Int64.max)
            guard taption_webm_muxer_finalize(muxer) == 0 else {
                throw AV1WebMExportError.muxerFailure(String(cString: taption_webm_muxer_last_error(muxer)))
            }
            let readbackResult = try readback(
                outputURL: resolvedRequest.outputURL,
                expectedWidth: Int(resolvedRequest.width),
                expectedHeight: Int(resolvedRequest.height),
                expectedAudio: audioReader != nil,
                measureAudioLoudness: measureAudioLoudness,
                expectedMetadata: resolvedRequest.colorMetadata,
                expectedBitDepth: expectedBitDepth
            )
            let expectedPacketCount = segments.reduce(0) { $0 + $1.frameCount }
            guard context.packetCount == expectedPacketCount,
                  readbackResult.packetCount == expectedPacketCount else {
                throw AV1WebMExportError.outputReadbackFailure("The assembled WebM video packet count is incomplete.")
            }
            return AV1WebMExportResult(
                outputURL: resolvedRequest.outputURL,
                encodedPacketCount: context.packetCount,
                readbackPacketCount: readbackResult.packetCount,
                hasOpusTrack: audioReader != nil,
                readback: readbackResult.metadata,
                audioMeasurement: readbackResult.audioMeasurement
            )
        } catch {
            try? fileManager.removeItem(at: resolvedRequest.outputURL)
            throw error
        }
    }

    private func exportFrames<Frames: AsyncSequence>(
        request: AV1WebMExportRequest,
        videoFrames: Frames,
        audioPackets: [AV1WebMOpusPacket]
    ) async throws -> AV1WebMExportResult
    where Frames.Element == AV1WebMVideoFrame, Frames.Failure == Error {
        guard request.width > 0, request.height > 0,
              request.width % 2 == 0, request.height % 2 == 0 else {
            throw AV1WebMExportError.invalidVideoDimensions
        }
        guard request.av1Request.rateControl.isValid else {
            throw AV1WebMExportError.encoderUnavailable("The rate-control request is invalid.")
        }
        let expectedBitDepth = request.av1Request.profile.bitDepth
        if let opusCodecPrivate = request.opusCodecPrivate {
            guard request.audioChannels > 0, request.audioSampleRate > 0,
                  opusCodecPrivate.count >= 19 else {
                throw AV1WebMExportError.muxerUnavailable("The Opus track configuration is invalid.")
            }
        } else if !audioPackets.isEmpty {
            throw AV1WebMExportError.muxerUnavailable("Opus packets require an OpusHead CodecPrivate.")
        }

        try fileManager.createDirectory(
            at: request.outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? fileManager.removeItem(at: request.outputURL)

        let aomConfiguration = makeAOMConfiguration(for: request)
        var encoderConfiguration = aomConfiguration
        guard let encoder = withUnsafeMutablePointer(to: &encoderConfiguration, {
            taption_aom_encoder_open($0)
        }) else {
            throw AV1WebMExportError.encoderUnavailable(
                String(cString: taption_aom_last_open_error())
            )
        }
        defer { taption_aom_encoder_close(encoder) }

        var codecPrivateByteCount = 0
        guard let codecPrivatePointer = taption_aom_encoder_codec_private(
            encoder,
            &codecPrivateByteCount
        ), codecPrivateByteCount > 0 else {
            throw AV1WebMExportError.encoderFailure("libaom did not return an AV1 CodecPrivate.")
        }
        let codecPrivate = Data(
            bytes: codecPrivatePointer,
            count: codecPrivateByteCount
        )

        let muxer = try openMuxer(
            request: request,
            av1CodecPrivate: codecPrivate
        )
        defer { taption_webm_muxer_close(muxer) }

        var encodedPacketCount = 0
        var nextAudioPacketIndex = 0
        var hasWrittenVideoPacket = false
        do {
        for try await frame in videoFrames {
            try throwIfCancelled()
            guard frame.bitDepth == expectedBitDepth else {
                throw AV1WebMExportError.encoderFailure(
                    "The AV1 frame bit depth does not match the requested output profile."
                )
            }
                guard let encoderTimestamp = Self.encoderTicks(
                    nanoseconds: frame.timestampNanoseconds
                ), let unboundedDuration = Self.encoderTicks(
                    nanoseconds: frame.durationNanoseconds
                ) else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 frame timestamp or duration exceeds the encoder timebase."
                    )
                }
                let encoderDuration = max(1, unboundedDuration)
                let encodeResult = frame.yPlane.withUnsafeBytes { yBytes in
                    frame.uPlane.withUnsafeBytes { uBytes in
                        frame.vPlane.withUnsafeBytes { vBytes in
                            taption_aom_encoder_encode_i420(
                                encoder,
                                yBytes.bindMemory(to: UInt8.self).baseAddress,
                                uBytes.bindMemory(to: UInt8.self).baseAddress,
                                vBytes.bindMemory(to: UInt8.self).baseAddress,
                                frame.yStrideBytes,
                                frame.uStrideBytes,
                                frame.vStrideBytes,
                                encoderTimestamp,
                                encoderDuration,
                                frame.forceKeyFrame ? 1 : 0
                            )
                        }
                    }
                }
                guard encodeResult == 0 else {
                    throw AV1WebMExportError.encoderFailure(
                        String(cString: taption_aom_encoder_last_error(encoder))
                    )
                }
                encodedPacketCount += try drain(
                    encoder: encoder,
                    muxer: muxer,
                    audioPackets: audioPackets,
                    nextAudioPacketIndex: &nextAudioPacketIndex,
                    hasWrittenVideoPacket: &hasWrittenVideoPacket
                )
            }
            while true {
                try throwIfCancelled()
                guard taption_aom_encoder_flush(encoder) == 0 else {
                    throw AV1WebMExportError.encoderFailure(
                        String(cString: taption_aom_encoder_last_error(encoder))
                    )
                }
                let flushedPacketCount = try drain(
                    encoder: encoder,
                    muxer: muxer,
                    audioPackets: audioPackets,
                    nextAudioPacketIndex: &nextAudioPacketIndex,
                    hasWrittenVideoPacket: &hasWrittenVideoPacket
                )
                encodedPacketCount += flushedPacketCount
                if flushedPacketCount == 0 {
                    break
                }
            }
            for packet in audioPackets[nextAudioPacketIndex...] {
                try throwIfCancelled()
                let result = packet.data.withUnsafeBytes { bytes in
                    taption_webm_muxer_add_opus_frame(
                        muxer,
                        bytes.bindMemory(to: UInt8.self).baseAddress,
                        bytes.count,
                        packet.timestampNanoseconds,
                        packet.discardPaddingNanoseconds
                    )
                }
                guard result == 0 else {
                    throw AV1WebMExportError.muxerFailure(
                        String(cString: taption_webm_muxer_last_error(muxer))
                    )
                }
            }
            guard taption_webm_muxer_finalize(muxer) == 0 else {
                throw AV1WebMExportError.muxerFailure(
                    String(cString: taption_webm_muxer_last_error(muxer))
                )
            }
            let readbackResult = try readback(
                outputURL: request.outputURL,
                expectedWidth: Int(request.width),
                expectedHeight: Int(request.height),
                expectedAudio: !audioPackets.isEmpty,
                measureAudioLoudness: false,
                expectedMetadata: request.colorMetadata,
                expectedBitDepth: expectedBitDepth
            )
            return AV1WebMExportResult(
                outputURL: request.outputURL,
                encodedPacketCount: encodedPacketCount,
                readbackPacketCount: readbackResult.packetCount,
                hasOpusTrack: !audioPackets.isEmpty,
                readback: readbackResult.metadata,
                audioMeasurement: readbackResult.audioMeasurement
            )
        } catch {
            try? fileManager.removeItem(at: request.outputURL)
            throw error
        }
    }

    private func makeAOMConfiguration(
        for request: AV1WebMExportRequest
    ) -> TaptionAOMEncoderConfiguration {
        let bitDepth = Int32(request.av1Request.profile.bitDepth)
        let profile: Int32
        switch request.av1Request.profile {
        case .main8Bit420SDR:
            profile = 0
        case .main10Bit420SDR, .main10Bit420HLG, .main10Bit420PQ:
            profile = 0
        case .professional12Bit420:
            profile = 2
        }
        let rateControlMode: Int32
        let bitrate: Int32
        let constantRateFactor: Int32
        switch request.av1Request.rateControl {
        case let .bitrate(bitsPerSecond):
            rateControlMode = 0
            bitrate = Int32(clamping: bitsPerSecond)
            constantRateFactor = 0
        case let .constantRateFactor(value):
            rateControlMode = 1
            bitrate = 0
            constantRateFactor = Int32(value)
        }
        let speed: Int32
        switch request.av1Request.preset {
        case .fast:
            speed = 8
        case .balanced:
            speed = 6
        case .highQuality:
            speed = 4
        }
        return TaptionAOMEncoderConfiguration(
            width: request.width,
            height: request.height,
            timebaseNumerator: 1,
            timebaseDenominator: Int32(Self.encoderTimescale),
            profile: profile,
            bitDepth: bitDepth,
            rateControlMode: rateControlMode,
            targetBitrateBitsPerSecond: bitrate,
            constantRateFactor: constantRateFactor,
            speed: speed,
            colorPrimaries: request.colorMetadata.primaries,
            transferCharacteristics: request.colorMetadata.transferCharacteristics,
            matrixCoefficients: request.colorMetadata.matrixCoefficients,
            colorRange: request.colorMetadata.colorRange
        )
    }

    private func openMuxer(
        request: AV1WebMExportRequest,
        av1CodecPrivate: Data
    ) throws -> OpaquePointer {
        let opusCodecPrivate = request.opusCodecPrivate ?? Data()
        let openedMuxer: OpaquePointer? = request.outputURL.path.withCString { path in
            av1CodecPrivate.withUnsafeBytes { av1Bytes in
                opusCodecPrivate.withUnsafeBytes { opusBytes in
                    var configuration = TaptionWebMMuxerConfiguration(
                        width: request.width,
                        height: request.height,
                        defaultVideoDurationNanoseconds: request.defaultVideoDurationNanoseconds,
                        videoBitDepth: Int32(request.av1Request.profile.bitDepth),
                        videoColorPrimaries: request.colorMetadata.primaries,
                        videoTransferCharacteristics: request.colorMetadata.transferCharacteristics,
                        videoMatrixCoefficients: request.colorMetadata.matrixCoefficients,
                        videoColorRange: 1,
                        av1CodecPrivate: av1Bytes.bindMemory(to: UInt8.self).baseAddress,
                        av1CodecPrivateByteCount: av1Bytes.count,
                        audioChannels: request.audioChannels,
                        audioSampleRate: request.audioSampleRate,
                        opusCodecPrivate: request.opusCodecPrivate == nil
                            ? nil
                            : opusBytes.bindMemory(to: UInt8.self).baseAddress,
                        opusCodecPrivateByteCount: request.opusCodecPrivate == nil
                            ? 0
                            : opusBytes.count
                    )
                    return taption_webm_muxer_open(path, &configuration)
                }
            }
        }
        guard let openedMuxer else {
            throw AV1WebMExportError.muxerUnavailable(
                String(cString: taption_webm_muxer_last_open_error())
            )
        }
        return openedMuxer
    }

    private func drain(
        encoder: OpaquePointer,
        muxer: OpaquePointer,
        audioPackets: [AV1WebMOpusPacket],
        nextAudioPacketIndex: inout Int,
        hasWrittenVideoPacket: inout Bool
    ) throws -> Int {
        var count = 0
        while true {
            var packet = TaptionAOMPacketView()
            let result = taption_aom_encoder_next_packet(encoder, &packet)
            guard result >= 0 else {
                throw AV1WebMExportError.encoderFailure(
                    String(cString: taption_aom_encoder_last_error(encoder))
                )
            }
            if result == 0 {
                return count
            }
            guard let packetTimestampNanoseconds = Self.nanoseconds(
                encoderTicks: packet.timestamp
            ) else {
                throw AV1WebMExportError.encoderFailure(
                    "The encoded AV1 packet timestamp exceeds the WebM timebase."
                )
            }
            if hasWrittenVideoPacket {
                try addAudioPackets(
                    through: packetTimestampNanoseconds,
                    packets: audioPackets,
                    nextIndex: &nextAudioPacketIndex,
                    muxer: muxer
                )
            }
            let addResult = taption_webm_muxer_add_av1_frame(
                muxer,
                packet.bytes,
                packet.byteCount,
                packetTimestampNanoseconds,
                packet.keyFrame
            )
            guard addResult == 0 else {
                throw AV1WebMExportError.muxerFailure(
                    String(cString: taption_webm_muxer_last_error(muxer))
                )
            }
            hasWrittenVideoPacket = true
            try addAudioPackets(
                through: packetTimestampNanoseconds,
                packets: audioPackets,
                nextIndex: &nextAudioPacketIndex,
                muxer: muxer
            )
            count += 1
        }
    }

    private func addAudioPackets(
        through timestamp: Int64,
        packets: [AV1WebMOpusPacket],
        nextIndex: inout Int,
        muxer: OpaquePointer
    ) throws {
        while nextIndex < packets.count,
              packets[nextIndex].timestampNanoseconds <= timestamp {
            let packet = packets[nextIndex]
            let result = packet.data.withUnsafeBytes { bytes in
                taption_webm_muxer_add_opus_frame(
                    muxer,
                    bytes.bindMemory(to: UInt8.self).baseAddress,
                    bytes.count,
                    packet.timestampNanoseconds,
                    packet.discardPaddingNanoseconds
                )
            }
            guard result == 0 else {
                throw AV1WebMExportError.muxerFailure(
                    String(cString: taption_webm_muxer_last_error(muxer))
                )
            }
            nextIndex += 1
        }
    }

    private static func encoderTicks(nanoseconds: Int64) -> Int64? {
        guard nanoseconds >= 0 else { return nil }
        let seconds = nanoseconds / nanosecondsPerSecond
        let remainder = nanoseconds % nanosecondsPerSecond
        let (wholeTicks, wholeOverflow) = seconds.multipliedReportingOverflow(
            by: encoderTimescale
        )
        guard !wholeOverflow else { return nil }
        let fractionalTicks = (
            remainder * encoderTimescale + nanosecondsPerSecond / 2
        ) / nanosecondsPerSecond
        let (ticks, totalOverflow) = wholeTicks.addingReportingOverflow(fractionalTicks)
        return totalOverflow ? nil : ticks
    }

    private static func nanoseconds(encoderTicks: Int64) -> Int64? {
        guard encoderTicks >= 0 else { return nil }
        let seconds = encoderTicks / encoderTimescale
        let remainder = encoderTicks % encoderTimescale
        let (wholeNanoseconds, wholeOverflow) = seconds.multipliedReportingOverflow(
            by: nanosecondsPerSecond
        )
        guard !wholeOverflow else { return nil }
        let fractionalNanoseconds = (
            remainder * nanosecondsPerSecond + encoderTimescale / 2
        ) / encoderTimescale
        let (nanoseconds, totalOverflow) = wholeNanoseconds.addingReportingOverflow(
            fractionalNanoseconds
        )
        return totalOverflow ? nil : nanoseconds
    }

    private func readback(
        outputURL: URL,
        expectedWidth: Int,
        expectedHeight: Int,
        expectedAudio: Bool,
        measureAudioLoudness: Bool,
        expectedMetadata: MediaCodecAV1ColorMetadata,
        expectedBitDepth: Int
    ) throws -> (packetCount: Int, metadata: AV1WebMReadbackMetadata, audioMeasurement: StreamingLoudnessMeasurement?) {
        var mediaInfo = TaptionWebMMediaInfo()
        guard let decoder = outputURL.path.withCString({
            taption_webm_decoder_open($0, &mediaInfo)
        }) else {
            throw AV1WebMExportError.outputReadbackFailure(
                String(cString: taption_webm_last_open_error())
            )
        }
        defer { taption_webm_decoder_close(decoder) }
        guard mediaInfo.videoCodec == 1,
              mediaInfo.width == expectedWidth,
              mediaInfo.height == expectedHeight,
              mediaInfo.videoBitDepth == expectedBitDepth,
              mediaInfo.videoColorPrimaries == Int(expectedMetadata.primaries),
              mediaInfo.videoTransferCharacteristics == Int(expectedMetadata.transferCharacteristics),
              mediaInfo.videoMatrixCoefficients == Int(expectedMetadata.matrixCoefficients),
              mediaInfo.videoColorRange == 1,
              (!expectedAudio || mediaInfo.audioCodec == 1) else {
            throw AV1WebMExportError.outputReadbackFailure(
                "The output track metadata does not match the AV1 WebM contract."
            )
        }
        let counter = AV1WebMReadbackCounter()
        let result = taption_webm_decoder_decode_av1(
            decoder,
            av1WebMReadbackPacketCallback,
            expectedAudio && measureAudioLoudness ? av1WebMReadbackAudioCallback : nil,
            Unmanaged.passUnretained(counter).toOpaque()
        )
        guard result == 0, counter.packetCount > 0, counter.audioError == nil else {
            throw AV1WebMExportError.outputReadbackFailure(
                String(cString: taption_webm_decoder_last_error(decoder))
            )
        }
        return (
            packetCount: counter.packetCount,
            metadata: AV1WebMReadbackMetadata(
                bitDepth: Int(mediaInfo.videoBitDepth),
                colorPrimaries: Int(mediaInfo.videoColorPrimaries),
                transferCharacteristics: Int(mediaInfo.videoTransferCharacteristics),
                matrixCoefficients: Int(mediaInfo.videoMatrixCoefficients),
                colorRange: Int(mediaInfo.videoColorRange)
            ),
            audioMeasurement: counter.finishAudio()
        )
    }

    private func throwIfCancelled() throws {
        if Task.isCancelled {
            throw AV1WebMExportError.cancelled
        }
    }
}

#endif
