import Foundation
import TaptionProjectFormatKit

extension FinalierPackage {
    /// Copies an original into `Media/<mediaID>/<fileName>` (temp name, size and
    /// SHA-256 verified, then renamed) and marks it excluded from sync/backup via
    /// URL resource values. Returns the managed record; the caller publishes it in
    /// one generation. The original is never modified or deleted.
    public func addManagedMedia(
        _ request: FinalierManagedMediaRequest,
        isCancelled: FinalierCancellationCheck = { Task.isCancelled }
    ) throws -> TaptionFinalierMediaRecord {
        guard TaptionFinalierPackageLayout.isSafeFileName(request.fileName) else {
            throw TaptionFinalierFormatError.unsafePath(request.fileName)
        }
        guard !isCancelled() else { throw FinalierPackageError.cancelled }
        let size = try fileSystem.attributes(at: request.sourceURL).byteSize
        let required = Int64((Double(size) * environment.storageFactor).rounded(.up))
            + environment.storageMarginBytes
        if let available = fileSystem.availableCapacity(at: url), available < required {
            throw FinalierPackageError.insufficientStorage(requiredBytes: required, availableBytes: available)
        }

        let mediaRoot = directory(TaptionFinalierPackageLayout.mediaDirectoryName)
        let mediaDirectory = mediaRoot.appendingPathComponent(
            request.mediaID.uuidString.lowercased(), isDirectory: true
        )
        let finalURL = mediaDirectory.appendingPathComponent(request.fileName)
        guard !fileSystem.itemExists(at: finalURL) else {
            throw FinalierPackageError.managedMediaDestinationExists(request.fileName)
        }
        let temporary = mediaDirectory.appendingPathComponent("\(request.fileName).partial")
        do {
            let source = try fileSystem.hashFile(at: request.sourceURL, isCancelled: isCancelled)
            let sample = FinalierPackageSampling(size: source.byteSize)
            let head = try fileSystem.readBytes(at: request.sourceURL, offset: 0, length: sample.headLength)
            let tail = try fileSystem.readBytes(
                at: request.sourceURL, offset: sample.tailOffset, length: sample.tailLength
            )

            try fileSystem.createDirectory(at: mediaDirectory)
            try fileSystem.markExcludedFromSync(at: mediaRoot)
            try fileSystem.markExcludedFromSync(at: mediaDirectory)
            if fileSystem.itemExists(at: temporary) { try fileSystem.removeItem(at: temporary) }

            try fileSystem.copyFile(from: request.sourceURL, to: temporary, isCancelled: isCancelled)
            let copied = try fileSystem.hashFile(at: temporary, isCancelled: isCancelled)
            guard copied.sha256 == source.sha256, copied.byteSize == source.byteSize else {
                throw FinalierPackageError.managedMediaVerificationFailed
            }
            try fileSystem.markExcludedFromSync(at: temporary)
            try fileSystem.synchronize(at: temporary)
            guard !isCancelled() else { throw FinalierPackageError.cancelled }
            try fileSystem.moveItem(at: temporary, to: finalURL)
            try fileSystem.markExcludedFromSync(at: finalURL)

            let record = TaptionFinalierMediaRecord(
                mediaID: request.mediaID,
                mode: .managed,
                fileName: request.fileName,
                byteSize: source.byteSize,
                bookmark: nil,
                originBookmark: request.originBookmark,
                lastKnownPath: request.lastKnownPath,
                relativePath: TaptionFinalierPackageLayout.managedMediaRelativePath(
                    mediaID: request.mediaID, fileName: request.fileName
                ),
                fingerprint: TaptionFinalierMediaFingerprint(
                    byteSize: source.byteSize, head: head, tail: tail
                ),
                durationFrames: request.durationFrames,
                fpsNumerator: request.fpsNumerator,
                fpsDenominator: request.fpsDenominator,
                width: request.width,
                height: request.height
            )
            try record.validate()
            return record
        } catch is CancellationError {
            try? fileSystem.removeItem(at: temporary)
            throw FinalierPackageError.cancelled
        } catch {
            try? fileSystem.removeItem(at: temporary)
            throw error
        }
    }

    public func managedMediaURL(for record: TaptionFinalierMediaRecord) throws -> URL {
        guard record.mode == .managed, let relative = record.relativePath,
              TaptionFinalierPackageLayout.isSafeRelativePath(relative)
        else { throw TaptionFinalierFormatError.unsafePath(record.relativePath ?? "") }
        return url.appendingPathComponent(relative)
    }
}

struct FinalierPackageSampling {
    let headLength: Int
    let tailOffset: Int64
    let tailLength: Int

    init(size: Int64) {
        let sample = Int64(TaptionFinalierMediaFingerprint.sampleLength)
        headLength = Int(min(size, sample))
        tailOffset = max(0, size - sample)
        tailLength = Int(min(size, sample))
    }
}
