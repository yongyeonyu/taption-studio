import Foundation
import zlib

enum LumaStoreZipPayload: Sendable {
    case data(Data)
    case file(URL)
}

/// Byte-level progress for a package write. The writer streams every media file
/// twice (checksum pass, then payload pass), so the reporter's total is twice
/// the media byte count and a large Files-imported source still advances the
/// shared export progress surface smoothly.
nonisolated final class LumaStoreZipProgressReporter: @unchecked Sendable {
    private let totalWorkByteCount: Int64
    private let report: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var processedByteCount: Int64 = 0
    private var lastReportedFraction: Double = -1

    nonisolated init(totalByteCount: Int64, report: @escaping @Sendable (Double) -> Void) {
        self.totalWorkByteCount = max(1, totalByteCount * 2)
        self.report = report
    }

    nonisolated func advance(byteCount: Int) {
        var fractionToReport: Double?
        lock.lock()
        processedByteCount += Int64(byteCount)
        let fraction = min(1, Double(processedByteCount) / Double(totalWorkByteCount))
        if fraction - lastReportedFraction >= 0.005 || fraction >= 1 {
            lastReportedFraction = fraction
            fractionToReport = fraction
        }
        lock.unlock()
        if let fractionToReport {
            report(fractionToReport)
        }
    }
}

struct LumaStoreZipEntry: Sendable {
    let name: String
    let payload: LumaStoreZipPayload
    let size: UInt32
    let time: UInt16
    let date: UInt16
    let crc: UInt32

    nonisolated init(name: String, data: Data) throws {
        guard data.count <= Int(UInt32.max) else {
            throw LumaProjectExportError.mediaTooLarge(name)
        }
        self.name = name
        self.payload = .data(data)
        self.size = UInt32(data.count)
        let stamp = LumaStoreZipTimestamp()
        self.time = stamp.time
        self.date = stamp.date
        self.crc = Self.crc32(for: data)
    }

    nonisolated init(
        name: String,
        fileURL: URL,
        progress: LumaStoreZipProgressReporter? = nil
    ) throws {
        let checksum = try Self.crc32AndSize(for: fileURL, name: name, progress: progress)
        self.name = name
        self.payload = .file(fileURL)
        self.size = checksum.size
        let stamp = LumaStoreZipTimestamp()
        self.time = stamp.time
        self.date = stamp.date
        self.crc = checksum.crc
    }

    private nonisolated static func crc32(for data: Data) -> UInt32 {
        data.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
            guard let baseAddress = ptr.baseAddress, !data.isEmpty else {
                return 0
            }
            return UInt32(zlib.crc32(0, baseAddress.assumingMemoryBound(to: UInt8.self), uInt(data.count)))
        }
    }

    private nonisolated static func crc32AndSize(
        for fileURL: URL,
        name: String,
        progress: LumaStoreZipProgressReporter?
    ) throws -> (crc: UInt32, size: UInt32) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else {
            // A Files-imported source that is missing, not downloaded, or outside
            // the current sandbox grant fails here; the caller turns this into the
            // localized "reopen it from Files" message instead of a raw POSIX one.
            throw LumaProjectExportError.sourceUnreadable(name)
        }
        defer { try? handle.close() }

        var crcValue: UInt32 = 0
        var totalSize: UInt64 = 0
        while true {
            try Task.checkCancellation()
            let chunk = try handle.read(upToCount: LumaStoreZipCreator.chunkSize) ?? Data()
            if chunk.isEmpty {
                break
            }

            totalSize += UInt64(chunk.count)
            guard totalSize <= UInt64(UInt32.max) else {
                throw LumaProjectExportError.mediaTooLarge(name)
            }
            progress?.advance(byteCount: chunk.count)
            crcValue = chunk.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
                guard let baseAddress = ptr.baseAddress else {
                    return crcValue
                }
                return UInt32(zlib.crc32(uLong(crcValue), baseAddress.assumingMemoryBound(to: UInt8.self), uInt(chunk.count)))
            }
        }

        return (crcValue, UInt32(totalSize))
    }
}

private struct LumaStoreZipTimestamp: Sendable {
    let time: UInt16
    let date: UInt16

    nonisolated init(date sourceDate: Date = Date()) {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: sourceDate)
        let month = calendar.component(.month, from: sourceDate)
        let day = calendar.component(.day, from: sourceDate)
        let hour = calendar.component(.hour, from: sourceDate)
        let minute = calendar.component(.minute, from: sourceDate)
        let second = calendar.component(.second, from: sourceDate)

        let zipYear = max(0, year - 1980) & 0x7F
        self.date = UInt16((zipYear << 9) | (month << 5) | day)
        self.time = UInt16((hour << 11) | (minute << 5) | (second / 2))
    }
}

struct LumaStoreZipCreator {
    nonisolated static let chunkSize = 1024 * 1024

    private struct CentralDirectoryEntry {
        let entry: LumaStoreZipEntry
        let nameData: Data
        let localHeaderOffset: UInt32
    }

