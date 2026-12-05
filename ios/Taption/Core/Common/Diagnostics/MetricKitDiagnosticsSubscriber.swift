import Foundation
import MetricKit
import TaptionFileSupportKit

/// MetricKit-free description of one received payload.
///
/// `MXMetricPayload` and `MXDiagnosticPayload` have no public initializer, so
/// they can never be constructed inside a unit test. The subscriber therefore
/// reduces the framework objects to this DTO at the boundary and every decision
/// that matters — the summary mapping and the retention policy — is a pure
/// function over the DTO, which tests exercise directly.
struct MetricKitPayloadSnapshot: Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case metric
        case diagnostic
    }

    let kind: Kind
    let begin: Date
    let end: Date
    /// `MXCrashDiagnostic` count.
    var crashCount: Int = 0
    /// `MXHangDiagnostic` count.
    var hangCount: Int = 0
    /// `MXCPUExceptionDiagnostic` count.
    var cpuExceptionCount: Int = 0
    /// `MXDiskWriteExceptionDiagnostic` count.
    var diskWriteExceptionCount: Int = 0
    /// `MXAppExitMetric` abnormal termination totals (metric payloads only).
    var abnormalExitCount: Int = 0
    var watchdogExitCount: Int = 0
    var memoryLimitExitCount: Int = 0
    /// Numeric crash signatures only (`exceptionType-exceptionCode-signal`).
    /// Never a symbol, path or termination string, so a stored summary cannot
    /// carry user content into a shared log package.
    var crashSignatures: [String] = []
}

/// One persisted MetricKit summary. Compact on purpose: the package embeds these
/// verbatim, so only counts, dates and numeric signatures are recorded.
struct MetricKitDiagnosticSummary: Codable, Equatable, Sendable {
    static let schema = "taption.metrickit.summary.v1"

    let schema: String
    let kind: String
    let begin: String
    let end: String
    let appVersion: String
    let appBuild: String
    let crashCount: Int
    let hangCount: Int
    let cpuExceptionCount: Int
    let diskWriteExceptionCount: Int
    let abnormalExitCount: Int
    let watchdogExitCount: Int
    let memoryLimitExitCount: Int
    let crashSignatures: [String]

    /// True when the payload carries at least one piece of failure evidence.
    /// Payload-empty summaries are still stored so a quiet period is provable.
    var hasFailureEvidence: Bool {
        crashCount + hangCount + cpuExceptionCount + diskWriteExceptionCount
            + abnormalExitCount + watchdogExitCount + memoryLimitExitCount > 0
    }
}

/// Pure payload -> summary mapping.
enum MetricKitDiagnosticsSummaryMapper {
    static func summary(
        from snapshot: MetricKitPayloadSnapshot,
        appVersion: String,
        appBuild: String,
        signatureLimit: Int = 8
    ) -> MetricKitDiagnosticSummary {
        MetricKitDiagnosticSummary(
            schema: MetricKitDiagnosticSummary.schema,
            kind: snapshot.kind.rawValue,
            begin: AutomationLogger.timestampString(from: snapshot.begin),
            end: AutomationLogger.timestampString(from: snapshot.end),
            appVersion: appVersion,
            appBuild: appBuild,
            crashCount: max(0, snapshot.crashCount),
            hangCount: max(0, snapshot.hangCount),
            cpuExceptionCount: max(0, snapshot.cpuExceptionCount),
            diskWriteExceptionCount: max(0, snapshot.diskWriteExceptionCount),
            abnormalExitCount: max(0, snapshot.abnormalExitCount),
            watchdogExitCount: max(0, snapshot.watchdogExitCount),
            memoryLimitExitCount: max(0, snapshot.memoryLimitExitCount),
            crashSignatures: Array(snapshot.crashSignatures.prefix(max(0, signatureLimit)))
        )
    }

    /// Sortable, collision-free filename. The timestamp prefix keeps directory
    /// order equal to chronological order even when modification dates tie.
    static func filename(
        for summary: MetricKitDiagnosticSummary,
        receivedAt: Date,
        uniqueSuffix: String
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "metrickit-\(formatter.string(from: receivedAt))-\(summary.kind)-\(uniqueSuffix).json"
    }
}

