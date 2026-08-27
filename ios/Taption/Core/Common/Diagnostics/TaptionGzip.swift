import Compression
import CryptoKit
import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Minimal gzip (RFC 1952) encoder so diagnostics log packages can be saved
/// compressed. Apple's `COMPRESSION_ZLIB` buffer API emits a raw DEFLATE stream
/// (RFC 1951), which is exactly the gzip payload — this wraps it with the gzip
/// header + CRC32/ISIZE trailer so the output is a standard `.gz` any `gunzip`
/// reads. Nonisolated + pure (no Date/random) so it is safe from any context.
nonisolated enum TaptionGzip {
    enum StreamError: Error {
        case invalidArchive
        case sizeLimitExceeded
        case codecFailure
    }

    enum CompatibleStorageFormat: Equatable, Sendable {
        case versioned
        case legacyGzip
        case raw
    }

    struct CRC32Accumulator {
        private var state: UInt32 = 0xffff_ffff

        mutating func update(_ data: Data) {
            for byte in data {
                let index = Int((state ^ UInt32(byte)) & 0xff)
                state = crc32Table[index] ^ (state >> 8)
            }
        }

        var checksum: UInt32 {
            state ^ 0xffff_ffff
        }
    }

    private static let streamChunkByteCount = 64 * 1024
    private static let versionedMagic = Data([0x54, 0x50, 0x47, 0x5a]) // TPGZ
    private static let versionedSchema: UInt16 = 1
    private static let versionedCodecGzip: UInt16 = 1
    private static let versionedHeaderByteCount = 56

    static func compatibleStorageFormat(
        of data: Data
    ) -> CompatibleStorageFormat {
        if data.starts(with: versionedMagic) {
            return .versioned
        }
        if data.starts(with: [0x1f, 0x8b]) {
            return .legacyGzip
        }
        return .raw
    }

    /// Decodes the versioned temporary-storage envelope while retaining read
    /// compatibility with the previous plain gzip and raw cache generations.
    /// A versioned payload must pass both gzip CRC/ISIZE and the outer SHA-256
    /// checksum before any bytes are returned to its owner.
    static func decodeCompatible(
        _ stored: Data,
        maximumOutputByteCount: Int,
        allowsRaw: Bool = true
    ) -> Data? {
        guard maximumOutputByteCount >= 0 else { return nil }
        switch compatibleStorageFormat(of: stored) {
        case .versioned:
            guard let header = versionedHeader(in: stored),
                  header.uncompressedByteCount <= UInt64(maximumOutputByteCount),
                  header.compressedByteCount
                    <= UInt64(Int.max - versionedHeaderByteCount),
                  stored.count - versionedHeaderByteCount
                    == Int(header.compressedByteCount) else {
                return nil
            }
            let payload = stored.subdata(
                in: versionedHeaderByteCount..<stored.count
            )
            guard let decoded = decompressed(
                payload,
                maximumOutputByteCount: maximumOutputByteCount
            ),
            UInt64(decoded.count) == header.uncompressedByteCount,
            sha256(decoded) == header.uncompressedSHA256 else {
                return nil
            }
            return decoded
        case .legacyGzip:
            return decompressed(
                stored,
                maximumOutputByteCount: maximumOutputByteCount
            )
        case .raw:
            guard allowsRaw, stored.count <= maximumOutputByteCount else {
                return nil
            }
            return stored
        }
    }

    /// Writes the current lossless cache envelope through bounded streaming
    /// gzip work, verifies the complete candidate and only then atomically
    /// replaces the destination. Existing plain-gzip readers remain available
    /// through `decodeCompatible` during migration.
    @discardableResult
    static func writeVersionedCompressedAtomically(
        _ data: Data,
        to destinationURL: URL,
        maximumInputByteCount: Int64,
        fileManager: FileManager = .default
    ) throws -> Int64 {
        guard Int64(data.count) <= maximumInputByteCount else {
            throw StreamError.sizeLimitExceeded
        }
        let parent = destinationURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: parent,
            withIntermediateDirectories: true
        )
        let token = UUID().uuidString
        let sourceURL = parent.appendingPathComponent(".tpgz-source-\(token)")
        let gzipURL = parent.appendingPathComponent(".tpgz-gzip-\(token)")
        let stagedURL = parent.appendingPathComponent(".tpgz-staged-\(token)")
        defer {
            try? fileManager.removeItem(at: sourceURL)
            try? fileManager.removeItem(at: gzipURL)
            try? fileManager.removeItem(at: stagedURL)
        }
        try data.write(to: sourceURL, options: .atomic)
        _ = try compressFile(
            at: sourceURL,
            to: gzipURL,
            maximumInputByteCount: maximumInputByteCount
        )
        let compressedByteCount = Int64(
            try gzipURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        )
        guard compressedByteCount >= 18 else {
            throw StreamError.invalidArchive
        }
        guard fileManager.createFile(atPath: stagedURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let source = try FileHandle(forReadingFrom: gzipURL)
        let destination = try FileHandle(forWritingTo: stagedURL)
        defer {
            try? source.close()
            try? destination.close()
        }
        do {
            try destination.write(contentsOf: versionedHeaderData(
                uncompressedByteCount: UInt64(data.count),
                compressedByteCount: UInt64(compressedByteCount),
                uncompressedSHA256: sha256(data)
            ))
            while true {
                try Task.checkCancellation()
                let chunk = try source.read(upToCount: streamChunkByteCount)
                    ?? Data()
                guard !chunk.isEmpty else { break }
                try destination.write(contentsOf: chunk)
            }
            try destination.synchronize()
        } catch {
            try? fileManager.removeItem(at: stagedURL)
            throw error
        }
        _ = try verifyVersionedFile(
            at: stagedURL,
            maximumStoredByteCount: maximumInputByteCount * 2
                + Int64(versionedHeaderByteCount + 1_024),
            maximumOutputByteCount: maximumInputByteCount
        )
        try publishAtomically(
            stagedURL,
            to: destinationURL,
            fileManager: fileManager
        )
        return Int64(data.count)
    }

    @discardableResult
    static func verifyVersionedFile(
        at url: URL,
        maximumStoredByteCount: Int64,
        maximumOutputByteCount: Int64
    ) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [
            .isRegularFileKey,
            .fileSizeKey
        ])
        guard values.isRegularFile == true,
              let fileSize = values.fileSize,
              fileSize >= versionedHeaderByteCount,
              Int64(fileSize) <= maximumStoredByteCount,
              maximumOutputByteCount >= 0,
              maximumOutputByteCount <= Int64(Int.max) else {
            throw StreamError.sizeLimitExceeded
        }
        let stored = try Data(contentsOf: url, options: .mappedIfSafe)
        guard compatibleStorageFormat(of: stored) == .versioned,
              let decoded = decodeCompatible(
                stored,
                maximumOutputByteCount: Int(maximumOutputByteCount),
                allowsRaw: false
              ) else {
            throw StreamError.invalidArchive
        }
        return Int64(decoded.count)
    }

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
        decompressed(data, maximumOutputByteCount: Int.max)
    }

    /// Bounded in-memory inflate for cache payloads whose decoded owner limit
    /// is known before allocation.
    static func decompressed(
        _ data: Data,
        maximumOutputByteCount: Int
    ) -> Data? {
        guard data.count >= 18,
              data[data.startIndex] == 0x1f,
              data[data.startIndex + 1] == 0x8b,
              data[data.startIndex + 2] == 0x08,
              maximumOutputByteCount >= 0 else {
            return nil
        }
        let bodyStart = data.startIndex + 10
        let bodyEnd = data.endIndex - 8
        let expectedSize = Int(littleEndianUInt32(in: data, at: data.endIndex - 4))
        guard bodyEnd >= bodyStart,
              expectedSize <= maximumOutputByteCount else {
            return nil
        }
        if expectedSize == 0 {
            guard Data(data[bodyStart..<bodyEnd]) == Data([0x03, 0x00]),
                  littleEndianUInt32(in: data, at: data.endIndex - 8) == 0 else {
                return nil
            }
            return Data()
        }
        guard let inflated = rawInflate(
            Data(data[bodyStart..<bodyEnd]),
            expectedSize: expectedSize
        ),
        inflated.count == expectedSize,
        crc32(inflated) == littleEndianUInt32(in: data, at: data.endIndex - 8) else {
            return nil
        }
        return inflated
    }

    /// Writes a gzip stream through the bounded file path and publishes it in
    /// one rename. Temporary/cache payloads therefore never expose a partial
    /// archive to a concurrent reader.
    @discardableResult
    static func writeCompressedAtomically(
        _ data: Data,
        to destinationURL: URL,
        maximumInputByteCount: Int64
    ) throws -> Int64 {
        let fileManager = FileManager.default
        let parent = destinationURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        let token = UUID().uuidString
        let sourceURL = parent.appendingPathComponent(".gzip-source-\(token)")
        let stagedURL = parent.appendingPathComponent(".gzip-staged-\(token)")
        let verifyURL = parent.appendingPathComponent(".gzip-verify-\(token)")
        defer {
            try? fileManager.removeItem(at: sourceURL)
            try? fileManager.removeItem(at: stagedURL)
            try? fileManager.removeItem(at: verifyURL)
        }
        try data.write(to: sourceURL, options: .atomic)
        _ = try compressFile(
            at: sourceURL,
            to: stagedURL,
            maximumInputByteCount: maximumInputByteCount
        )
        let stagedByteCount = try stagedURL.resourceValues(
            forKeys: [.fileSizeKey]
        ).fileSize ?? 0
        let verifiedByteCount = try decompressFile(
            at: stagedURL,
            to: verifyURL,
            maximumCompressedByteCount: Int64(max(0, stagedByteCount)),
            maximumOutputByteCount: maximumInputByteCount
        )
        guard verifiedByteCount == Int64(data.count) else {
            throw StreamError.invalidArchive
        }
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(
                destinationURL,
                withItemAt: stagedURL,
                backupItemName: nil,
                options: .usingNewMetadataOnly
            )
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
        try? setTemporaryFileAttributes(destinationURL)
        return Int64(data.count)
    }

    /// Compresses a file without materializing either the source or destination
    /// in memory. The output uses the same deterministic RFC 1952 wrapper as
    /// `compressed(_:)` and checks cancellation between bounded chunks.
    @discardableResult
    static func compressFile(
        at sourceURL: URL,
        to destinationURL: URL,
        maximumInputByteCount: Int64
    ) throws -> Int64 {
        let fileManager = FileManager.default
        let sourceValues = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard sourceValues.isRegularFile == true,
              let sourceSize = sourceValues.fileSize,
              sourceSize >= 0,
              Int64(sourceSize) <= maximumInputByteCount else {
            throw StreamError.sizeLimitExceeded
        }

        try? fileManager.removeItem(at: destinationURL)
        guard fileManager.createFile(atPath: destinationURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let source = try FileHandle(forReadingFrom: sourceURL)
        let destination = try FileHandle(forWritingTo: destinationURL)
        defer {
            try? source.close()
            try? destination.close()
        }

        let initialSourcePointer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        let initialDestinationPointer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer {
            initialSourcePointer.deallocate()
            initialDestinationPointer.deallocate()
        }
        var stream = compression_stream(
            dst_ptr: initialDestinationPointer,
            dst_size: 0,
            src_ptr: UnsafePointer(initialSourcePointer),
            src_size: 0,
            state: nil
        )
        guard compression_stream_init(
            &stream,
            COMPRESSION_STREAM_ENCODE,
            COMPRESSION_ZLIB
        ) != COMPRESSION_STATUS_ERROR else {
            throw StreamError.codecFailure
        }
        defer { compression_stream_destroy(&stream) }

        do {
            try destination.write(contentsOf: Data([
                0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff
            ]))
            var crc = CRC32Accumulator()
            var inputByteCount: Int64 = 0
            while true {
                try Task.checkCancellation()
                let input = try source.read(upToCount: streamChunkByteCount) ?? Data()
                let isFinal = input.isEmpty
                inputByteCount += Int64(input.count)
                guard inputByteCount <= maximumInputByteCount else {
                    throw StreamError.sizeLimitExceeded
                }
                crc.update(input)
                let status = try processStream(
                    &stream,
                    input: input,
                    finalizing: isFinal,
                    destination: destination
                )
                if isFinal {
                    guard status == COMPRESSION_STATUS_END else {
                        throw StreamError.codecFailure
                    }
                    var trailer = Data()
                    appendLittleEndianUInt32(crc.checksum, to: &trailer)
                    appendLittleEndianUInt32(
                        UInt32(truncatingIfNeeded: inputByteCount),
                        to: &trailer
                    )
                    try destination.write(contentsOf: trailer)
                    try destination.synchronize()
                    return inputByteCount
                }
            }
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    /// Expands a simple RFC 1952 stream to disk with bounded memory. It rejects
    /// oversized input/output, truncated streams, trailing DEFLATE bytes, CRC
    /// mismatches and an incorrect gzip ISIZE trailer.
    @discardableResult
    static func decompressFile(
        at sourceURL: URL,
        to destinationURL: URL,
        maximumCompressedByteCount: Int64,
        maximumOutputByteCount: Int64
    ) throws -> Int64 {
        let fileManager = FileManager.default
        let sourceValues = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard sourceValues.isRegularFile == true,
              let sourceSizeValue = sourceValues.fileSize else {
            throw StreamError.invalidArchive
        }
        let sourceSize = Int64(sourceSizeValue)
        guard sourceSize >= 18,
              sourceSize <= maximumCompressedByteCount else {
            throw StreamError.sizeLimitExceeded
        }

        let source = try FileHandle(forReadingFrom: sourceURL)
        defer { try? source.close() }
        let header = try readExactly(source, byteCount: 10)
        guard header == Data([
            0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff
        ]) else {
            throw StreamError.invalidArchive
        }
        try source.seek(toOffset: UInt64(sourceSize - 8))
        let trailer = try readExactly(source, byteCount: 8)
        let expectedCRC = littleEndianUInt32(in: trailer, at: trailer.startIndex)
        let expectedSize = littleEndianUInt32(in: trailer, at: trailer.startIndex + 4)
        if UInt64(expectedSize) > UInt64(maximumOutputByteCount) {
            throw StreamError.sizeLimitExceeded
        }
        try source.seek(toOffset: 10)

        try? fileManager.removeItem(at: destinationURL)
        guard fileManager.createFile(atPath: destinationURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let destination = try FileHandle(forWritingTo: destinationURL)
        defer { try? destination.close() }

        let initialSourcePointer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        let initialDestinationPointer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer {
            initialSourcePointer.deallocate()
            initialDestinationPointer.deallocate()
        }
        var stream = compression_stream(
            dst_ptr: initialDestinationPointer,
            dst_size: 0,
            src_ptr: UnsafePointer(initialSourcePointer),
            src_size: 0,
            state: nil
        )
        guard compression_stream_init(
            &stream,
            COMPRESSION_STREAM_DECODE,
            COMPRESSION_ZLIB
        ) != COMPRESSION_STATUS_ERROR else {
            throw StreamError.codecFailure
        }
        defer { compression_stream_destroy(&stream) }

        do {
            var compressedBytesRemaining = sourceSize - 18
            var outputByteCount: Int64 = 0
            var crc = CRC32Accumulator()
            var reachedEnd = false
            while compressedBytesRemaining > 0 {
                try Task.checkCancellation()
                let requestCount = Int(min(
                    Int64(streamChunkByteCount),
                    compressedBytesRemaining
                ))
                let input = try readExactly(source, byteCount: requestCount)
                compressedBytesRemaining -= Int64(input.count)
                let status = try processStream(
                    &stream,
                    input: input,
                    finalizing: compressedBytesRemaining == 0,
                    destination: destination,
                    maximumOutputByteCount: maximumOutputByteCount,
                    outputByteCount: &outputByteCount,
                    crc: &crc
                )
                if status == COMPRESSION_STATUS_END {
                    guard compressedBytesRemaining == 0 else {
                        throw StreamError.invalidArchive
                    }
                    reachedEnd = true
                    break
                }
            }
            guard reachedEnd,
                  crc.checksum == expectedCRC,
                  UInt32(truncatingIfNeeded: outputByteCount) == expectedSize else {
                throw StreamError.invalidArchive
            }
            try destination.synchronize()
            return outputByteCount
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    private static func processStream(
        _ stream: inout compression_stream,
        input: Data,
        finalizing: Bool,
        destination: FileHandle
    ) throws -> compression_status {
        var emptyInput: UInt8 = 0
        return try withUnsafePointer(to: &emptyInput) { emptyInputPointer in
            try input.withUnsafeBytes { sourceRaw in
                stream.src_ptr = sourceRaw.bindMemory(to: UInt8.self).baseAddress
                    ?? emptyInputPointer
                stream.src_size = input.count
                var lastStatus = COMPRESSION_STATUS_OK
                repeat {
                    let outputCapacity = streamChunkByteCount
                    var output = [UInt8](repeating: 0, count: outputCapacity)
                    lastStatus = try output.withUnsafeMutableBytes { destinationRaw in
                        guard let destinationPointer = destinationRaw
                            .bindMemory(to: UInt8.self)
                            .baseAddress else {
                            throw StreamError.codecFailure
                        }
                        stream.dst_ptr = destinationPointer
                        stream.dst_size = outputCapacity
                        return compression_stream_process(
                            &stream,
                            finalizing ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                        )
                    }
                    guard lastStatus != COMPRESSION_STATUS_ERROR else {
                        throw StreamError.codecFailure
                    }
                    let produced = outputCapacity - stream.dst_size
                    if produced > 0 {
                        try destination.write(contentsOf: Data(output.prefix(produced)))
                    }
                    if lastStatus == COMPRESSION_STATUS_END {
                        guard stream.src_size == 0 else {
                            throw StreamError.invalidArchive
                        }
                        return lastStatus
                    }
                    if stream.src_size == 0, !finalizing {
                        return lastStatus
                    }
                    if stream.src_size == 0, finalizing, produced == 0 {
                        throw StreamError.codecFailure
                    }
                } while true
            }
        }
    }

    private static func processStream(
        _ stream: inout compression_stream,
        input: Data,
        finalizing: Bool,
        destination: FileHandle,
        maximumOutputByteCount: Int64,
        outputByteCount: inout Int64,
        crc: inout CRC32Accumulator
    ) throws -> compression_status {
        var emptyInput: UInt8 = 0
        return try withUnsafePointer(to: &emptyInput) { emptyInputPointer in
            try input.withUnsafeBytes { sourceRaw in
                stream.src_ptr = sourceRaw.bindMemory(to: UInt8.self).baseAddress
                    ?? emptyInputPointer
                stream.src_size = input.count
                var lastStatus = COMPRESSION_STATUS_OK
                repeat {
                    let outputCapacity = streamChunkByteCount
                    var output = [UInt8](repeating: 0, count: outputCapacity)
                    lastStatus = try output.withUnsafeMutableBytes { destinationRaw in
                        guard let destinationPointer = destinationRaw
                            .bindMemory(to: UInt8.self)
                            .baseAddress else {
                            throw StreamError.invalidArchive
                        }
                        stream.dst_ptr = destinationPointer
                        stream.dst_size = outputCapacity
                        return compression_stream_process(
                            &stream,
                            finalizing ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                        )
                    }
                    guard lastStatus != COMPRESSION_STATUS_ERROR else {
                        throw StreamError.invalidArchive
                    }
                    let produced = outputCapacity - stream.dst_size
                    if produced > 0 {
                        let chunk = Data(output.prefix(produced))
                        outputByteCount += Int64(chunk.count)
                        guard outputByteCount <= maximumOutputByteCount else {
                            throw StreamError.sizeLimitExceeded
                        }
                        crc.update(chunk)
                        try destination.write(contentsOf: chunk)
                    }
                    if lastStatus == COMPRESSION_STATUS_END {
                        guard stream.src_size == 0 else {
                            throw StreamError.invalidArchive
                        }
                        return lastStatus
                    }
                    if stream.src_size == 0, !finalizing {
                        return lastStatus
                    }
                    if stream.src_size == 0, finalizing, produced == 0 {
                        throw StreamError.invalidArchive
                    }
                } while true
            }
        }
    }

    private static func readExactly(
        _ handle: FileHandle,
        byteCount: Int
    ) throws -> Data {
        guard byteCount >= 0 else { throw StreamError.invalidArchive }
        var result = Data()
        result.reserveCapacity(byteCount)
        while result.count < byteCount {
            let chunk = try handle.read(upToCount: byteCount - result.count) ?? Data()
            guard !chunk.isEmpty else { throw StreamError.invalidArchive }
            result.append(chunk)
        }
        return result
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

    private struct VersionedHeader {
        let uncompressedByteCount: UInt64
        let compressedByteCount: UInt64
        let uncompressedSHA256: Data
    }

    private static func versionedHeaderData(
        uncompressedByteCount: UInt64,
        compressedByteCount: UInt64,
        uncompressedSHA256: Data
    ) -> Data {
        precondition(uncompressedSHA256.count == 32)
        var result = versionedMagic
        appendLittleEndianUInt16(versionedSchema, to: &result)
        appendLittleEndianUInt16(versionedCodecGzip, to: &result)
        appendLittleEndianUInt64(uncompressedByteCount, to: &result)
        appendLittleEndianUInt64(compressedByteCount, to: &result)
        result.append(uncompressedSHA256)
        return result
    }

    private static func versionedHeader(in data: Data) -> VersionedHeader? {
        guard data.count >= versionedHeaderByteCount,
              data.starts(with: versionedMagic),
              littleEndianUInt16(in: data, at: 4) == versionedSchema,
              littleEndianUInt16(in: data, at: 6) == versionedCodecGzip else {
            return nil
        }
        return VersionedHeader(
            uncompressedByteCount: littleEndianUInt64(in: data, at: 8),
            compressedByteCount: littleEndianUInt64(in: data, at: 16),
            uncompressedSHA256: data.subdata(in: 24..<56)
        )
    }

    private static func appendLittleEndianUInt16(
        _ value: UInt16,
        to data: inout Data
    ) {
        data.append(UInt8(value & 0xff))
        data.append(UInt8((value >> 8) & 0xff))
    }

    private static func appendLittleEndianUInt64(
        _ value: UInt64,
        to data: inout Data
    ) {
        for shift in stride(from: 0, through: 56, by: 8) {
            data.append(UInt8((value >> UInt64(shift)) & 0xff))
        }
    }

    private static func littleEndianUInt16(
        in data: Data,
        at index: Data.Index
    ) -> UInt16 {
        UInt16(data[index]) | (UInt16(data[index + 1]) << 8)
    }

    private static func littleEndianUInt64(
        in data: Data,
        at index: Data.Index
    ) -> UInt64 {
        (0..<8).reduce(UInt64(0)) { partial, offset in
            partial | (UInt64(data[index + offset]) << UInt64(offset * 8))
        }
    }

    static func sha256Hex(_ data: Data) -> String {
        sha256(data).map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    private static func publishAtomically(
        _ stagedURL: URL,
        to destinationURL: URL,
        fileManager: FileManager
    ) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(
                destinationURL,
                withItemAt: stagedURL,
                backupItemName: nil,
                options: .usingNewMetadataOnly
            )
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
        try? setTemporaryFileAttributes(destinationURL)
        #if canImport(Darwin)
        let descriptor = open(
            destinationURL.deletingLastPathComponent().path,
            O_RDONLY
        )
        if descriptor >= 0 {
            _ = fsync(descriptor)
            _ = close(descriptor)
        }
        #endif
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
        var accumulator = CRC32Accumulator()
        accumulator.update(data)
        return accumulator.checksum
    }

    private static func setTemporaryFileAttributes(_ url: URL) throws {
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
    }
}