    nonisolated static func writeZip(
        entries: [LumaStoreZipEntry],
        to url: URL,
        progress: LumaStoreZipProgressReporter? = nil
    ) throws {
        try Task.checkCancellation()
        guard entries.count <= Int(UInt16.max) else {
            throw LumaProjectExportError.writeFailed("Luma package contains too many entries.")
        }
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw LumaProjectExportError.writeFailed("Unable to create Luma package file.")
        }

        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        var currentOffset: UInt64 = 0
        var centralEntries: [CentralDirectoryEntry] = []
        for entry in entries {
            try Task.checkCancellation()
            guard currentOffset <= UInt64(UInt32.max) else {
                throw LumaProjectExportError.writeFailed("Luma package is too large for the current ZIP writer.")
            }
            let nameData = try zipNameData(for: entry.name)
            let localHeaderOffset = UInt32(currentOffset)
            try writeLocalHeader(entry: entry, nameData: nameData, to: handle, currentOffset: &currentOffset)
            let writtenSize = try writePayload(
                entry.payload,
                to: handle,
                currentOffset: &currentOffset,
                progress: progress
            )
            guard writtenSize == UInt64(entry.size) else {
                throw LumaProjectExportError.writeFailed("Luma package source changed while writing.")
            }
            centralEntries.append(CentralDirectoryEntry(
                entry: entry,
                nameData: nameData,
                localHeaderOffset: localHeaderOffset
            ))
        }

        guard currentOffset <= UInt64(UInt32.max) else {
            throw LumaProjectExportError.writeFailed("Luma package is too large for the current ZIP writer.")
        }
        let centralDirectoryOffset = UInt32(currentOffset)
        for centralEntry in centralEntries {
            try Task.checkCancellation()
            try writeCentralDirectoryHeader(centralEntry, to: handle, currentOffset: &currentOffset)
        }

        let centralDirectorySize = currentOffset - UInt64(centralDirectoryOffset)
        guard centralDirectorySize <= UInt64(UInt32.max) else {
            throw LumaProjectExportError.writeFailed("Luma package central directory is too large.")
        }
        try writeEndOfCentralDirectory(
            recordCount: UInt16(entries.count),
            centralDirectorySize: UInt32(centralDirectorySize),
            centralDirectoryOffset: centralDirectoryOffset,
            to: handle,
            currentOffset: &currentOffset
        )
    }

    private nonisolated static func writeLocalHeader(
        entry: LumaStoreZipEntry,
        nameData: Data,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try write(UInt32(0x04034B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(10), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(entry.time, to: handle, currentOffset: &currentOffset)
        try write(entry.date, to: handle, currentOffset: &currentOffset)
        try write(entry.crc, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(UInt16(nameData.count), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(nameData, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writeCentralDirectoryHeader(
        _ centralEntry: CentralDirectoryEntry,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        let entry = centralEntry.entry
        try write(UInt32(0x02014B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(20), to: handle, currentOffset: &currentOffset)
        try write(UInt16(10), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(entry.time, to: handle, currentOffset: &currentOffset)
        try write(entry.date, to: handle, currentOffset: &currentOffset)
        try write(entry.crc, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(UInt16(centralEntry.nameData.count), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt32(0), to: handle, currentOffset: &currentOffset)
        try write(centralEntry.localHeaderOffset, to: handle, currentOffset: &currentOffset)
        try write(centralEntry.nameData, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writeEndOfCentralDirectory(
        recordCount: UInt16,
        centralDirectorySize: UInt32,
        centralDirectoryOffset: UInt32,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try write(UInt32(0x06054B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(recordCount, to: handle, currentOffset: &currentOffset)
        try write(recordCount, to: handle, currentOffset: &currentOffset)
        try write(centralDirectorySize, to: handle, currentOffset: &currentOffset)
        try write(centralDirectoryOffset, to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writePayload(
        _ payload: LumaStoreZipPayload,
        to handle: FileHandle,
        currentOffset: inout UInt64,
        progress: LumaStoreZipProgressReporter?
    ) throws -> UInt64 {
        var writtenSize: UInt64 = 0
        switch payload {
        case .data(let data):
            try Task.checkCancellation()
            try write(data, to: handle, currentOffset: &currentOffset)
            writtenSize += UInt64(data.count)
        case .file(let url):
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            while true {
                try Task.checkCancellation()
                let chunk = try input.read(upToCount: chunkSize) ?? Data()
                if chunk.isEmpty {
                    break
                }
                try write(chunk, to: handle, currentOffset: &currentOffset)
                writtenSize += UInt64(chunk.count)
                progress?.advance(byteCount: chunk.count)
            }
        }
        return writtenSize
    }

    private nonisolated static func zipNameData(for name: String) throws -> Data {
        guard let nameData = name.data(using: .utf8), nameData.count <= Int(UInt16.max) else {
            throw LumaProjectExportError.writeFailed("Luma package entry name is too long.")
        }
        return nameData
    }

    private nonisolated static func write<T: FixedWidthInteger>(
        _ value: T,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        var littleEndian = value.littleEndian
        let data = withUnsafeBytes(of: &littleEndian) { Data($0) }
        try write(data, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func write(
        _ data: Data,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try handle.write(contentsOf: data)
        currentOffset += UInt64(data.count)
    }
}
