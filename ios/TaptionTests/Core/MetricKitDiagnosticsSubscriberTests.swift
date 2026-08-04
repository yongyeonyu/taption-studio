import Foundation
import Testing
@testable import Taption

/// `MXMetricPayload` / `MXDiagnosticPayload` have no public initializer, so the
/// framework objects can never be built in a test. The subscriber therefore
/// reduces them to `MetricKitPayloadSnapshot` at the boundary and every decision
/// worth pinning — the summary mapping, the retention policy and the on-disk
/// round trip — is exercised here over that DTO instead.
struct MetricKitDiagnosticsSubscriberTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MetricKitDiagnosticsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: - Mapper

    @Test func diagnosticPayloadMapsCrashHangAndCPUExceptionCounts() {
        let begin = Date(timeIntervalSince1970: 1_770_000_000)
        var snapshot = MetricKitPayloadSnapshot(
            kind: .diagnostic,
            begin: begin,
            end: begin.addingTimeInterval(86_400)
        )
        snapshot.crashCount = 2
        snapshot.hangCount = 3
        snapshot.cpuExceptionCount = 1
        snapshot.diskWriteExceptionCount = 4
        snapshot.crashSignatures = ["1-5-11", "1-5-11"]

        let summary = MetricKitDiagnosticsSummaryMapper.summary(
            from: snapshot,
            appVersion: "00.00.33",
            appBuild: "34"
        )

        #expect(summary.schema == "taption.metrickit.summary.v1")
        #expect(summary.kind == "diagnostic")
        #expect(summary.crashCount == 2)
        #expect(summary.hangCount == 3)
        #expect(summary.cpuExceptionCount == 1)
        #expect(summary.diskWriteExceptionCount == 4)
        #expect(summary.crashSignatures == ["1-5-11", "1-5-11"])
        #expect(summary.appVersion == "00.00.33")
        #expect(summary.appBuild == "34")
        #expect(summary.hasFailureEvidence)
        #expect(summary.begin == AutomationLogger.timestampString(from: begin))
    }

    @Test func metricPayloadMapsAbnormalExitCountsAndStaysFailureFreeWhenQuiet() {
        let begin = Date(timeIntervalSince1970: 1_770_000_000)
        var snapshot = MetricKitPayloadSnapshot(kind: .metric, begin: begin, end: begin)
        snapshot.abnormalExitCount = 1
        snapshot.watchdogExitCount = 2
        snapshot.memoryLimitExitCount = 3

        let summary = MetricKitDiagnosticsSummaryMapper.summary(
            from: snapshot,
            appVersion: "v",
            appBuild: "b"
        )
        #expect(summary.kind == "metric")
        #expect(summary.abnormalExitCount == 1)
        #expect(summary.watchdogExitCount == 2)
        #expect(summary.memoryLimitExitCount == 3)
        #expect(summary.hasFailureEvidence)

        let quiet = MetricKitDiagnosticsSummaryMapper.summary(
            from: MetricKitPayloadSnapshot(kind: .metric, begin: begin, end: begin),
            appVersion: "v",
            appBuild: "b"
        )
        #expect(!quiet.hasFailureEvidence)
    }

    @Test func mapperClampsNegativeCountsAndCapsCrashSignatures() {
        var snapshot = MetricKitPayloadSnapshot(kind: .diagnostic, begin: Date(), end: Date())
        snapshot.crashCount = -5
        snapshot.crashSignatures = (0..<20).map { "sig-\($0)" }

        let summary = MetricKitDiagnosticsSummaryMapper.summary(
            from: snapshot,
            appVersion: "v",
            appBuild: "b",
            signatureLimit: 8
        )
        #expect(summary.crashCount == 0)
        #expect(summary.crashSignatures.count == 8)
    }

    @Test func summaryCarriesNoUserContentFields() throws {
        var snapshot = MetricKitPayloadSnapshot(kind: .diagnostic, begin: Date(), end: Date())
        snapshot.crashCount = 1
        snapshot.crashSignatures = ["1-5-11"]
        let summary = MetricKitDiagnosticsSummaryMapper.summary(
            from: snapshot,
            appVersion: "v",
            appBuild: "b"
        )
        let encoded = try JSONEncoder().encode(summary)
        let object = try #require(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        // Only counts, dates, versions and numeric signatures are persisted, so
        // a package built from these files cannot leak media or subtitle text.
        let allowedKeys: Set<String> = [
            "schema", "kind", "begin", "end", "appVersion", "appBuild",
            "crashCount", "hangCount", "cpuExceptionCount", "diskWriteExceptionCount",
            "abnormalExitCount", "watchdogExitCount", "memoryLimitExitCount",
            "crashSignatures"
        ]
        #expect(Set(object.keys) == allowedKeys)
    }

    // MARK: - Retention policy

    @Test func retentionKeepsTheNewestTwentySummaries() {
        let base = Date(timeIntervalSince1970: 1_770_000_000)
        let entries = (0..<25).map { index in
            MetricKitDiagnosticsRetentionPolicy.Entry(
                name: "metrickit-\(index).json",
                modifiedAt: base.addingTimeInterval(Double(index))
            )
        }
        let pruned = MetricKitDiagnosticsRetentionPolicy.entriesToPrune(entries)
        #expect(MetricKitDiagnosticsRetentionPolicy.retainedFileCount == 20)
        #expect(pruned.count == 5)
        // The five oldest go, the newest twenty stay.
        #expect(Set(pruned.map(\.name)) == Set((0..<5).map { "metrickit-\($0).json" }))
    }

    @Test func retentionIsANoOpBelowTheCapAndBreaksTiesDeterministically() {
        let stamp = Date(timeIntervalSince1970: 1_770_000_000)
        let underCap = (0..<20).map {
            MetricKitDiagnosticsRetentionPolicy.Entry(name: "metrickit-\($0).json", modifiedAt: stamp)
        }
        #expect(MetricKitDiagnosticsRetentionPolicy.entriesToPrune(underCap).isEmpty)

        let tied = [
            MetricKitDiagnosticsRetentionPolicy.Entry(name: "metrickit-a.json", modifiedAt: stamp),
            MetricKitDiagnosticsRetentionPolicy.Entry(name: "metrickit-b.json", modifiedAt: stamp),
            MetricKitDiagnosticsRetentionPolicy.Entry(name: "metrickit-c.json", modifiedAt: stamp)
        ]
        // Equal timestamps resolve on the name, newest-name-first.
        #expect(
            MetricKitDiagnosticsRetentionPolicy.entriesToPrune(tied, retaining: 1).map(\.name)
                == ["metrickit-b.json", "metrickit-a.json"]
        )
        #expect(MetricKitDiagnosticsRetentionPolicy.entriesToPrune(tied, retaining: 0).count == 3)
    }

    // MARK: - Store

    @Test func persistWritesJSONIntoTheDiagnosticsDirectoryAndPrunes() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let base = Date(timeIntervalSince1970: 1_770_000_000)
        for index in 0..<24 {
            var snapshot = MetricKitPayloadSnapshot(kind: .diagnostic, begin: base, end: base)
            snapshot.crashCount = index
            try MetricKitDiagnosticsStore.persist(
                MetricKitDiagnosticsSummaryMapper.summary(
                    from: snapshot,
                    appVersion: "00.00.33",
                    appBuild: "34"
                ),
                receivedAt: base.addingTimeInterval(Double(index)),
                uniqueSuffix: String(format: "%04d", index),
                directoryURL: directory
            )
        }

        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.count == MetricKitDiagnosticsRetentionPolicy.retainedFileCount)
        #expect(files.allSatisfy { $0.hasPrefix("metrickit-") && $0.hasSuffix(".json") })

        let lines = MetricKitDiagnosticsStore.storedSummaryLines(directoryURL: directory)
        #expect(lines.count == MetricKitDiagnosticsRetentionPolicy.retainedFileCount)
        #expect(lines.allSatisfy { $0.contains("taption.metrickit.summary.v1") })
    }

    @Test func storeDirectoryIsTheDirectoryTheLogPackageReads() {
        let base = URL(fileURLWithPath: "/tmp/metrickit-store-probe", isDirectory: true)
        let diagnostics = TaptionTemporaryWorkspace.diagnosticsDirectory(baseDirectoryURL: base)
        #expect(
            MetricKitDiagnosticsStore.directory(baseDirectoryURL: base)
                == diagnostics.appendingPathComponent("MetricKit", isDirectory: true)
        )
        // The automation/interaction logs the package embeds live under the same
        // diagnostics root, which is what makes the evidence travel for free.
        #expect(
            TaptionTemporaryWorkspace.automationLogDirectory(baseDirectoryURL: base)
                .deletingLastPathComponent() == diagnostics
        )
    }

    @Test func storedSummaryLinesAreEmptyWhenNoPayloadArrived() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(MetricKitDiagnosticsStore.storedSummaryLines(directoryURL: directory).isEmpty)
    }

    @Test func logPackageEmbedsTheMetricKitSection() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift"
                ),
            encoding: .utf8
        )
        #expect(source.contains("appendMetricKitSection"))
        #expect(source.contains("MetricKitDiagnosticsStore.storedSummaryLines"))
        #expect(source.contains("## metrickit_diagnostics"))
    }
}
