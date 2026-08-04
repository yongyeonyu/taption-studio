import Foundation
import UIKit

enum TaptionDiagnosticsLogPackageBuilder {
    @MainActor
    static func makePackage(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil,
        now: Date = Date(),
        automationLogURL: URL? = nil,
        interactionLogURL: URL? = nil
    ) throws -> URL {
        let resolvedAutomationLogURL = automationLogURL ?? AutomationLogger.shared.logURL
        let resolvedInteractionLogURL = interactionLogURL ?? InteractionDiagnosticsLogger.shared.logURL
        AutomationLogger.shared.log(
            "diagnostics_log_package_requested",
            fields: [
                "automation_log_exists": .bool(fileManager.fileExists(atPath: resolvedAutomationLogURL.path)),
                "interaction_log_exists": .bool(fileManager.fileExists(atPath: resolvedInteractionLogURL.path)),
                "status": .string("requested")
            ]
        )
        AutomationLogger.shared.flush()
        InteractionDiagnosticsLogger.shared.flush()

        let outputDirectory = TaptionTemporaryWorkspace
            .diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("LogPackages", isDirectory: true)
        try TaptionTemporaryWorkspace.ensureDirectory(outputDirectory, fileManager: fileManager)

        let contents = packageContents(
            now: now,
            automationLogURL: resolvedAutomationLogURL,
            interactionLogURL: resolvedInteractionLogURL,
            fileManager: fileManager
        )
        let contentData = Data(contents.utf8)
        let baseName = "TaptionLogs-\(filenameTimestamp(from: now))"

        // Save the log package compressed (owner request): the raw `.txt` package
        // grows past the chat upload limit, so gzip it to a `.txt.gz` (~10x smaller)
        // that any `gunzip` restores. Fall back to the plain `.txt` if compression
        // fails so a package is always produced.
        if let compressed = TaptionGzip.compressed(contentData) {
            let outputURL = outputDirectory
                .appendingPathComponent("\(baseName).txt.gz", isDirectory: false)
            try compressed.write(to: outputURL, options: .atomic)
            pruneOldLogPackages(in: outputDirectory, fileManager: fileManager)
            return outputURL
        }

        let outputURL = outputDirectory
            .appendingPathComponent("\(baseName).txt", isDirectory: false)
        try contentData.write(to: outputURL, options: .atomic)
        pruneOldLogPackages(in: outputDirectory, fileManager: fileManager)
        return outputURL
    }

    /// Keeps only the most recent diagnostics packages so repeated exports don't
    /// accumulate old compressed logs (owner storage bloat). Packages are pure
    /// disposable exports, so dropping older ones is always safe.
    static let retainedLogPackageCount = 6

