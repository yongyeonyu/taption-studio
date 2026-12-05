import Foundation
import Testing
@testable import Taption

struct AutomationLoggerTests {
    @Test func writesFlatJsonLine() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(
            outputURL: url,
            clock: { Date(timeIntervalSince1970: 1_800_000_000) }
        )

        try logger.reset()
        logger.log(
            "srt_loaded",
            fields: [
                "filename": .string("sample.srt"),
                "segment_count": .int(3),
                "first_start": .double(0.25),
                "status": .string("ok")
            ]
        )
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 1)
        #expect(records[0]["event"] as? String == "srt_loaded")
        #expect(records[0]["filename"] as? String == "sample.srt")
        #expect(records[0]["segment_count"] as? Int == 3)
        #expect(records[0]["first_start"] as? Double == 0.25)
        #expect(records[0]["status"] as? String == "ok")
        #expect((records[0]["automation_session_id"] as? String)?.isEmpty == false)
        #expect((records[0]["timestamp"] as? String)?.isEmpty == false)
    }

    @Test func nonFiniteDoubleCannotBlockLaterDiagnosticRecords() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(outputURL: url)

        try logger.reset()
        logger.log(
            "non_finite_geometry",
            fields: [
                "nan": .double(.nan),
                "positive_infinity": .double(.infinity),
                "negative_infinity": .double(-.infinity)
            ]
        )
        logger.log("following_valid_record", fields: ["value": .double(2.5)])
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 2)
        #expect(records[0]["nan"] as? Double == -1)
        #expect(records[0]["positive_infinity"] as? Double == -1)
        #expect(records[0]["negative_infinity"] as? Double == -1)
        #expect(records[1]["event"] as? String == "following_valid_record")
        #expect(records[1]["value"] as? Double == 2.5)
    }

    @Test func automationAndInteractionLogsShareSessionID() throws {
        let automationURL = temporaryLogURL()
        let interactionURL = temporaryLogURL(filename: "input.jsonl")
        let automationLogger = AutomationLogger(outputURL: automationURL)
        let interactionLogger = InteractionDiagnosticsLogger(outputURL: interactionURL)

        try automationLogger.reset()
        automationLogger.log("app_launched")
        interactionLogger.log("input_touch_trackpad", flush: true)
        automationLogger.flush()
        interactionLogger.flush()

        let automationRecords = try readRecords(from: automationURL)
        let interactionRecords = try readRecords(from: interactionURL)
        let automationSessionID = automationRecords[0]["automation_session_id"] as? String
        let interactionSessionID = interactionRecords[0]["automation_session_id"] as? String

        #expect(automationSessionID?.isEmpty == false)
        #expect(automationSessionID == interactionSessionID)
    }

    @Test func bothJsonlWritersMaskSourceKeyAndReasonBeforeDisk() throws {
        let automationURL = temporaryLogURL()
        let interactionURL = temporaryLogURL(filename: "input.jsonl")
        let mask: @Sendable ([String: AutomationLogValue]) -> [String: AutomationLogValue] = {
            DiagnosticsUserContentMaskPolicy.maskedFields($0)
        }
        let automationLogger = AutomationLogger(
            outputURL: automationURL,
            fieldMask: mask
        )
        let interactionLogger = InteractionDiagnosticsLogger(
            outputURL: interactionURL,
            fieldMask: mask
        )
        let sourceKey = "file:///var/mobile/대표님/비공개.mov"
        let reason = "비공개.mov could not be opened"

        automationLogger.log(
            "privacy_readback",
            fields: [
                "source_key": .string(sourceKey),
                "reason": .string(reason)
            ]
        )
        interactionLogger.log(
            "privacy_readback",
            fields: [
                "source_key": .string(sourceKey),
                "reason": .string(reason)
            ],
            flush: true
        )
        automationLogger.flush()
        interactionLogger.flush()

        for record in try readRecords(from: automationURL)
            + readRecords(from: interactionURL) {
            #expect(
                record["source_key"] as? String
                    == DiagnosticsUserContentMask.text(sourceKey)
            )
            #expect(
                record["reason"] as? String
                    == DiagnosticsUserContentMask.text(reason)
            )
            #expect(!(record["source_key"] as? String ?? "").contains("비공개"))
            #expect(!(record["reason"] as? String ?? "").contains("비공개"))
        }
    }

    @Test func appendsOneEventPerLine() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(outputURL: url)

        try logger.reset()
        logger.log("app_launched", fields: ["version": .string("00.00.00")])
        logger.log("screen_viewed", fields: ["screen": .string("editor")])
        logger.flush()

        let lines = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].contains(#""event":"app_launched""#))
        #expect(lines[1].contains(#""event":"screen_viewed""#))
    }

    @Test func resetTruncatesLogAfterRetainedAppendHandleWasOpened() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(outputURL: url)

        logger.log("before_reset")
        try logger.reset()
        logger.log("after_reset")
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 1)
        #expect(records[0]["event"] as? String == "after_reset")
    }

    @Test func pathTailKeepsOnlyFilename() {
        let url = URL(fileURLWithPath: "/Users/example/private/movie.srt")
        #expect(AutomationLogger.pathTail(url) == "movie.srt")
    }

    @Test func interactionDiagnosticsBuffersUntilFlush() throws {
        let url = temporaryLogURL(filename: "input.jsonl")
        let logger = InteractionDiagnosticsLogger(
            outputURL: url,
            clock: { Date(timeIntervalSince1970: 1_800_000_100) }
        )

        logger.log(
            "input_keyboard",
            fields: [
                "input_kind": .string("keyboard"),
                "screen_mode": .string("editor_text_editing")
            ]
        )

        #expect(!FileManager.default.fileExists(atPath: url.path))
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 1)
        #expect(records[0]["event"] as? String == "input_keyboard")
        #expect(records[0]["input_kind"] as? String == "keyboard")
        #expect(records[0]["screen_mode"] as? String == "editor_text_editing")
    }

    @Test func interactionDiagnosticsFlushesAtThreshold() throws {
        let url = temporaryLogURL(filename: "input.jsonl")
        let logger = InteractionDiagnosticsLogger(outputURL: url)

        for index in 0..<8 {
            logger.log(
                "input_touch_trackpad",
                fields: ["index": .int(index)]
            )
        }
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 8)
    }

    @Test func interactionSparseTailFlushesWithoutAnotherInput() async throws {
        let url = temporaryLogURL(filename: "idle-input.jsonl")
        let logger = InteractionDiagnosticsLogger(
            outputURL: url,
            clock: { Date(timeIntervalSince1970: 1_800_000_100) },
            flushInterval: 0.02
        )
        logger.log("last_edit", fields: ["index": .int(7)])
        // No second input, wall-clock advance or explicit flush: the idle
        // deadline itself must publish the final record.
        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: url.path) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let rows = try readRecords(from: url)
        #expect(rows.count == 1)
        #expect(rows.first?["index"] as? Int == 7)
        #expect(rows.first?["log_sequence"] as? Int == 0)
        withExtendedLifetime(logger) {}
    }

    @Test func interactionDeadlineAndExplicitFlushKeepOneOrderedCopy() async throws {
        let url = temporaryLogURL(filename: "flush-race.jsonl")
        let logger = InteractionDiagnosticsLogger(outputURL: url, flushInterval: 0.002)
        DispatchQueue.concurrentPerform(iterations: 64) { index in
            logger.log("edit", fields: ["index": .int(index)])
            if index.isMultiple(of: 3) { logger.flush() }
        }
        try await Task.sleep(for: .milliseconds(20))
        logger.flush()
        let rows = try readRecords(from: url)
        #expect(rows.count == 64)
        #expect(rows.compactMap { $0["log_sequence"] as? Int } == Array(0..<64))
        #expect(Set(rows.compactMap { $0["index"] as? Int }) == Set(0..<64))
    }

    @Test(.tags(.timingSensitive)) func interactionDiscardInvalidatesTheIdleDeadline() async throws {
        let url = temporaryLogURL(filename: "discard-idle.jsonl")
        let logger = InteractionDiagnosticsLogger(outputURL: url, flushInterval: 0.02)
        logger.log("discarded_edit")
        logger.discardBufferedRecords()
        try await Task.sleep(for: .milliseconds(40))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        logger.log("retained_edit")
        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: url.path) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let rows = try readRecords(from: url)
        #expect(rows.count == 1)
        #expect(rows.first?["event"] as? String == "retained_edit")
        #expect(rows.first?["log_sequence"] as? Int == 1)
        withExtendedLifetime(logger) {}
    }

    @Test func interactionDiagnosticsExplicitFlushDrainsQueuedWrites() throws {
        let url = temporaryLogURL(filename: "input.jsonl")
        let logger = InteractionDiagnosticsLogger(outputURL: url)

        logger.log("input_touch_trackpad", fields: ["index": .int(0)], flush: true)
        logger.log("input_touch_trackpad", fields: ["index": .int(1)], flush: true)
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 2)
        #expect(records[0]["log_sequence"] as? Int == 0)
        #expect(records[1]["log_sequence"] as? Int == 1)
    }

    @Test func interactionTimestampFormattingStaysOffCallingThread() throws {
        let url = temporaryLogURL(filename: "input.jsonl")
        let formatterEntered = DispatchSemaphore(value: 0)
        let allowFormatterToFinish = DispatchSemaphore(value: 0)
        let logger = InteractionDiagnosticsLogger(
            outputURL: url,
            timestampString: { date in
                formatterEntered.signal()
                _ = allowFormatterToFinish.wait(timeout: .now() + 1)
                return AutomationLogger.timestampString(from: date)
            }
        )

        let logCallReturned = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInteractive).async {
            logger.log("input_touch_trackpad", flush: true)
            logCallReturned.signal()
        }
        #expect(formatterEntered.wait(timeout: .now() + 1) == .success)
        #expect(
            logCallReturned.wait(timeout: .now() + 1) == .success,
            "log() must return while the writer-only formatter is still blocked"
        )
        allowFormatterToFinish.signal()
        logger.flush()

        let records = try readRecords(from: url)
        #expect(records.count == 1)
        #expect((records[0]["timestamp"] as? String)?.isEmpty == false)
    }

    @Test func interactionHotPathSamplerAdmitsTenHertzAndAlwaysAdmitsFinalRecord() {
        let logger = InteractionDiagnosticsLogger(
            outputURL: temporaryLogURL(filename: "input.jsonl")
        )

        #expect(logger.shouldEmitHotPathSample(key: "scrub", force: false, uptime: 10))
        #expect(!logger.shouldEmitHotPathSample(key: "scrub", force: false, uptime: 10.05))
        #expect(logger.shouldEmitHotPathSample(key: "scrub", force: false, uptime: 10.101))
        #expect(logger.shouldEmitHotPathSample(key: "scrub", force: true, uptime: 10.11))
        #expect(!logger.shouldEmitHotPathSample(key: "scrub", force: false, uptime: 10.12))
        #expect(logger.shouldEmitHotPathSample(key: "other", force: false, uptime: 10.12))
    }

    @MainActor
    @Test func diagnosticsLogPackageIncludesAutomationAndInteractionLogs() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let automationURL = baseDirectory
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("latest.jsonl")
        let interactionURL = baseDirectory
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("input.jsonl")
        try TaptionTemporaryWorkspace.ensureDirectory(automationURL.deletingLastPathComponent())
        try Data(#"{"event":"sample_automation"}\#n"#.utf8).write(to: automationURL)
        try Data(#"{"event":"sample_interaction"}\#n"#.utf8).write(to: interactionURL)

        let packageURL = try TaptionDiagnosticsLogPackageBuilder.makePackage(
            baseDirectoryURL: baseDirectory,
            now: Date(timeIntervalSince1970: 1_800_000_200),
            automationLogURL: automationURL,
            interactionLogURL: interactionURL
        )

        // The package is now saved gzip-compressed (owner request). Decompress and
        // verify the content round-trips, which also exercises the gzip encoder.
        #expect(packageURL.lastPathComponent.hasPrefix("FINALiERLogs-"))
        #expect(packageURL.lastPathComponent.hasSuffix(".txt.gz"))
        let packageData = try Data(contentsOf: packageURL)
        #expect(packageData[packageData.startIndex] == 0x1f)
        #expect(packageData[packageData.startIndex + 1] == 0x8b)
        let inflated = try #require(TaptionGzip.decompressed(packageData))
        let contents = try #require(String(data: inflated, encoding: .utf8))
        #expect(contents.contains("# FINALiER Diagnostics Log Package"))
        #expect(contents.contains("## automation_latest_jsonl"))
        #expect(contents.contains(#""event":"sample_automation""#))
        #expect(contents.contains("## interaction_input_jsonl"))
        #expect(contents.contains(#""event":"sample_interaction""#))
    }

    @MainActor
    @Test func makePackagePrunesOldLogPackagesToRetainedCount() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }
        let automationURL = baseDirectory
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("latest.jsonl")
        try TaptionTemporaryWorkspace.ensureDirectory(automationURL.deletingLastPathComponent())
        try Data(#"{"event":"a"}\#n"#.utf8).write(to: automationURL)

        let packagesDir = TaptionTemporaryWorkspace
            .diagnosticsDirectory(baseDirectoryURL: baseDirectory)
            .appendingPathComponent("LogPackages", isDirectory: true)
        try TaptionTemporaryWorkspace.ensureDirectory(packagesDir)
        // Seed more stale packages than the retained cap, under the name builds
        // up to 00.03.78 wrote: an update must still count and prune them (W8).
        for index in 0..<10 {
            try Data("old".utf8).write(
                to: packagesDir.appendingPathComponent("TaptionLogs-2026010\(index).txt.gz")
            )
        }

        _ = try TaptionDiagnosticsLogPackageBuilder.makePackage(
            baseDirectoryURL: baseDirectory,
            now: Date(timeIntervalSince1970: 1_800_000_300),
            automationLogURL: automationURL,
            interactionLogURL: automationURL
        )

        let remaining = try FileManager.default.contentsOfDirectory(
            at: packagesDir, includingPropertiesForKeys: nil
        ).filter { TaptionDiagnosticsLogPackageBuilder.isLogPackageFileName($0.lastPathComponent) }
        #expect(remaining.count == TaptionDiagnosticsLogPackageBuilder.retainedLogPackageCount)
        #expect(remaining.contains { $0.lastPathComponent.hasPrefix("FINALiERLogs-") })
        #expect(remaining.contains { $0.lastPathComponent.hasPrefix("TaptionLogs-") })
    }

    @Test func gzipCompressRoundTripsArbitraryData() throws {
        let original = Data(
            (0..<5000).map { UInt8(($0 * 31 + 7) & 0xff) }
        ) + Data("반복 되는 텍스트 반복 되는 텍스트 ".utf8)
        let compressed = try #require(TaptionGzip.compressed(original))
        #expect(compressed[compressed.startIndex] == 0x1f)
        #expect(compressed[compressed.startIndex + 1] == 0x8b)
        let restored = try #require(TaptionGzip.decompressed(compressed))
        #expect(restored == original)
    }

    @Test func gzipEmptyPayloadStillValidatesDeflateBodyAndChecksum() throws {
        let archive = try #require(TaptionGzip.compressed(Data()))
        #expect(TaptionGzip.decompressed(archive) == Data())

        var corruptBody = archive
        corruptBody[corruptBody.startIndex + 10] ^= 0x01
        #expect(TaptionGzip.decompressed(corruptBody) == nil)

        var corruptChecksum = archive
        corruptChecksum[corruptChecksum.endIndex - 8] ^= 0x01
        #expect(TaptionGzip.decompressed(corruptChecksum) == nil)
    }

    @Test func gzipRejectsChecksumCorruptionAndPublishesAtomically() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let destination = base.appendingPathComponent("payload.json.gz")
        let original = Data(repeating: 0x7f, count: 4_096)
        try TaptionGzip.writeCompressedAtomically(
            original,
            to: destination,
            maximumInputByteCount: 1_000_000
        )
        var corrupted = try Data(contentsOf: destination)
        corrupted[corrupted.index(before: corrupted.endIndex)] ^= 0x01
        #expect(TaptionGzip.decompressed(corrupted) == nil)
        #expect(TaptionGzip.decompressed(try Data(contentsOf: destination)) == original)
    }

    @Test func diagnosticsLogICloudExportRequestsUbiquitousTransferIntoFINALiERLogsFolder() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let containerURL = baseDirectory
            .appendingPathComponent("iCloud.com.taption.studio", isDirectory: true)
        let packageURL = baseDirectory
            .appendingPathComponent("FINALiERLogs-20260617-010203.txt")
        try FileManager.default.createDirectory(
            at: baseDirectory,
            withIntermediateDirectories: true
        )
        try Data("sample log".utf8).write(to: packageURL)

        let transferRequest = DiagnosticsTransferRequestRecorder()
        let result = try TaptionDiagnosticsLogICloudExporter.export(
            packageURL: packageURL,
            ubiquityContainerURL: containerURL,
            stagingDirectoryURL: baseDirectory,
            transferItem: { stagingURL, destinationURL in
                transferRequest.record()
                #expect(stagingURL != packageURL)
                try FileManager.default.copyItem(
                    at: stagingURL,
                    to: destinationURL
                )
            }
        )

        #expect(transferRequest.wasRequested)
        #expect(result.folderURL.lastPathComponent == "FINALiERLogs")
        #expect(result.destinationURL.lastPathComponent == packageURL.lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: packageURL.path))
        #expect(FileManager.default.fileExists(atPath: result.destinationURL.path))
        #expect(try String(contentsOf: result.destinationURL, encoding: .utf8) == "sample log")
        let stagingFiles = try FileManager.default.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix(".icloud-upload-") }
        #expect(stagingFiles.isEmpty)
    }

    @Test func diagnosticsLogICloudExportPreservesExistingRemoteLogOnNameCollision() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let containerURL = baseDirectory
            .appendingPathComponent("iCloudContainer", isDirectory: true)
        let folderURL = containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(TaptionDiagnosticsLogICloudExporter.folderName, isDirectory: true)
        try FileManager.default.createDirectory(
            at: folderURL,
            withIntermediateDirectories: true
        )
        let packageURL = baseDirectory.appendingPathComponent(
            "FINALiERLogs-20260803-234500.txt.gz",
            isDirectory: false
        )
        try Data("new log".utf8).write(to: packageURL)
        let existingURL = folderURL.appendingPathComponent(
            packageURL.lastPathComponent,
            isDirectory: false
        )
        try Data("existing remote log".utf8).write(to: existingURL)

        let result = try TaptionDiagnosticsLogICloudExporter.export(
            packageURL: packageURL,
            ubiquityContainerURL: containerURL,
            stagingDirectoryURL: baseDirectory,
            transferItem: { stagingURL, destinationURL in
                try FileManager.default.copyItem(
                    at: stagingURL,
                    to: destinationURL
                )
            }
        )

        #expect(result.destinationURL.lastPathComponent == "FINALiERLogs-20260803-234500-2.txt.gz")
        #expect(try String(contentsOf: existingURL, encoding: .utf8) == "existing remote log")
        #expect(try String(contentsOf: result.destinationURL, encoding: .utf8) == "new log")
    }

    @Test func diagnosticsLogICloudTransferFailureCleansStagingAndPreservesPackage() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let containerURL = baseDirectory
            .appendingPathComponent("iCloudContainer", isDirectory: true)
        let packageURL = baseDirectory
            .appendingPathComponent("TaptionLogs-failed.txt.gz", isDirectory: false)
        try FileManager.default.createDirectory(
            at: baseDirectory,
            withIntermediateDirectories: true
        )
        try Data("source log".utf8).write(to: packageURL)

        #expect(throws: DiagnosticsTransferTestError.rejected) {
            _ = try TaptionDiagnosticsLogICloudExporter.export(
                packageURL: packageURL,
                ubiquityContainerURL: containerURL,
                stagingDirectoryURL: baseDirectory,
                transferItem: { _, _ in
                    throw DiagnosticsTransferTestError.rejected
                }
            )
        }

        #expect(FileManager.default.fileExists(atPath: packageURL.path))
        #expect(try String(contentsOf: packageURL, encoding: .utf8) == "source log")
        let stagingFiles = try FileManager.default.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix(".icloud-upload-") }
        #expect(stagingFiles.isEmpty)
    }

    @Test func tailPolicyReturnsWholeDataWhenUnderLimit() {
        let data = Data("{\"a\":1}\n{\"b\":2}\n".utf8)
        #expect(AutomationLogTailPolicy.tailData(from: data, retainingAtMost: 1000) == data)
    }

    @Test func tailPolicyTrimsToWholeRecordsAtLineBoundary() {
        let data = Data("AAAA\nBBBB\nCCCC\nDDDD\n".utf8) // 4 records, 5 bytes each = 20 bytes
        // Retain ~11 bytes → window starts inside "BBBB"; result must drop that
        // partial line and begin at the next complete record.
        let tail = AutomationLogTailPolicy.tailData(from: data, retainingAtMost: 11)
        #expect(String(decoding: tail, as: UTF8.self) == "CCCC\nDDDD\n")
    }

    @Test func tailPolicyKeepsRawTailWhenNoNewlineInWindow() {
        let data = Data("no-newlines-single-huge-record".utf8)
        let tail = AutomationLogTailPolicy.tailData(from: data, retainingAtMost: 10)
        #expect(tail.count == 10)
        #expect(String(decoding: tail, as: UTF8.self) == "uge-record")
    }

    @Test func loggerRotatesToTailOnceItExceedsCap() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(
            outputURL: url,
            clock: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        // Blow past the 8MB cap (each record ~1KB padding; 12k ≈ 12MB+) so a
        // rotation check fires and rewrites the file to its recent tail.
        let padding = String(repeating: "x", count: 1024)
        for index in 0..<12_000 {
            logger.log("bulk_event", fields: ["i": .int(index), "pad": .string(padding)])
        }
        logger.flush()
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        #expect(size <= 8_000_000)
        let records = try readRecords(from: url)
        #expect(!records.isEmpty)
        #expect(records.last?["event"] as? String == "bulk_event")
    }

    private func temporaryLogURL(filename: String = "latest.jsonl") -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Reports", isDirectory: true)
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent(filename)
    }

    private func readRecords(from url: URL) throws -> [[String: Any]] {
        let data = try Data(contentsOf: url)
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
        return try lines.map { line in
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return object as? [String: Any] ?? [:]
        }
    }
}

private enum DiagnosticsTransferTestError: Error, Equatable {
    case rejected
}

private final class DiagnosticsTransferRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requested = false

    var wasRequested: Bool {
        lock.lock()
        defer { lock.unlock() }
        return requested
    }

    func record() {
        lock.lock()
        requested = true
        lock.unlock()
    }
}
