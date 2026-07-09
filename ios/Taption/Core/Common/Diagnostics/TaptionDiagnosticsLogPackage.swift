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
            return outputURL
        }

        let outputURL = outputDirectory
            .appendingPathComponent("\(baseName).txt", isDirectory: false)
        try contentData.write(to: outputURL, options: .atomic)
        return outputURL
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
        return lines.joined(separator: "\n")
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
