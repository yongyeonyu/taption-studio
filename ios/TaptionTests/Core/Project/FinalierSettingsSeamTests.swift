import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Seam **S3** of the `.finalier` contract: the `settings.json` key set.
///
/// `FinalierProjectFormatKit` treats `settings` as an opaque
/// `TaptionFinalierJSONValue`, so the kit cannot pin these keys — it has no
/// opinion about them. The declaration therefore lives in this app
/// (`FinalierSettingsDocument`) while BOKKI Editor reads the same bytes. These
/// tests are the only thing standing between the two implementations, and they
/// are the reason a rename here cannot silently produce a project the sibling
/// app opens with every setting reset.
///
/// Two angles, because either one alone is insufficient:
///
/// - **Declaration**: the `CodingKeys` raw values, compared exactly. Data
///   independent, so it catches an added or renamed key even when the fixture
///   that would exercise it is optional and omitted.
/// - **Output**: the keys a real published package actually contains. Catches a
///   writer that bypasses the declaration.
///
/// When **Q7** promotes the settings DTO into the kit, move the declaration half
/// there and delete it here; the output half stays, because it needs the app's
/// writer.
struct FinalierSettingsSeamTests {
    /// Exactly the raw values of `FinalierSettingsDocument.CodingKeys`.
    static let declaredSettingsKeys = [
        "schema",
        "user_settings",
        "edit_environment",
        "speech_ranges",
        "video_canvas_display_settings",
        "waveform_vad_settings",
        "waveform_vad_enabled",
        "waveform_vad_noise_suppression_enabled",
        "speech_analysis_provenances",
        "reference_subtitle_tracks",
        "browser_memo",
    ]

    /// Keys a writer must always emit; the remaining two are optional and
    /// omitted when nil (`encodeIfPresent`).
    static let requiredSettingsKeys = [
        "schema",
        "user_settings",
        "edit_environment",
        "speech_ranges",
        "video_canvas_display_settings",
        "waveform_vad_settings",
        "waveform_vad_enabled",
        "waveform_vad_noise_suppression_enabled",
        "reference_subtitle_tracks",
    ]

    // MARK: Declaration

    @Test func settingsCodingKeysAreExactlyTheGoldenList() throws {
        let source = try Self.documentsSource()
        let declared = try Self.codingKeys(of: "FinalierSettingsDocument", in: source)

        #expect(declared.sorted() == Self.declaredSettingsKeys.sorted())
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
        #expect(FinalierSettingsDocument.schema == "finalier.settings.v1")
        #expect(FinalierTimelineDocument.schema == "finalier.timeline.v1")
        #expect(FinalierSubtitlesDocument.schema == "finalier.subtitles.v1")
    }

    // MARK: Output

    @Test func publishedSettingsCarryOnlyDeclaredKeys() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let project = directory.appendingPathComponent("Seam.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: project)

        let settings = try Self.publishedSettings(at: project)
        let keys = Set(settings.keys)

        // No writer may invent a key the sibling app cannot know about.
        #expect(keys.subtracting(Self.declaredSettingsKeys).isEmpty,
                "undeclared settings.json keys: \(keys.subtracting(Self.declaredSettingsKeys).sorted())")
        // Everything mandatory is actually there.
        #expect(keys.isSuperset(of: Self.requiredSettingsKeys),
                "missing settings.json keys: \(Set(Self.requiredSettingsKeys).subtracting(keys).sorted())")
        #expect(settings["schema"] as? String == FinalierSettingsDocument.schema)
    }

    @Test func browserMemoIsOmittedWhenAbsentAndPresentWhenSet() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }

        let withoutMemo = directory.appendingPathComponent("NoMemo.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: withoutMemo)
        let absent = try Self.publishedSettings(at: withoutMemo)
        #expect(absent.index(forKey: "browser_memo") == nil)
        #expect(absent["schema"] as? String == FinalierSettingsDocument.schema)

        let withMemo = directory.appendingPathComponent("Memo.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: withMemo, memo: "참고: 2차 컷 검토")
        let settings = try Self.publishedSettings(at: withMemo)
        #expect(settings["browser_memo"] as? String == "참고: 2차 컷 검토")
        #expect(settings["schema"] as? String == FinalierSettingsDocument.schema)
    }

    // MARK: Fixtures

    /// The `settings.json` object of a package's head generation, read from the
    /// bytes on disk rather than from the DTO, so the assertion covers what the
    /// sibling app would actually receive.
    private static func publishedSettings(at packageURL: URL) throws -> [String: Any] {
        let opened = try FinalierPackage(url: packageURL).open()
        let data = try Data(
            contentsOf: opened.head.directoryURL
                .appendingPathComponent(TaptionFinalierCanonicalFile.settings.fileName)
        )
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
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
