#if canImport(TaptionWebMCodecs)

import Foundation
import TaptionWebMCodecs

nonisolated struct AV1WebMOpusEncoderConfiguration: Sendable {
    let channels: Int32
    let sampleRate: Int32
    let application: Int32
    let bitrateBitsPerSecond: Int32
    let frameDurationMilliseconds: Int32

    static func audio(
        channels: Int32,
        bitrateBitsPerSecond: Int32 = 192_000
    ) -> Self {
        Self(
            channels: channels,
            sampleRate: 48_000,
            application: 2_049,
            bitrateBitsPerSecond: bitrateBitsPerSecond,
            frameDurationMilliseconds: 20
        )
    }
}

nonisolated final class AV1WebMOpusEncoder: @unchecked Sendable {
    private let handle: OpaquePointer
    private let channels: Int

    init(configuration: AV1WebMOpusEncoderConfiguration) throws {
        var cConfiguration = TaptionOpusEncoderConfiguration(
            channels: configuration.channels,
            sampleRate: configuration.sampleRate,
            application: configuration.application,
            bitrateBitsPerSecond: configuration.bitrateBitsPerSecond,
            frameDurationMilliseconds: configuration.frameDurationMilliseconds
        )
        guard let handle = withUnsafeMutablePointer(to: &cConfiguration, {
            taption_opus_encoder_open($0)
        }) else {
            throw AV1WebMExportError.encoderUnavailable(
                String(cString: taption_opus_encoder_last_open_error())
            )
        }
        self.handle = handle
        self.channels = Int(configuration.channels)
    }

    deinit {
        taption_opus_encoder_close(handle)
    }

    var codecPrivate: Data {
        var byteCount = 0
        guard let bytes = taption_opus_encoder_codec_private(handle, &byteCount),
              byteCount > 0 else {
            return Data()
        }
        return Data(bytes: bytes, count: byteCount)
    }

    func append(
        pcmS16LE: Data,
        frameCount: Int,
        timestampNanoseconds: Int64
    ) throws -> [AV1WebMOpusPacket] {
        guard frameCount > 0,
              pcmS16LE.count == frameCount * channels * MemoryLayout<Int16>.size else {
            throw AV1WebMExportError.encoderFailure("The Opus PCM frame payload is invalid.")
        }
        let result = pcmS16LE.withUnsafeBytes { bytes in
            taption_opus_encoder_encode_s16(
                handle,
                bytes.bindMemory(to: Int16.self).baseAddress,
                Int32(frameCount),
                timestampNanoseconds
            )
        }
        guard result == 0 else { throw lastError() }
        return try drain()
    }

    func finish() throws -> [AV1WebMOpusPacket] {
        guard taption_opus_encoder_flush(handle) == 0 else {
            throw lastError()
        }
        return try drain()
    }

    private func drain() throws -> [AV1WebMOpusPacket] {
        var packets: [AV1WebMOpusPacket] = []
        while true {
            var packet = TaptionOpusPacketView()
            let result = taption_opus_encoder_next_packet(handle, &packet)
            guard result >= 0 else { throw lastError() }
            guard result > 0 else { return packets }
            guard let bytes = packet.bytes, packet.byteCount > 0 else {
                throw AV1WebMExportError.encoderFailure("libopus returned an empty packet.")
            }
            packets.append(
                AV1WebMOpusPacket(
                    data: Data(bytes: bytes, count: packet.byteCount),
                    timestampNanoseconds: packet.timestampNanoseconds,
                    discardPaddingNanoseconds: packet.discardPaddingNanoseconds
                )
            )
        }
    }

    private func lastError() -> AV1WebMExportError {
        .encoderFailure(String(cString: taption_opus_encoder_last_error(handle)))
    }
}

#endif