/// Pure retention policy for the stored summaries.
enum MetricKitDiagnosticsRetentionPolicy {
    /// Cap requested by the owner: keep the most recent 20 summaries and prune
    /// the rest. MetricKit delivers at most one payload set per day, so 20 files
    /// is roughly three weeks of crash/hang evidence for a few kilobytes.
    static let retainedFileCount = 20

    struct Entry: Equatable, Sendable {
        let name: String
        let modifiedAt: Date
    }

    /// Entries to delete, oldest first. Ties break on the name so the result is
    /// deterministic regardless of filesystem enumeration order.
    static func entriesToPrune(
        _ entries: [Entry],
        retaining limit: Int = retainedFileCount
    ) -> [Entry] {
        let resolvedLimit = max(0, limit)
        guard entries.count > resolvedLimit else { return [] }
        let newestFirst = entries.sorted { lhs, rhs in
            if lhs.modifiedAt == rhs.modifiedAt {
                return lhs.name > rhs.name
            }
            return lhs.modifiedAt > rhs.modifiedAt
        }
        return Array(newestFirst.dropFirst(resolvedLimit))
    }
}

/// Filesystem side of the MetricKit lane. Writes into the diagnostics directory
/// the log package builder already reads, so every future `FINALiERLogs-*.txt.gz`
/// carries the crash/hang evidence without any extra user step.
enum MetricKitDiagnosticsStore {
    static let folderName = "MetricKit"

    static func directory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        TaptionTemporaryWorkspace
            .diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    @discardableResult
    static func persist(
        _ summary: MetricKitDiagnosticSummary,
        receivedAt: Date = Date(),
        uniqueSuffix: String = UUID().uuidString.prefix(8).lowercased(),
        fileManager: FileManager = .default,
        directoryURL: URL? = nil
    ) throws -> URL {
        let resolvedDirectory = directoryURL ?? directory(fileManager: fileManager)
        try TaptionTemporaryWorkspace.ensureDirectory(resolvedDirectory, fileManager: fileManager)
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        let outputURL = resolvedDirectory.appendingPathComponent(
            MetricKitDiagnosticsSummaryMapper.filename(
                for: summary,
                receivedAt: receivedAt,
                uniqueSuffix: uniqueSuffix
            ),
            isDirectory: false
        )
        try encoder.encode(summary).write(to: outputURL, options: .atomic)
        prune(directoryURL: resolvedDirectory, fileManager: fileManager)
        return outputURL
    }

    static func prune(
        directoryURL: URL,
        fileManager: FileManager = .default,
        retaining limit: Int = MetricKitDiagnosticsRetentionPolicy.retainedFileCount
    ) {
        guard let files = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let entries = files
            .filter { $0.lastPathComponent.hasPrefix("metrickit-") && $0.pathExtension == "json" }
            .map { url in
                MetricKitDiagnosticsRetentionPolicy.Entry(
                    name: url.lastPathComponent,
                    modifiedAt: (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast
                )
            }
        let stale = Set(
            MetricKitDiagnosticsRetentionPolicy.entriesToPrune(entries, retaining: limit).map(\.name)
        )
        for url in files where stale.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
        }
    }

