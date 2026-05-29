import Foundation
import Testing
@testable import iPadSubtitleEditor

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
        #expect((records[0]["timestamp"] as? String)?.isEmpty == false)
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

    @Test func pathTailKeepsOnlyFilename() {
        let url = URL(fileURLWithPath: "/Users/example/private/movie.srt")
        #expect(AutomationLogger.pathTail(url) == "movie.srt")
    }

    private func temporaryLogURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Reports", isDirectory: true)
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("latest.jsonl")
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
