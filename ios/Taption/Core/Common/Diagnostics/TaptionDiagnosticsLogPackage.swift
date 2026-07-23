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
            "admin_mode=\(AppEnvironment.adminModeOverride == true)",
            "device_model=\(UIDevice.current.model)",
            "system_name=\(UIDevice.current.systemName)",
            "system_version=\(UIDevice.current.systemVersion)",
            ""
        ]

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
                files.append((url.path.replacingOccurrences(of: containerRoot.path, with: "~"), size))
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

enum TaptionDiagnosticsLogICloudExporter {
    static let containerIdentifier = "iCloud.com.taption.app"
    static let folderName = "TaptionLogs"

    struct ExportResult: Equatable {
        let packageURL: URL
        let destinationURL: URL
        let folderURL: URL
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
        ubiquityContainerURL: URL? = nil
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

        let destinationURL = folderURL
            .appendingPathComponent(packageURL.lastPathComponent, isDirectory: false)
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: packageURL, to: destinationURL)
        return ExportResult(
            packageURL: packageURL,
            destinationURL: destinationURL,
            folderURL: folderURL
        )
    }
}