    /// Stored summaries, newest first, as raw JSON lines for the log package.
    static func storedSummaryLines(
        fileManager: FileManager = .default,
        directoryURL: URL? = nil,
        limit: Int = MetricKitDiagnosticsRetentionPolicy.retainedFileCount
    ) -> [String] {
        let resolvedDirectory = directoryURL ?? directory(fileManager: fileManager)
        guard let files = try? fileManager.contentsOfDirectory(
            at: resolvedDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return files
            .filter { $0.lastPathComponent.hasPrefix("metrickit-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(max(0, limit))
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// Registers Taption with `MXMetricManager` and persists a compact summary of
/// every delivered payload. No third-party SDK and no network: the summaries
/// only ever land in the local diagnostics directory.
final class MetricKitDiagnosticsSubscriber: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = MetricKitDiagnosticsSubscriber()

    private let lock = NSLock()
    private var isRegistered = false

    /// Called once from the app entry point.
    static func registerAtStartup() {
        shared.register()
    }

    func register() {
        lock.lock()
        let alreadyRegistered = isRegistered
        isRegistered = true
        lock.unlock()
        guard !alreadyRegistered else { return }
        MXMetricManager.shared.add(self)
        AutomationLogger.shared.log(
            "metrickit_subscriber_registered",
            fields: [
                "retained_summary_count": .int(MetricKitDiagnosticsRetentionPolicy.retainedFileCount),
                "status": .string("ok")
            ]
        )
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            store(Self.snapshot(from: payload))
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            store(Self.snapshot(from: payload))
        }
    }

    private func store(_ snapshot: MetricKitPayloadSnapshot) {
        let summary = MetricKitDiagnosticsSummaryMapper.summary(
            from: snapshot,
            appVersion: AppVersion.bundleShortVersion,
            appBuild: AppVersion.bundleBuildNumber
        )
        var status = "ok"
        do {
            try MetricKitDiagnosticsStore.persist(summary)
        } catch {
            status = "write_failed"
        }
        AutomationLogger.shared.log(
            "metrickit_payload_received",
            fields: [
                "kind": .string(summary.kind),
                "crash_count": .int(summary.crashCount),
                "hang_count": .int(summary.hangCount),
                "cpu_exception_count": .int(summary.cpuExceptionCount),
                "disk_write_exception_count": .int(summary.diskWriteExceptionCount),
                "abnormal_exit_count": .int(summary.abnormalExitCount),
                "watchdog_exit_count": .int(summary.watchdogExitCount),
                "memory_limit_exit_count": .int(summary.memoryLimitExitCount),
                "has_failure_evidence": .bool(summary.hasFailureEvidence),
                "status": .string(status)
            ]
        )
    }

    // MARK: - MetricKit -> DTO boundary

    private static func snapshot(from payload: MXDiagnosticPayload) -> MetricKitPayloadSnapshot {
        var snapshot = MetricKitPayloadSnapshot(
            kind: .diagnostic,
            begin: payload.timeStampBegin,
            end: payload.timeStampEnd
        )
        let crashes = payload.crashDiagnostics ?? []
        snapshot.crashCount = crashes.count
        snapshot.hangCount = payload.hangDiagnostics?.count ?? 0
        snapshot.cpuExceptionCount = payload.cpuExceptionDiagnostics?.count ?? 0
        snapshot.diskWriteExceptionCount = payload.diskWriteExceptionDiagnostics?.count ?? 0
        snapshot.crashSignatures = crashes.map { crash in
            let type = crash.exceptionType?.intValue ?? -1
            let code = crash.exceptionCode?.intValue ?? -1
            let signal = crash.signal?.intValue ?? -1
            return "\(type)-\(code)-\(signal)"
        }
        return snapshot
    }

    private static func snapshot(from payload: MXMetricPayload) -> MetricKitPayloadSnapshot {
        var snapshot = MetricKitPayloadSnapshot(
            kind: .metric,
            begin: payload.timeStampBegin,
            end: payload.timeStampEnd
        )
        let foreground = payload.applicationExitMetrics?.foregroundExitData
        let background = payload.applicationExitMetrics?.backgroundExitData
        snapshot.abnormalExitCount =
            (foreground?.cumulativeAbnormalExitCount ?? 0) + (background?.cumulativeAbnormalExitCount ?? 0)
        snapshot.watchdogExitCount =
            (foreground?.cumulativeAppWatchdogExitCount ?? 0) + (background?.cumulativeAppWatchdogExitCount ?? 0)
        snapshot.memoryLimitExitCount =
            (foreground?.cumulativeMemoryResourceLimitExitCount ?? 0)
            + (background?.cumulativeMemoryResourceLimitExitCount ?? 0)
        return snapshot
    }
}
