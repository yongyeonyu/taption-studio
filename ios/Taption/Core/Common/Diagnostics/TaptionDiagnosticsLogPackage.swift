import Foundation
import UIKit

/// iCloud Drive is off or unavailable on this device, but the package was
/// still written locally and can be handed to the user directly.
///
/// `url(forUbiquityContainerIdentifier:)` returns nil whenever iCloud Drive is
/// disabled or the user is not signed in — verified on the owner's iPad, where
/// the built binary DOES carry `iCloud.com.taption.studio` and `CloudDocuments`
/// (team 4FWG8XXYM7). The old behaviour threw and showed only an error alert,
/// leaving no way at all to get the logs off the device. The local package URL
/// is carried here so the UI can fall back to the share sheet.
enum TaptionDiagnosticsLogDeliveryError: LocalizedError {
    case iCloudUnavailable(localPackageURL: URL)

    var localPackageURL: URL? {
        if case .iCloudUnavailable(let url) = self { return url }
        return nil
    }

    var errorDescription: String? {
        switch self {
        case .iCloudUnavailable:
            return TaptionDiagnosticsLogICloudExporter.ExportError
                .iCloudUnavailable
                .errorDescription
        }
    }
}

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
        let baseName = "\(logPackageFilePrefix)\(filenameTimestamp(from: now))"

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

    /// Prefix of every package this build writes (W8, public name FINALiER).
    static let logPackageFilePrefix = "FINALiERLogs-"
    /// The prefix builds up to 00.03.78 wrote. Packages with it are still
    /// counted and pruned, so an update does not strand them.
    static let legacyLogPackageFilePrefix = "TaptionLogs-"

    static func isLogPackageFileName(_ name: String) -> Bool {
        (name.hasPrefix(logPackageFilePrefix) || name.hasPrefix(legacyLogPackageFilePrefix))
            && (name.hasSuffix(".txt.gz") || name.hasSuffix(".txt"))
    }

    private static func pruneOldLogPackages(in directory: URL, fileManager: FileManager) {
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let packages = files.filter { isLogPackageFileName($0.lastPathComponent) }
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
            "# FINALiER Diagnostics Log Package",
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
            ("whisper_models", containerRoot.appendingPathComponent("Library/Application Support/WhisperModels", isDirectory: true)),
            ("legacy_whisper_models", documents.appendingPathComponent("WhisperModels", isDirectory: true)),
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

enum TaptionExternalBugReportPolicy {
    static let coveredTime: TimeInterval = 24 * 60 * 60
    static let maximumUncompressedByteCount = 1_000_000
    static let maximumSourceTailByteCount = 2_000_000
    static let maximumRecordsPerStream = 100
    static let maximumRecordByteCount = 4_096
    static let attachmentMIMEType = "application/gzip"
}

enum TaptionExternalBugReportSanitizer {
    private static let categoricalKeys: Set<String> = [
        "action", "axis", "channel", "classification", "event_kind", "mode",
        "operation", "outcome", "phase", "reason_code", "result", "route",
        "source", "stage", "state", "status", "surface", "target", "type"
    ]
    private static let forbiddenKeyFragments = [
        "apple_id", "bookmark", "credential", "email", "filename", "memo",
        "name", "path", "secret", "subtitle", "text", "title", "token", "url"
    ]

    static func sanitizedJSONL(
        at url: URL,
        now: Date,
        fileManager: FileManager = .default
    ) throws -> [String] {
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let source = try Data(contentsOf: url, options: [.mappedIfSafe])
        let tail = AutomationLogTailPolicy.tailData(
            from: source,
            retainingAtMost: TaptionExternalBugReportPolicy.maximumSourceTailByteCount
        )
        guard let text = String(data: tail, encoding: .utf8) else {
            throw TaptionExternalBugReportPackageBuilder.PackageError.invalidSource
        }
        return text.split(separator: "\n")
            .compactMap { sanitizedRecord(String($0), now: now) }
            .suffix(TaptionExternalBugReportPolicy.maximumRecordsPerStream)
            .map { $0 }
    }

    static func sanitizedRecord(_ line: String, now: Date) -> String? {
        guard let data = line.data(using: .utf8),
              data.count <= TaptionExternalBugReportPolicy.maximumRecordByteCount,
              let object = try? JSONSerialization.jsonObject(with: data),
              let source = object as? [String: Any],
              let event = source["event"] as? String,
              isCodeToken(event),
              let timestamp = source["timestamp"] as? String,
              let date = parsedTimestamp(timestamp),
              date <= now.addingTimeInterval(60),
              date >= now.addingTimeInterval(-TaptionExternalBugReportPolicy.coveredTime) else {
            return nil
        }

        var sanitized: [String: Any] = [
            "event": event,
            "timestamp": timestamp
        ]
        for key in source.keys.sorted() where key != "event" && key != "timestamp" {
            guard isCodeKey(key), let value = source[key] else { continue }
            if let bool = value as? Bool {
                sanitized[key] = bool
            } else if let number = value as? NSNumber {
                sanitized[key] = number
            } else if let string = value as? String {
                sanitized[key] = sanitizedString(string, forKey: key)
            }
        }
        guard JSONSerialization.isValidJSONObject(sanitized),
              let output = try? JSONSerialization.data(
                withJSONObject: sanitized,
                options: [.sortedKeys]
              ),
              output.count <= TaptionExternalBugReportPolicy.maximumRecordByteCount else {
            return nil
        }
        return String(decoding: output, as: UTF8.self)
    }

    static func sanitizedMetricSummary(_ line: String, now: Date) -> String? {
        let allowedKeys: Set<String> = [
            "schema", "kind", "begin", "end", "appVersion", "appBuild",
            "crashCount", "hangCount", "cpuExceptionCount", "diskWriteExceptionCount",
            "abnormalExitCount", "watchdogExitCount", "memoryLimitExitCount",
            "crashSignatures"
        ]
        guard let data = line.data(using: .utf8),
              data.count <= TaptionExternalBugReportPolicy.maximumRecordByteCount,
              let object = try? JSONSerialization.jsonObject(with: data),
              let source = object as? [String: Any],
              Set(source.keys).isSubset(of: allowedKeys),
              let end = source["end"] as? String,
              let endDate = parsedTimestamp(end),
              endDate >= now.addingTimeInterval(-TaptionExternalBugReportPolicy.coveredTime),
              endDate <= now.addingTimeInterval(60) else {
            return nil
        }
        for key in ["schema", "kind", "begin", "end", "appVersion", "appBuild"] {
            guard let value = source[key] as? String, isCodeToken(value) else { return nil }
        }
        if let signatures = source["crashSignatures"] as? [String],
           !signatures.allSatisfy({ isCodeToken($0) }) {
            return nil
        }
        guard let output = try? JSONSerialization.data(
            withJSONObject: source,
            options: [.sortedKeys]
        ) else {
            return nil
        }
        return String(decoding: output, as: UTF8.self)
    }

    private static func sanitizedString(_ value: String, forKey key: String) -> String {
        let lowerKey = key.lowercased()
        let mustRedact = forbiddenKeyFragments.contains { lowerKey.contains($0) }
            || lowerKey.hasSuffix("_id")
            || lowerKey == "id"
        if !mustRedact, categoricalKeys.contains(lowerKey), isCodeToken(value) {
            return value
        }
        return "len=\(value.count) h=\(DiagnosticsUserContentMask.token(value))"
    }

    private static func isCodeKey(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 80 else { return false }
        return value.utf8.allSatisfy {
            ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90)
                || ($0 >= 97 && $0 <= 122) || $0 == 95
        }
    }

    private static func isCodeToken(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 96 else { return false }
        return value.utf8.allSatisfy {
            ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90)
                || ($0 >= 97 && $0 <= 122) || [43, 45, 46, 58, 95].contains($0)
        }
    }

    private static func parsedTimestamp(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}