    private static func pruneOldLogPackages(in directory: URL, fileManager: FileManager) {
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let packages = files.filter {
            let name = $0.lastPathComponent
            return name.hasPrefix("TaptionLogs-") && (name.hasSuffix(".txt.gz") || name.hasSuffix(".txt"))
        }
        guard packages.count > retainedLogPackageCount else { return }
        let sorted = packages.sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return lhsDate > rhsDate
        }
        for stale in sorted.dropFirst(retainedLogPackageCount) {
            try? fileManager.removeItem(at: stale)
        }
    }

    private static func packageContents(
        now: Date,
        automationLogURL: URL,
        interactionLogURL: URL,
        fileManager: FileManager
    ) -> String {
        var lines: [String] = [
            "# Taption Diagnostics Log Package",
            "generated_at=\(AutomationLogger.timestampString(from: now))",
            "commit_sha=\(BuildInfo.commitSHA)",
            "build_tag=\(BuildInfo.buildTag)",
            "source_date=\(BuildInfo.sourceDate)",
            "release_version=\(AppVersion.bundleShortVersion)",
            "app_version=\(AppVersion.bundleShortVersion)",
            "build_number=\(AppVersion.bundleBuildNumber)",
            "device_model=\(UIDevice.current.model)",
            "system_name=\(UIDevice.current.systemName)",
            "system_version=\(UIDevice.current.systemVersion)",
            "locale=\(Locale.current.identifier)",
            "free_disk_bytes=\(BugReportEnvironment.freeDiskBytes(fileManager: fileManager).map(String.init) ?? "unavailable")",
            "user_content_masking=\(DiagnosticsUserContentMaskPolicy.isEnabled ? "on" : "off")",
            ""
        ]

        appendMetricKitSection(fileManager: fileManager, to: &lines)
        appendLogSection(
            title: "automation_latest_jsonl",
            url: automationLogURL,
            fileManager: fileManager,
            to: &lines
        )
        appendLogSection(
            title: "interaction_input_jsonl",
            url: interactionLogURL,
            fileManager: fileManager,
            to: &lines
        )
        appendStorageAudit(fileManager: fileManager, to: &lines)
        return lines.joined(separator: "\n")
    }

    /// Crash / hang / CPU-exception evidence Apple delivered through MetricKit.
    /// The subscriber persists compact JSON summaries into the diagnostics
    /// directory, so every package produced after a delivery carries them
    /// automatically — no extra user step and no network.
    private static func appendMetricKitSection(fileManager: FileManager, to lines: inout [String]) {
        lines.append("## metrickit_diagnostics")
        let summaries = MetricKitDiagnosticsStore.storedSummaryLines(fileManager: fileManager)
        guard !summaries.isEmpty else {
            lines.append("status=empty")
            lines.append("")
            return
        }
        lines.append("status=ok")
        lines.append("summary_count=\(summaries.count)")
        lines.append("```jsonl")
        lines.append(contentsOf: summaries)
        lines.append("```")
        lines.append("")
    }

    /// Reports the on-disk byte footprint of the app's data container so an
    /// unexpectedly large install (owner: "40GB") can be traced to the exact
    /// directory (Whisper models + their HuggingFace download cache, waveform cache,
    /// transcoded video temp files, autosave backups, diagnostics, …).
    private static func appendStorageAudit(fileManager: FileManager, to lines: inout [String]) {
        lines.append("## storage_audit")
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            lines.append("status=unavailable")
            lines.append("")
            return
        }
        let containerRoot = documents.deletingLastPathComponent()
        lines.append("status=ok")
        lines.append("container_total_bytes=\(directoryByteSize(at: containerRoot, fileManager: fileManager))")

        // Top-level container directories (Documents, Library, tmp, …).
        if let children = try? fileManager.contentsOfDirectory(
            at: containerRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) {
            for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let bytes = directoryByteSize(at: child, fileManager: fileManager)
                lines.append("dir=\(child.lastPathComponent) bytes=\(bytes)")
            }
        }

        // Named subtrees we expect to grow, reported by their absolute footprint.
        let named: [(String, URL)] = [
            ("whisper_models", documents.appendingPathComponent("WhisperModels", isDirectory: true)),
            ("caches", containerRoot.appendingPathComponent("Library/Caches", isDirectory: true)),
            ("tmp", containerRoot.appendingPathComponent("tmp", isDirectory: true))
        ]
        for (label, url) in named where fileManager.fileExists(atPath: url.path) {
            lines.append("subtree=\(label) bytes=\(directoryByteSize(at: url, fileManager: fileManager))")
        }

        // Largest individual files in the container (top 15) — pinpoints stray
        // transcodes / duplicated model blobs.
        var files: [(path: String, size: Int)] = []
        if let enumerator = fileManager.enumerator(
            at: containerRoot,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: []
        ) {
            for case let url as URL in enumerator {
                guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true, let size = values.fileSize else { continue }
                // The largest files in the container are usually the user's
                // imported media and project folders, so the leaf name (and any
                // user-named folder above it) is masked. The top-level bucket
                // plus extension and size still identify what is growing.
                let relative = url.path.replacingOccurrences(of: containerRoot.path, with: "")
                let topLevel = relative.split(separator: "/").first.map(String.init) ?? ""
                files.append(("~/\(topLevel) \(DiagnosticsUserContentMask.path(relative))", size))
            }
        }
        for entry in files.sorted(by: { $0.size > $1.size }).prefix(15) {
            lines.append("file=\(entry.path) bytes=\(entry.size)")
        }
        lines.append("")
    }

    private static func directoryByteSize(at url: URL, fileManager: FileManager) -> Int {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey],
            options: []
        ) else {
            return 0
        }
        var total = 0
        for case let child as URL in enumerator {
            let values = try? child.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            total += values?.totalFileAllocatedSize ?? values?.fileSize ?? 0
        }
        return total
    }

    private static func appendLogSection(
        title: String,
        url: URL,
        fileManager: FileManager,
        to lines: inout [String]
    ) {
        lines.append("## \(title)")
        lines.append("filename=\(url.lastPathComponent)")
        guard fileManager.fileExists(atPath: url.path) else {
            lines.append("status=missing")
            lines.append("")
            return
        }

        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        lines.append("status=ok")
        lines.append("bytes=\(size)")
        lines.append("```jsonl")
        if let logText = try? String(contentsOf: url, encoding: .utf8),
           !logText.isEmpty {
            lines.append(logText.trimmingCharacters(in: .newlines))
        }
        lines.append("```")
        lines.append("")
    }

    private static func filenameTimestamp(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}

