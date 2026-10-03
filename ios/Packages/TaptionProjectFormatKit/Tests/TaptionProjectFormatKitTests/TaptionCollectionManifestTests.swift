import Foundation
import Testing
@testable import TaptionProjectFormatKit

@Test func collectionManifestDefaultsToCurrentSchemaAndEmptyChildren() throws {
    let manifest = TaptionCollectionManifest(title: "모음")

    #expect(manifest.schema == TaptionCollectionManifest.schemaVersion)
    #expect(manifest.activeChildID == nil)
    #expect(manifest.children.isEmpty)
    #expect(try manifest.validated() == manifest)
}

@Test func collectionManifestAcceptsRevisionProjectPath() throws {
    let child = TaptionCollectionChild(
        title: "프로젝트",
        projectRelativePath: "children/12345678-1234-1234-1234-123456789012/revisions/87654321-4321-4321-4321-210987654321/project.fcpxml"
    )

    #expect(try TaptionCollectionManifest(title: "모음", children: [child]).validated().children == [child])
}

@Test func collectionManifestRejectsUnsupportedSchema() throws {
    let manifest = try decodeManifest(schema: 2)

    #expect(throws: TaptionCollectionManifestError.unsupportedSchema) {
        try manifest.validated()
    }
}

@Test func collectionManifestRejectsDuplicateChildIDs() {
    let id = UUID()
    let manifest = TaptionCollectionManifest(
        title: "모음",
        children: [
            TaptionCollectionChild(id: id, title: "하나"),
            TaptionCollectionChild(id: id, title: "둘")
        ]
    )

    #expect(throws: TaptionCollectionManifestError.duplicateChild) {
        try manifest.validated()
    }
}

@Test func collectionManifestRejectsMissingActiveChild() {
    let manifest = TaptionCollectionManifest(title: "모음", activeChildID: UUID())

    #expect(throws: TaptionCollectionManifestError.invalidActiveChild) {
        try manifest.validated()
    }
}

@Test(arguments: ["", "../project.fcpxml", "children/../../project.fcpxml", "/tmp/project.fcpxml", "C:/project.fcpxml", "https://example.test/project.fcpxml", "children/%2e%2e/project.fcpxml", "children/%252e%252e/project.fcpxml", "children\\project.fcpxml"])
func collectionManifestRejectsUnsafeProjectPaths(path: String) {
    let manifest = TaptionCollectionManifest(
        title: "모음",
        children: [TaptionCollectionChild(title: "프로젝트", projectRelativePath: path)]
    )

    #expect(throws: TaptionCollectionManifestError.unsafeProjectPath) {
        try manifest.validated()
    }
}

@Test func collectionManifestRejectsNegativeEditGeneration() {
    let manifest = TaptionCollectionManifest(
        title: "모음",
        children: [
            TaptionCollectionChild(
                title: "프로젝트",
                editGeneration: -1
            )
        ]
    )

    #expect(throws: TaptionCollectionManifestError.invalidGeneration) {
        try manifest.validated()
    }
}

@Test func collectionManifestRejectsNegativeAnalysisGeneration() {
    let manifest = TaptionCollectionManifest(
        title: "모음",
        children: [
            TaptionCollectionChild(
                title: "프로젝트",
                analysisGeneration: -1
            )
        ]
    )

    #expect(throws: TaptionCollectionManifestError.invalidGeneration) {
        try manifest.validated()
    }
}

@Test func collectionManifestJSONRoundTripPreservesChildOrderAndUTF8() throws {
    let first = TaptionCollectionChild(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        title: "첫 번째 🎬",
        projectRelativePath: "children/첫번째/project.fcpxml",
        editGeneration: 3,
        analysisGeneration: 5,
        settingsFingerprint: "설정-한글"
    )
    let second = TaptionCollectionChild(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
        title: "두 번째",
        editGeneration: 1
    )
    let manifest = TaptionCollectionManifest(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000010")!,
        title: "프로젝트 모음 🎞️",
        activeChildID: second.id,
        children: [first, second]
    )

    let data = try JSONEncoder().encode(manifest)
    let json = try #require(String(data: data, encoding: .utf8))
    let decoded = try JSONDecoder().decode(TaptionCollectionManifest.self, from: Data(json.utf8))

    #expect(json.contains("프로젝트 모음 🎞️"))
    #expect(decoded == manifest)
    #expect(decoded.children.map(\.id) == [first.id, second.id])
}

private func decodeManifest(schema: Int) throws -> TaptionCollectionManifest {
    let data = try #require(
        """
        {"schema":\(schema),"id":"00000000-0000-0000-0000-000000000001","title":"모음","activeChildID":null,"children":[]}
        """.data(using: .utf8)
    )
    return try JSONDecoder().decode(TaptionCollectionManifest.self, from: data)
}
