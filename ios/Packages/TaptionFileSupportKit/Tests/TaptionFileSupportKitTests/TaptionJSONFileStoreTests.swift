import Foundation
import Testing

@testable import TaptionFileSupportKit

private struct Payload: Codable, Equatable {
    let b: Int
    let a: String
}

struct TaptionJSONFileStoreTests {
    @Test func sortedKeysEmitKeysInAStableOrder() throws {
        let data = try TaptionJSONFileStore.makeEncoder(.compactSorted)
            .encode(Payload(b: 1, a: "x"))
        let text = try #require(String(data: data, encoding: .utf8))
        let aRange = try #require(text.range(of: "\"a\""))
        let bRange = try #require(text.range(of: "\"b\""))

        #expect(aRange.lowerBound < bRange.lowerBound)
    }

    @Test func prettyStyleMatchesTheLegacyOutputFormattingCombination() throws {
        let expected = JSONEncoder.OutputFormatting([.prettyPrinted, .sortedKeys])
        #expect(TaptionJSONEncodingStyle.prettySorted.outputFormatting == expected)

        let compactExpected = JSONEncoder.OutputFormatting([.sortedKeys])
        #expect(TaptionJSONEncodingStyle.compactSorted.outputFormatting == compactExpected)

        let unescapedExpected = JSONEncoder.OutputFormatting(
            [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        #expect(TaptionJSONEncodingStyle.prettySortedUnescaped.outputFormatting == unescapedExpected)
    }

    @Test func withoutEscapingSlashesKeepsPathTextReadable() throws {
        let data = try TaptionJSONFileStore.makeEncoder(.compactSortedUnescaped)
            .encode(["path": "/Users/taption/clip.mp4"])
        let text = try #require(String(data: data, encoding: .utf8))

        #expect(text.contains("/Users/taption/clip.mp4"))
        #expect(!text.contains("\\/"))
    }

    @Test func writeThenReadRoundTrips() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionFileSupportKitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(TaptionDirectoryMaterializer.createDirectoryIfNeeded(at: directory))

        let fileURL = directory.appendingPathComponent("payload.json", isDirectory: false)
        try TaptionJSONFileStore.write(Payload(b: 2, a: "y"), to: fileURL)

        let decoded = try TaptionJSONFileStore.read(Payload.self, from: fileURL)
        #expect(decoded == Payload(b: 2, a: "y"))
    }

    @Test func createDirectoryIfNeededIsIdempotentAndReportsExistingFiles() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionFileSupportKitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(TaptionDirectoryMaterializer.createDirectoryIfNeeded(at: directory))
        // Second call must still succeed: creating over an existing directory
        // is not an error for the callers that previously used `try?`.
        #expect(TaptionDirectoryMaterializer.createDirectoryIfNeeded(at: directory))

        let fileURL = directory.appendingPathComponent("file.txt", isDirectory: false)
        try Data("x".utf8).write(to: fileURL)
        // A plain file at the path is not a directory, so report false.
        #expect(TaptionDirectoryMaterializer.createDirectoryIfNeeded(at: fileURL) == false)
    }
}