@MainActor
enum TaptionExternalBugReportPackageBuilder {
    enum PackageError: Error {
        case invalidSource
        case sizeLimitExceeded
        case compressionFailed
        case readbackFailed
    }

    /// The exact sanitized report text, held in memory so Settings can show it
    /// for review before consent without creating a package on disk.
    static func makeReportText(
        fileManager: FileManager = .default,
        now: Date = Date(),
        automationLogURL: URL? = nil,
        interactionLogURL: URL? = nil,
        metricSummaryLines: [String]? = nil,
        supportSnapshot: BugReportSupportSnapshot = BugReportSupportSnapshot()
    ) throws -> String {
        let automationURL = automationLogURL ?? AutomationLogger.shared.logURL
        let interactionURL = interactionLogURL ?? InteractionDiagnosticsLogger.shared.logURL
        AutomationLogger.shared.flush()
        InteractionDiagnosticsLogger.shared.flush()

        let automationLines = try TaptionExternalBugReportSanitizer.sanitizedJSONL(
            at: automationURL,
            now: now,
            fileManager: fileManager
        )
        let interactionLines = try TaptionExternalBugReportSanitizer.sanitizedJSONL(
            at: interactionURL,
            now: now,
            fileManager: fileManager
        )
        let metricLines = (metricSummaryLines ?? MetricKitDiagnosticsStore.storedSummaryLines(
            fileManager: fileManager
        )).compactMap {
            TaptionExternalBugReportSanitizer.sanitizedMetricSummary($0, now: now)
        }

        return packageContents(
            now: now,
            automationLines: automationLines,
            interactionLines: interactionLines,
            metricLines: metricLines,
            supportSnapshot: supportSnapshot,
            fileManager: fileManager
        )
    }

