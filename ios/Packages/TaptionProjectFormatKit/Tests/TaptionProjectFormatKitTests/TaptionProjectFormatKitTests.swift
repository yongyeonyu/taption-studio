import Foundation
import Testing
@testable import TaptionProjectFormatKit

@Test func manifestRoundTripsWithStableCodingKeys() throws {
    let manifest = TaptionProjectAssetManifest(
        projectFilename: "Demo.fcpxml",
        policyVersion: "policy-v1",
        policySHA256: String(repeating: "a", count: 64),
        entries: [
            .init(
                relativePath: "Demo.srt",
                role: "canonical_subtitles",
                sha256: String(repeating: "b", count: 64),
                byteSize: 42
            )
        ]
    )

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(manifest)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["schema_version"] as? String == TaptionProjectAssetManifest.schema)
    #expect(object["project_filename"] as? String == "Demo.fcpxml")
    #expect(object["canonical_authority"] as? String == "fcpxml")
    #expect(object["lora_policy_version"] as? String == "policy-v1")
    #expect(object["lora_policy_sha256"] as? String == String(repeating: "a", count: 64))
    #expect(try JSONDecoder().decode(TaptionProjectAssetManifest.self, from: data) == manifest)
}

@Test func legacyPersistedJSONDecodesWithoutMigration() throws {
    let manifestData = try #require(
        """
        {
          "schema_version": "taption.fcpxml_project_assets.v1",
          "project_filename": "Legacy.fcpxml",
          "canonical_authority": "fcpxml",
          "lora_policy_version": "policy-v1",
          "lora_policy_sha256": "policy-hash",
          "entries": [
            {
              "relative_path": "Legacy.srt",
              "role": "canonical_subtitles",
              "sha256": "subtitle-hash",
              "byte_size": 42
            }
          ]
        }
        """.data(using: .utf8)
    )
    let manifest = try JSONDecoder().decode(
        TaptionProjectAssetManifest.self,
        from: manifestData
    )
    #expect(manifest.matches(projectFilename: "Legacy.fcpxml"))
    #expect(
        manifest.entry(relativePath: "Legacy.srt", role: "canonical_subtitles")
            == .init(
                relativePath: "Legacy.srt",
                role: "canonical_subtitles",
                sha256: "subtitle-hash",
                byteSize: 42
            )
    )

    let metadataData = try #require(
        """
        {
          "schema_version": "taption.project_browser_metadata.v1",
          "memo": "legacy memo"
        }
        """.data(using: .utf8)
    )
    let metadata = try JSONDecoder().decode(
        TaptionProjectBrowserMetadataRecord.self,
        from: metadataData
    )
    #expect(metadata.schemaVersion == TaptionProjectBrowserMetadataRecord.schema)
    #expect(metadata.memo == "legacy memo")
}

@Test func manifestIdentityRequiresSchemaAuthorityAndFilename() throws {
    let manifest = TaptionProjectAssetManifest(
        projectFilename: "Demo.fcpxml",
        policyVersion: "policy-v1",
        policySHA256: String(repeating: "a", count: 64),
        entries: []
    )
    #expect(manifest.matches(projectFilename: "Demo.fcpxml"))
    #expect(!manifest.matches(projectFilename: "Other.fcpxml"))

    let incompatibleData = try #require(
        """
        {
          "schema_version": "future.schema",
          "project_filename": "Demo.fcpxml",
          "canonical_authority": "fcpxml",
          "lora_policy_version": "policy-v1",
          "lora_policy_sha256": "\(String(repeating: "a", count: 64))",
          "entries": []
        }
        """.data(using: .utf8)
    )
    let incompatible = try JSONDecoder().decode(
        TaptionProjectAssetManifest.self,
        from: incompatibleData
    )
    #expect(!incompatible.matches(projectFilename: "Demo.fcpxml"))
}

@Test func manifestRenamePreservesHashesRolesAndUnrelatedPaths() {
    let source = TaptionProjectAssetManifest(
        projectFilename: "Old.fcpxml",
        policyVersion: "policy-v1",
        policySHA256: "policy-hash",
        entries: [
            .init(
                relativePath: "../Old.fcpxml",
                role: "project",
                sha256: "a",
                byteSize: 1
            ),
            .init(relativePath: "Old.srt", role: "subtitles", sha256: "b", byteSize: 2),
            .init(
                relativePath: "nested/Old.srt",
                role: "other",
                sha256: "c",
                byteSize: 3
            ),
        ]
    )

    let renamed = source.renamingProject(
        from: "Old",
        to: "New",
        projectFilename: "New.fcpxml"
    )
    #expect(renamed.projectFilename == "New.fcpxml")
    #expect(renamed.entries.map(\.relativePath) == [
        "../New.fcpxml", "New.srt", "nested/Old.srt",
    ])
    #expect(renamed.entries.map(\.sha256) == ["a", "b", "c"])
    #expect(renamed.entry(relativePath: "New.srt", role: "subtitles")?.byteSize == 2)
}

@Test func browserMetadataUsesStableSchemaAndCharacterBound() throws {
    let metadata = TaptionProjectBrowserMetadataRecord(
        memo: String(repeating: "한", count: 510)
    )
    #expect(metadata.schemaVersion == TaptionProjectBrowserMetadataRecord.schema)
    #expect(
        metadata.memo.count
            == TaptionProjectBrowserMetadataRecord.maximumMemoCharacterCount
    )

    let data = try JSONEncoder().encode(metadata)
    let decoded = try JSONDecoder().decode(
        TaptionProjectBrowserMetadataRecord.self,
        from: data
    )
    #expect(decoded == metadata)
}

@Test func packageVersionIsStable() {
    #expect(TaptionProjectFormatKitVersion.current == "01.00.00")
}
