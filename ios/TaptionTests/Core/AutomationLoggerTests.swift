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

    @Test func automationAndInteractionLogsShareSessionID() throws {
        let automationURL = temporaryLogURL()
        let interactionURL = temporaryLogURL(filename: "input.jsonl")
        let automationLogger = AutomationLogger(outputURL: automationURL)
        let interactionLogger = InteractionDiagnosticsLogger(outputURL: interactionURL)

        try automationLogger.reset()
        automationLogger.log("app_launched")
        interactionLogger.log("input_touch_trackpad", flush: true)
        interactionLogger.flush()

        let automationRecords = try readRecords(from: automationURL)
        let interactionRecords = try readRecords(from: interactionURL)
        let automationSessionID = automationRecords[0]["automation_session_id"] as? String
        let interactionSessionID = interactionRecords[0]["automation_session_id"] as? String

        #expect(automationSessionID?.isEmpty == false)
        #expect(automationSessionID == interactionSessionID)
    }

    @Test func appendsOneEventPerLine() throws {
        let url = temporaryLogURL()
        let logger = AutomationLogger(outputURL: url)

        try logger.reset()
        logger.log("app_launched", fields: ["version": .string("00.00.00")])
        logger.log("screen_viewed", fields: ["screen": .string("editor")])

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
        #expect(packageURL.lastPathComponent.hasPrefix("TaptionLogs-"))
        #expect(packageURL.lastPathComponent.hasSuffix(".txt.gz"))
        let packageData = try Data(contentsOf: packageURL)
        #expect(packageData[packageData.startIndex] == 0x1f)
        #expect(packageData[packageData.startIndex + 1] == 0x8b)
        let inflated = try #require(TaptionGzip.decompressed(packageData))
        let contents = try #require(String(data: inflated, encoding: .utf8))
        #expect(contents.contains("# Taption Diagnostics Log Package"))
        #expect(contents.contains("## automation_latest_jsonl"))
        #expect(contents.contains(#""event":"sample_automation""#))
        #expect(contents.contains("## interaction_input_jsonl"))
        #expect(contents.contains(#""event":"sample_interaction""#))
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

    @Test func diagnosticsLogICloudExportCopiesPackageIntoTaptionLogsFolder() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let containerURL = baseDirectory
            .appendingPathComponent("iCloud.com.taption.app", isDirectory: true)
        let packageURL = baseDirectory
            .appendingPathComponent("TaptionLogs-20260617-010203.txt")
        try FileManager.default.createDirectory(
            at: baseDirectory,
            withIntermediateDirectories: true
        )
        try Data("sample log".utf8).write(to: packageURL)

        let result = try TaptionDiagnosticsLogICloudExporter.export(
            packageURL: packageURL,
            ubiquityContainerURL: containerURL
        )

        #expect(result.folderURL.lastPathComponent == "TaptionLogs")
        #expect(result.destinationURL.lastPathComponent == packageURL.lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: result.destinationURL.path))
        #expect(try String(contentsOf: result.destinationURL, encoding: .utf8) == "sample log")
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
