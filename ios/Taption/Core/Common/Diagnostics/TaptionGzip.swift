import Compression
import Foundation

/// Minimal gzip (RFC 1952) encoder so diagnostics log packages can be saved
/// compressed. Apple's `COMPRESSION_ZLIB` buffer API emits a raw DEFLATE stream
/// (RFC 1951), which is exactly the gzip payload — this wraps it with the gzip
/// header + CRC32/ISIZE trailer so the output is a standard `.gz` any `gunzip`
/// reads. Nonisolated + pure (no Date/random) so it is safe from any context.
nonisolated enum TaptionGzip {
    /// Returns the gzip-compressed bytes of `data`, or nil if DEFLATE failed
    /// (callers fall back to writing the plain payload).
    static func compressed(_ data: Data) -> Data? {
        guard let deflated = rawDeflate(data) else {
            return nil
        }
        var out = Data()
        // gzip header: magic (1f 8b), CM=deflate (08), FLG=0, MTIME=0 (unknown),
        // XFL=0, OS=255 (unknown).
        out.append(contentsOf: [0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff])
        out.append(deflated)
        appendLittleEndianUInt32(crc32(data), to: &out)
        appendLittleEndianUInt32(UInt32(truncatingIfNeeded: data.count), to: &out)
        return out
    }

    /// Inflates gzip bytes produced by `compressed(_:)` back to the original data.
    /// Assumes the simple header this encoder writes (FLG=0, no extra fields).
    static func decompressed(_ data: Data) -> Data? {
        guard data.count >= 18,
              data[data.startIndex] == 0x1f,
              data[data.startIndex + 1] == 0x8b,
              data[data.startIndex + 2] == 0x08 else {
            return nil
        }
        let bodyStart = data.startIndex + 10
        let bodyEnd = data.endIndex - 8
        let expectedSize = Int(littleEndianUInt32(in: data, at: data.endIndex - 4))
        guard bodyEnd >= bodyStart else {
            return nil
        }
        if expectedSize == 0 {
            return Data()
        }
        return rawInflate(Data(data[bodyStart..<bodyEnd]), expectedSize: expectedSize)
    }

    private static func rawInflate(_ deflated: Data, expectedSize: Int) -> Data? {
        let capacity = max(expectedSize, 1)
        var destination = Data(count: capacity)
        let written = destination.withUnsafeMutableBytes { destinationRaw -> Int in
            deflated.withUnsafeBytes { sourceRaw -> Int in
                guard let destinationBase = destinationRaw.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = sourceRaw.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    destinationBase, capacity,
                    sourceBase, deflated.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written > 0 else {
            return nil
        }
        return destination.prefix(written)
    }

    private static func littleEndianUInt32(in data: Data, at index: Data.Index) -> UInt32 {
        UInt32(data[index])
            | (UInt32(data[index + 1]) << 8)
            | (UInt32(data[index + 2]) << 16)
            | (UInt32(data[index + 3]) << 24)
    }

    private static func rawDeflate(_ data: Data) -> Data? {
        guard !data.isEmpty else {
            // DEFLATE of empty input is a single empty fixed-Huffman block.
            return Data([0x03, 0x00])
        }
        // DEFLATE can slightly expand incompressible input; give generous headroom.
        let capacity = data.count + (data.count / 2) + 1024
        var destination = Data(count: capacity)
        let written = destination.withUnsafeMutableBytes { destinationRaw -> Int in
            data.withUnsafeBytes { sourceRaw -> Int in
                guard let destinationBase = destinationRaw.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = sourceRaw.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_encode_buffer(
                    destinationBase, capacity,
                    sourceBase, data.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written > 0 else {
            return nil
        }
        return destination.prefix(written)
    }

    private static func appendLittleEndianUInt32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xff))
        data.append(UInt8((value >> 8) & 0xff))
        data.append(UInt8((value >> 16) & 0xff))
        data.append(UInt8((value >> 24) & 0xff))
    }

    private static let crc32Table: [UInt32] = {
        (0..<256).map { index -> UInt32 in
            var crc = UInt32(index)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (0xedb88320 ^ (crc >> 1)) : (crc >> 1)
            }
            return crc
        }
    }()

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffff_ffff
        for byte in data {
            let index = Int((crc ^ UInt32(byte)) & 0xff)
            crc = crc32Table[index] ^ (crc >> 8)
        }
        return crc ^ 0xffff_ffff
    }
}
