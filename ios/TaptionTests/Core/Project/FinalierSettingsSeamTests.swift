import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Seam **S3** of the `.finalier` contract: the `settings.json` key set.
///
/// The key list itself is owned by `FinalierSettingsKeys` in the format kit, so
/// there is one definition for both apps rather than one per app. What stays
/// here is the half that needs *this* app: does the app's own
/// `FinalierSettingsDocument` still agree with the kit, and do the bytes a real
/// published package contains satisfy the kit's contract.
///
/// Two angles, because either one alone is insufficient:
///
/// - **Declaration**: the `CodingKeys` raw values, compared against the kit's
///   list. Data independent, so it catches an added or renamed key even when the
///   fixture that would exercise it is an optional that gets omitted.
/// - **Output**: the keys a real published package actually contains, read from
///   disk and validated by `FinalierSettingsContract`. Catches a writer that
///   bypasses the declaration.
struct FinalierSettingsSeamTests {
    // MARK: Declaration

    @Test func settingsCodingKeysMatchTheKitsContract() throws {
        let source = try Self.documentsSource()
        let declared = try Self.codingKeys(of: "FinalierSettingsDocument", in: source)

        #expect(declared.sorted() == FinalierSettingsKeys.all.sorted())
    }

    /// The timeline and subtitles documents are app-owned for the same reason as
    /// settings, so their key sets are pinned here too. Their *values* are
    /// frame-native and already covered by `FinalierProjectStoreTests`; this is
    /// only the key contract.
    @Test func timelineAndSubtitlesCodingKeysArePinned() throws {
        let source = try Self.documentsSource()

        #expect(
            try Self.codingKeys(of: "FinalierTimelineDocument", in: source).sorted()
                == [
                    "schema", "fps", "total_frames", "clips", "timeline_filler_state",
                    "clip_transitions", "clip_transition_details",
                    "cut_analysis_evidence", "cut_analysis_total_frames", "markers",
                ].sorted()
        )
        #expect(
            try Self.codingKeys(of: "FinalierSubtitlesDocument", in: source).sorted()
                == ["schema", "fps", "total_frames", "records"].sorted()
        )
    }

    @Test func documentSchemaLiteralsAreWhatTheSiblingAppCompares() {
        #expect(FinalierSettingsDocument.schema == FinalierSettingsKeys.schemaLiteral)
        #expect(FinalierTimelineDocument.schema == "finalier.timeline.v2")
        #expect(FinalierSubtitlesDocument.schema == "finalier.subtitles.v1")
        // v2 is a read/write pair, not a replacement: a v1 file still opens, and
        // that is the whole reason the bump is safe to ship before BOKKI writes v2.
        #expect(FinalierTimelineDocument.readableSchemas == ["finalier.timeline.v1", "finalier.timeline.v2"])
    }

    // MARK: Output

    @Test func publishedSettingsSatisfyTheKitsContract() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let project = directory.appendingPathComponent("Seam.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: project)

        let settings = try Self.publishedSettings(at: project)

        // One assertion for the whole contract: the schema literal, every
        // required key present, and no key the sibling app cannot know about.
        #expect(FinalierSettingsContract.problems(in: settings).isEmpty,
                "\(FinalierSettingsContract.problems(in: settings))")
        // Spelled out separately so a failure names the offending side.
        #expect(Set(settings.keys).subtracting(FinalierSettingsKeys.all).isEmpty)
        #expect(Set(settings.keys).isSuperset(of: FinalierSettingsKeys.required))
        #expect(settings[FinalierSettingsKeys.schema]
            == .string(FinalierSettingsKeys.schemaLiteral))
    }

    @Test func browserMemoIsOmittedWhenAbsentAndPresentWhenSet() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }

        let withoutMemo = directory.appendingPathComponent("NoMemo.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: withoutMemo)
        let absent = try Self.publishedSettings(at: withoutMemo)
        #expect(absent.index(forKey: FinalierSettingsKeys.browserMemo) == nil)
        #expect(FinalierSettingsContract.problems(in: absent).isEmpty)

        let withMemo = directory.appendingPathComponent("Memo.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: withMemo, memo: "참고: 2차 컷 검토")
        let settings = try Self.publishedSettings(at: withMemo)
        #expect(settings[FinalierSettingsKeys.browserMemo] == .string("참고: 2차 컷 검토"))
        #expect(FinalierSettingsContract.problems(in: settings).isEmpty)
    }

    // MARK: Fixtures

    /// The `settings.json` object of a package's head generation, decoded from
    /// the bytes on disk rather than from the DTO, so the assertion covers what
    /// the sibling app would actually receive.
    private static func publishedSettings(
        at packageURL: URL
    ) throws -> [String: TaptionFinalierJSONValue] {
        let opened = try FinalierPackage(url: packageURL).open()
        let data = try Data(
            contentsOf: opened.head.directoryURL
                .appendingPathComponent(TaptionFinalierCanonicalFile.settings.fileName)
        )
        return try TaptionFinalierCodec.decode(
            [String: TaptionFinalierJSONValue].self, from: data
        )
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func documentsSource() throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent(
                "Taption/Core/Common/Project/FinalierProjectDocuments.swift"
            ),
            encoding: .utf8
        )
    }

    /// Raw values of the explicit `CodingKeys` enum inside one document struct.
    /// Synthesized keys are absent on purpose: a struct that loses its explicit
    /// enum falls back to camelCase property names, which is exactly the drift
    /// this must fail on.
    private static func codingKeys(of document: String, in source: String) throws -> [String] {
        let structStart = try #require(
            source.range(of: "struct \(document): Codable, Equatable, Sendable {")?.upperBound,
            "\(document) declaration not found"
        )
        let rest = source[structStart...]
        let enumStart = try #require(
            rest.range(of: "enum CodingKeys: String, CodingKey {")?.upperBound,
            "\(document).CodingKeys not found — synthesized keys are not a stable contract"
        )
        let body = rest[enumStart...]
        let enumEnd = try #require(body.firstIndex(of: "}"))

        return body[..<enumEnd]
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("case ") }
            .flatMap { line -> [String] in
                line.dropFirst("case ".count).split(separator: ",").map { part in
                    let part = part.trimmingCharacters(in: .whitespaces)
                    guard let equals = part.firstIndex(of: "=") else { return part }
                    return part[part.index(after: equals)...]
                        .trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                }
            }
    }
}
