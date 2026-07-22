import Foundation

/// Assembles a Final Cut Pro **bundle** — a folder holding `<name>.fcpxml`, an
/// optional `<name>.srt` sidecar, and a `Media/` subfolder with the referenced
/// source clips — then zips it into one transferable file. This is the owner's
/// chosen shape for "Mac Final Cut Pro로 보내기": `.fcpxml` + `Media/` bundled,
/// zipped, so the project opens on a Mac without relinking.
///
/// The fcpxml passed in MUST already be emitted with
/// `FinalCutProjectExportMediaReferenceMode.relativeToBundleMedia`, so its
/// `Media/<filename>` references resolve against the copied media. Photos-backed
/// clips must be exported to real files by the caller before reaching here (a
/// `MediaFile.sourceURL` is always a real, readable file).
///
/// This layer is pure filesystem work (device-free testable). Whether Final Cut
/// Pro actually opens the produced bundle is a parked device-verify gate — the
/// owner confirms in real FCP later.
nonisolated enum FinalCutProjectBundleExport {
    /// One source clip to copy into the bundle's `Media/` folder.
    nonisolated struct MediaFile: Equatable, Sendable {
        /// A real, readable source file. (Caller resolves Photos assets to files.)
        let sourceURL: URL
        /// Filename inside `Media/`. Must equal the (decoded) `lastPathComponent`
        /// the fcpxml references as `Media/<bundleFilename>`.
        let bundleFilename: String

        nonisolated init(sourceURL: URL, bundleFilename: String? = nil) {
            self.sourceURL = sourceURL
            self.bundleFilename = bundleFilename ?? sourceURL.lastPathComponent
        }
    }

    nonisolated struct Result: Equatable, Sendable {
        /// The assembled (un-zipped) bundle folder, `<parent>/<name>/`.
        let bundleFolderURL: URL
        /// The zipped bundle, `<parent>/<name>.zip`.
        let zipURL: URL
        let copiedMediaCount: Int
        /// Bundle filenames whose source file was missing/unreadable and skipped.
        let skippedMissingMedia: [String]
    }

    nonisolated enum BundleError: LocalizedError, Equatable {
        case writeFailed(String)
        case zipFailed(String)
        case missingMedia(String)

        var errorDescription: String? {
            switch self {
            case .writeFailed(let reason):
                return "Final Cut Pro bundle write failed: \(reason)"
            case .zipFailed(let reason):
                return "Final Cut Pro bundle zip failed: \(reason)"
            case .missingMedia(let filename):
                return "Final Cut Pro bundle media is missing: \(filename)"
            }
        }
    }

    /// Builds `<parentDirectory>/<name>/` (`.fcpxml` + optional `.srt` + `Media/`)
    /// and zips it to `<parentDirectory>/<name>.zip`.
    nonisolated static func makeBundle(
        name: String,
        fcpxml: String,
        srt: String?,
        media: [MediaFile],
        into parentDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> Result {
        let safeName = sanitizedName(name)
        let bundleDir = parentDirectory.appendingPathComponent(safeName, isDirectory: true)
        try? fileManager.removeItem(at: bundleDir)

        do {
            try fileManager.createDirectory(at: bundleDir, withIntermediateDirectories: true)

            let fcpxmlURL = bundleDir.appendingPathComponent("\(safeName).fcpxml")
            try fcpxml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)

            if let srt {
                let srtURL = bundleDir.appendingPathComponent("\(safeName).srt")
                try srt.write(to: srtURL, atomically: true, encoding: .utf8)
            }

            let mediaDir = bundleDir.appendingPathComponent("Media", isDirectory: true)
            try fileManager.createDirectory(at: mediaDir, withIntermediateDirectories: true)

            var copiedCount = 0
            var missing: [String] = []
            var seen = Set<String>()
            for file in media {
                // Dedup identical bundle filenames (the same source referenced by
                // several clips is copied once). Distinct files sharing a filename
                // are the caller's responsibility to disambiguate upstream.
                guard !seen.contains(file.bundleFilename) else { continue }
                seen.insert(file.bundleFilename)

                guard fileManager.fileExists(atPath: file.sourceURL.path) else {
                    throw BundleError.missingMedia(file.bundleFilename)
                }
                let destination = mediaDir.appendingPathComponent(file.bundleFilename)
                try? fileManager.removeItem(at: destination)
                try fileManager.copyItem(at: file.sourceURL, to: destination)
                copiedCount += 1
            }

            let zipURL = try zipDirectory(
                bundleDir,
                name: safeName,
                into: parentDirectory,
                fileManager: fileManager
            )

            return Result(
                bundleFolderURL: bundleDir,
                zipURL: zipURL,
                copiedMediaCount: copiedCount,
                skippedMissingMedia: missing
            )
        } catch let error as BundleError {
            throw error
        } catch {
            throw BundleError.writeFailed(error.localizedDescription)
        }
    }

    /// Zips `directory` (preserving its folder name as the archive root) to
    /// `<parentDirectory>/<name>.zip` using `NSFileCoordinator.forUploading`,
    /// which produces a zip of a directory without any third-party dependency.
    nonisolated static func zipDirectory(
        _ directory: URL,
        name: String,
        into parentDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        let destination = parentDirectory.appendingPathComponent("\(name).zip")
        try? fileManager.removeItem(at: destination)

        let coordinator = NSFileCoordinator()
        var coordinatorError: NSError?
        var copyError: Error?

        coordinator.coordinate(
            readingItemAt: directory,
            options: [.forUploading],
            error: &coordinatorError
        ) { zippedURL in
            do {
                try fileManager.copyItem(at: zippedURL, to: destination)
            } catch {
                copyError = error
            }
        }

        if let coordinatorError {
            throw BundleError.zipFailed(coordinatorError.localizedDescription)
        }
        if let copyError {
            throw BundleError.zipFailed(copyError.localizedDescription)
        }
        guard fileManager.fileExists(atPath: destination.path) else {
            throw BundleError.zipFailed("no archive was produced")
        }
        return destination
    }

    /// Strips path separators and trims so `name` is a safe single path component.
    nonisolated static func sanitizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        return cleaned.isEmpty ? "taption_final_cut" : cleaned
    }
}