nonisolated enum TaptionDiagnosticsLogICloudExporter {
    static let containerIdentifier = "iCloud.com.taption.studio"
    static let folderName = "TaptionLogs"

    typealias UbiquityTransfer = @Sendable (
        _ sourceURL: URL,
        _ destinationURL: URL
    ) throws -> Void

    struct ExportResult: Equatable, Sendable {
        let packageURL: URL
        let destinationURL: URL
        let folderURL: URL
    }

    enum UploadState: String, Equatable, Sendable {
        case queued
        case uploading
        case uploaded
        case failed
        case notUbiquitous = "not_ubiquitous"
        case statusUnavailable = "status_unavailable"
    }

    struct UploadStatus: Equatable, Sendable {
        let state: UploadState
        let isUbiquitousItem: Bool
        let isUploading: Bool
        let isUploaded: Bool
        let errorDescription: String?
    }

    enum ExportError: LocalizedError {
        case iCloudUnavailable

        var errorDescription: String? {
            switch self {
            case .iCloudUnavailable:
                return "iCloud Drive is unavailable. Check iCloud Drive is enabled for Taption on this iPad."
            }
        }
    }

    static func export(
        packageURL: URL,
        fileManager: FileManager = .default,
        ubiquityContainerURL: URL? = nil,
        stagingDirectoryURL: URL? = nil,
        transferItem: UbiquityTransfer? = nil
    ) throws -> ExportResult {
        let containerURL: URL
        if let ubiquityContainerURL {
            containerURL = ubiquityContainerURL
        } else if let resolvedContainerURL = fileManager.url(
            forUbiquityContainerIdentifier: containerIdentifier
        ) {
            containerURL = resolvedContainerURL
        } else {
            throw ExportError.iCloudUnavailable
        }

        let folderURL = containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        try fileManager.createDirectory(
            at: folderURL,
            withIntermediateDirectories: true
        )

        let destinationURL = availableDestinationURL(
            for: packageURL,
            in: folderURL,
            fileManager: fileManager
        )

        // `copyItem` into the ubiquity container only proves a local container
        // write. It does not request the document's ubiquitous transition and
        // the previous UI therefore reported "uploaded" even when no file ever
        // reached iCloud Drive. Keep the generated package intact, move a
        // staging copy with `setUbiquitous`, and report completion separately
        // from the later network upload state.
        let resolvedStagingDirectoryURL = stagingDirectoryURL
            ?? fileManager.temporaryDirectory
                .appendingPathComponent("TaptionDiagnosticsUpload", isDirectory: true)
        try fileManager.createDirectory(
            at: resolvedStagingDirectoryURL,
            withIntermediateDirectories: true
        )
        let stagingURL = resolvedStagingDirectoryURL
            .appendingPathComponent(
                ".icloud-upload-\(UUID().uuidString)-\(packageURL.lastPathComponent)",
                isDirectory: false
            )
        try fileManager.copyItem(at: packageURL, to: stagingURL)
        defer {
            if fileManager.fileExists(atPath: stagingURL.path) {
                try? fileManager.removeItem(at: stagingURL)
            }
        }
        if let transferItem {
            try transferItem(stagingURL, destinationURL)
        } else {
            try fileManager.setUbiquitous(
                true,
                itemAt: stagingURL,
                destinationURL: destinationURL
            )
        }
        return ExportResult(
            packageURL: packageURL,
            destinationURL: destinationURL,
            folderURL: folderURL
        )
    }

    /// An export must never delete an earlier remote log before the new
    /// ubiquitous transfer succeeds. Package names have one-second precision,
    /// so a quick retry can legitimately collide; keep both with a stable
    /// numeric suffix instead.
    private static func availableDestinationURL(
        for packageURL: URL,
        in folderURL: URL,
        fileManager: FileManager
    ) -> URL {
        let preferredURL = folderURL.appendingPathComponent(
            packageURL.lastPathComponent,
            isDirectory: false
        )
        guard fileManager.fileExists(atPath: preferredURL.path) else {
            return preferredURL
        }

        let originalFilename = packageURL.lastPathComponent
        let completeExtension: String
        if originalFilename.hasSuffix(".txt.gz") {
            completeExtension = ".txt.gz"
        } else if packageURL.pathExtension.isEmpty {
            completeExtension = ""
        } else {
            completeExtension = ".\(packageURL.pathExtension)"
        }
        let stem = String(originalFilename.dropLast(completeExtension.count))
        var suffix = 2
        while true {
            let filename = "\(stem)-\(suffix)\(completeExtension)"
            let candidate = folderURL.appendingPathComponent(
                filename,
                isDirectory: false
            )
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            suffix += 1
        }
    }

    static func uploadStatus(at destinationURL: URL) -> UploadStatus {
        do {
            let values = try destinationURL.resourceValues(
                forKeys: [
                    .isUbiquitousItemKey,
                    .ubiquitousItemIsUploadingKey,
                    .ubiquitousItemIsUploadedKey,
                    .ubiquitousItemUploadingErrorKey
                ]
            )
            let isUbiquitousItem = values.isUbiquitousItem ?? false
            let isUploading = values.ubiquitousItemIsUploading ?? false
            let isUploaded = values.ubiquitousItemIsUploaded ?? false
            let uploadingError = values.ubiquitousItemUploadingError
            let state: UploadState
            if uploadingError != nil {
                state = .failed
            } else if isUploaded {
                state = .uploaded
            } else if isUploading {
                state = .uploading
            } else if isUbiquitousItem {
                state = .queued
            } else {
                state = .notUbiquitous
            }
            return UploadStatus(
                state: state,
                isUbiquitousItem: isUbiquitousItem,
                isUploading: isUploading,
                isUploaded: isUploaded,
                errorDescription: uploadingError?.localizedDescription
            )
        } catch {
            return UploadStatus(
                state: .statusUnavailable,
                isUbiquitousItem: false,
                isUploading: false,
                isUploaded: false,
                errorDescription: error.localizedDescription
            )
        }
    }
}