    static func makePackage(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil,
        now: Date = Date(),
        automationLogURL: URL? = nil,
        interactionLogURL: URL? = nil,
        metricSummaryLines: [String]? = nil,
        supportSnapshot: BugReportSupportSnapshot = BugReportSupportSnapshot()
    ) throws -> URL {
        let contents = try makeReportText(
            fileManager: fileManager,
            now: now,
            automationLogURL: automationLogURL,
            interactionLogURL: interactionLogURL,
            metricSummaryLines: metricSummaryLines,
            supportSnapshot: supportSnapshot
        )
        let uncompressed = Data(contents.utf8)
        guard uncompressed.count <= TaptionExternalBugReportPolicy.maximumUncompressedByteCount else {
            throw PackageError.sizeLimitExceeded
        }
        guard let compressed = TaptionGzip.compressed(uncompressed),
              TaptionGzip.decompressed(
                compressed,
                maximumOutputByteCount: TaptionExternalBugReportPolicy.maximumUncompressedByteCount
              ) == uncompressed else {
            throw PackageError.compressionFailed
        }

        let directory = TaptionTemporaryWorkspace
            .diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("ExternalReports", isDirectory: true)
        try TaptionTemporaryWorkspace.ensureDirectory(directory, fileManager: fileManager)
        removeAbandonedPackages(in: directory, now: now, fileManager: fileManager)
        let outputURL = directory.appendingPathComponent(
            "FINALiERSupport-\(filenameTimestamp(from: now)).txt.gz",
            isDirectory: false
        )
        try compressed.write(to: outputURL, options: .atomic)
        guard let readback = try? Data(contentsOf: outputURL),
              readback == compressed,
              TaptionGzip.decompressed(
                readback,
                maximumOutputByteCount: TaptionExternalBugReportPolicy.maximumUncompressedByteCount
              ) == uncompressed else {
            try? fileManager.removeItem(at: outputURL)
            throw PackageError.readbackFailed
        }
        return outputURL
    }

    static func removePackage(_ url: URL, fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: url)
    }

    private static func packageContents(
        now: Date,
        automationLines: [String],
        interactionLines: [String],
        metricLines: [String],
        supportSnapshot: BugReportSupportSnapshot,
        fileManager: FileManager
    ) -> String {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        let containerBytes = documents.map {
            directoryByteSize(at: $0.deletingLastPathComponent(), fileManager: fileManager)
        }
        var lines = [
            "# FINALiER External Support Report",
            "schema=taption.external-support.v2",
            "generated_at=\(AutomationLogger.timestampString(from: now))",
            "covered_seconds=\(Int(TaptionExternalBugReportPolicy.coveredTime))",
            "app_version=\(AppVersion.bundleShortVersion)",
            "build_number=\(AppVersion.bundleBuildNumber)",
            "commit_sha=\(BuildInfo.commitSHA)",
            "system_name=\(UIDevice.current.systemName)",
            "system_version=\(UIDevice.current.systemVersion)",
            "device_class=\(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")",
            "locale=\(Locale.current.identifier)",
            "free_disk_bytes=\(BugReportEnvironment.freeDiskBytes(fileManager: fileManager).map(String.init) ?? "unavailable")",
            "container_total_bytes=\(containerBytes.map(String.init) ?? "unavailable")",
            "redaction=forced"
        ]
        lines += supportSnapshot.reportLines
        lines.append("")
        appendSection("recent_app_events", lines: automationLines, to: &lines)
        appendSection("recent_interaction_events", lines: interactionLines, to: &lines)
        appendSection("recent_crash_hang_summaries", lines: metricLines, to: &lines)
        return lines.joined(separator: "\n")
    }

    private static func appendSection(_ title: String, lines section: [String], to lines: inout [String]) {
        lines.append("## \(title)")
        lines.append("record_count=\(section.count)")
        lines.append("```jsonl")
        lines.append(contentsOf: section)
        lines.append("```")
        lines.append("")
    }

    private static func directoryByteSize(at url: URL, fileManager: FileManager) -> Int {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total = 0
        for case let child as URL in enumerator {
            let values = try? child.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            total += values?.totalFileAllocatedSize ?? values?.fileSize ?? 0
        }
        return total
    }

    private static func removeAbandonedPackages(
        in directory: URL,
        now: Date,
        fileManager: FileManager
    ) {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        // `TaptionSupport-` is the name earlier builds left behind.
        for url in urls where url.lastPathComponent.hasPrefix("FINALiERSupport-")
            || url.lastPathComponent.hasPrefix("TaptionSupport-") {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            if now.timeIntervalSince(modified) > TaptionExternalBugReportPolicy.coveredTime {
                try? fileManager.removeItem(at: url)
            }
        }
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
    /// iCloud Drive > FINALiER > FINALiERLogs. Builds up to 00.03.78 wrote to
    /// `TaptionLogs`; that folder is left as it is, never moved or deleted.
    static let folderName = "FINALiERLogs"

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
                return "iCloud Drive is unavailable. Check iCloud Drive is enabled for FINALiER on this iPad."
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
