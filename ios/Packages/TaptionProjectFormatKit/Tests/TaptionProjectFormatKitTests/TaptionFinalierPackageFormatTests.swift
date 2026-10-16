import Foundation
import Testing
@testable import TaptionProjectFormatKit

private func sampleFiles(tag: String = "a") throws -> [TaptionFinalierCanonicalFile: Data] {
    try TaptionFinalierDocument(
        timeline: .object(["fpsNumerator": .int(30000), "fpsDenominator": .int(1001), "totalFrames": .int(9_007_199_254_740_993)]),
        subtitles: .object(["cues": .array([.object(["id": .string(tag), "start": .int(0), "end": .int(47)])])]),
        settings: .object(["canvas": .object(["w": .int(1920), "h": .int(1080)])]),
        translations: .object([:])
    ).encodedFiles()
}

private func sealedGeneration(
    sequence: Int = 1, parents: [UUID] = [], blobs: [TaptionFinalierBlobRef] = []
) throws -> TaptionFinalierGeneration {
    TaptionFinalierGeneration.seal(
        projectID: UUID(), sequence: sequence, generationID: UUID(),
        parentGenerationIDs: parents, savedAt: Date(timeIntervalSince1970: 1_700_000_000.123),
        appBuild: "339", canonicalFiles: try sampleFiles(), blobs: blobs
    )
}

private func mutated(_ generation: TaptionFinalierGeneration, _ edit: (inout [String: Any]) -> Void) throws -> Data {
    var object = try #require(JSONSerialization.jsonObject(with: generation.encoded()) as? [String: Any])
    edit(&object)
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
}

@Test func finalierManifestRoundTripsDeterministically() throws {
    let id = UUID()
    let manifest = TaptionFinalierPackageManifest(projectID: id, createdAt: Date(timeIntervalSince1970: 1_700_000_000.5))
    let first = try manifest.encoded()
    #expect(first == (try manifest.encoded()))
    let decoded = try TaptionFinalierPackageManifest.decode(first)
    #expect(decoded == manifest)
    #expect(decoded.projectID == id)
    #expect(decoded.createdAt == Date(timeIntervalSince1970: 1_700_000_000.5))
}

@Test func finalierSchemaGateRejectsNewerWithoutStrictDecode() throws {
    let newer = Data(#"{"format":"finalier.project","formatVersion":2,"minReaderVersion":2,"somethingNew":[1,2,3]}"#.utf8)
    #expect(throws: TaptionFinalierFormatError.newerFormat(found: 2, supported: 1)) {
        try TaptionFinalierPackageManifest.decode(newer)
    }
    let minorOnly = Data(#"{"format":"finalier.project","formatVersion":1,"minReaderVersion":3}"#.utf8)
    #expect(throws: TaptionFinalierFormatError.newerFormat(found: 3, supported: 1)) {
        try TaptionFinalierPackageManifest.decode(minorOnly)
    }
    let wrong = Data(#"{"format":"other","formatVersion":1}"#.utf8)
    #expect(throws: TaptionFinalierFormatError.unsupportedFormat("other")) {
        try TaptionFinalierPackageManifest.decode(wrong)
    }
    #expect(throws: TaptionFinalierFormatError.unreadable("finalier.project")) {
        try TaptionFinalierPackageManifest.decode(Data("not json".utf8))
    }
}

@Test func finalierLayoutPathRulesAndNames() {
    let layout = TaptionFinalierPackageLayout.self
    for bad in ["", "/etc/passwd", "../x", "a/../b", "a//b", "./a", "a\\b", "a/./b", "a\0b"] {
        #expect(!layout.isSafeRelativePath(bad), "\(bad.debugDescription) must be unsafe")
    }
    for good in ["Media/abc/clip.mov", "Blobs/sha256/ab/abcd", "timeline.json"] {
        #expect(layout.isSafeRelativePath(good))
    }
    #expect(!layout.isSafeFileName("a/b"))
    #expect(!layout.isSafeFileName(".."))
    let id = UUID()
    let name = layout.generationDirectoryName(sequence: 12, generationID: id)
    #expect(name == "12-\(id.uuidString.lowercased())")
    let parsed = layout.parseGenerationDirectoryName(name)
    #expect(parsed?.sequence == 12 && parsed?.generationID == id)
    #expect(layout.parseGenerationDirectoryName("0-\(id.uuidString)") == nil)
    #expect(layout.parseGenerationDirectoryName("x-\(id.uuidString)") == nil)
    #expect(layout.parseGenerationDirectoryName(".DS_Store") == nil)
    #expect(layout.leadingSequence(ofDirectoryName: "7-\(id.uuidString)-suffix") == 7)
    #expect(layout.leadingSequence(ofDirectoryName: "junk") == nil)
    let hash = String(repeating: "ab", count: 32)
    #expect(layout.blobRelativePath(sha256: hash) == "Blobs/sha256/ab/\(hash)")
    #expect(layout.isValidSHA256Hex(hash))
    #expect(!layout.isValidSHA256Hex(hash.uppercased()))
    #expect(!layout.isValidSHA256Hex("abc"))
}

@Test func finalierGenerationSealsAndValidates() throws {
    let blob = TaptionFinalierBlobRef(role: "vad", sha256: String(repeating: "cd", count: 32), byteSize: 10)
    let first = try sealedGeneration(blobs: [blob, blob])
    try first.validate()
    #expect(first.blobs == [blob])
    #expect(first.rootHash == first.computedRootHash)
    let second = try sealedGeneration(sequence: 2, parents: [first.generationID])
    try second.validate()
    #expect(try TaptionFinalierGeneration.decode(first.encoded()) == first)
    #expect(try first.encoded() == first.encoded())
}

/// Discriminating negative control: each deliberately corrupted ledger MUST be
/// rejected, while the untouched ledger of the same shape is accepted.
@Test func finalierCorruptedGenerationsFailValidation() throws {
    let base = try sealedGeneration()
    _ = try TaptionFinalierGeneration.decode(base.encoded())  // positive control

    let edits: [(String, (inout [String: Any]) -> Void)] = [
        ("root hash flipped", { $0["rootHash"] = String(repeating: "0", count: 64) }),
        ("app build changed after sealing", { $0["appBuild"] = "340" }),
        ("sequence changed after sealing", { $0["sequence"] = 9 }),
        ("file hash changed", { object in
            var files = object["files"] as! [[String: Any]]
            files[0]["sha256"] = String(repeating: "1", count: 64)
            object["files"] = files
        }),
        ("file removed", { object in
            object["files"] = Array((object["files"] as! [[String: Any]]).dropFirst())
        }),
        ("file name not canonical", { object in
            var files = object["files"] as! [[String: Any]]
            files[0]["name"] = "../timeline.json"
            object["files"] = files
        }),
        ("sequence 1 with parent", { $0["parentGenerationIDs"] = [UUID().uuidString] }),
        ("blob with bad hash", { $0["blobs"] = [["role": "x", "sha256": "zz", "byteSize": 1]] }),
    ]
    for (label, edit) in edits {
        let data = try mutated(base, edit)
        #expect(throws: (any Error).self, "\(label) must fail validation") {
            try TaptionFinalierGeneration.decode(data)
        }
    }
    let child = try sealedGeneration(sequence: 2, parents: [])
    #expect(throws: (any Error).self) { try child.validate() }
}

@Test func finalierFileVerificationDetectsSingleByteFlip() throws {
    let files = try sampleFiles()
    let generation = TaptionFinalierGeneration.seal(
        projectID: UUID(), sequence: 1, generationID: UUID(), parentGenerationIDs: [],
        savedAt: Date(), appBuild: "1", canonicalFiles: files, blobs: []
    )
    for (canonical, data) in files { try generation.verify(canonical, data: data) }
    var flipped = try #require(files[.subtitles])
    flipped[flipped.startIndex] ^= 0x01
    #expect(throws: TaptionFinalierFormatError.hashMismatch(name: "subtitles.json")) {
        try generation.verify(.subtitles, data: flipped)
    }
    #expect(throws: (any Error).self) {
        try generation.verify(.subtitles, data: Data(files[.subtitles]!.dropLast()))
    }
}

@Test func finalierDocumentEncodingIsDeterministicAndLossless() throws {
    let document = TaptionFinalierDocument(
        timeline: .object(["z": .int(1), "a": .array([.int(9_007_199_254_740_993), .double(0.5), .null, .bool(true)])]),
        subtitles: .object([:]), settings: .object([:]), translations: .object([:])
    )
    let first = try document.encodedFiles()
    #expect(first == (try document.encodedFiles()))
    #expect(String(decoding: first[.timeline]!, as: UTF8.self) == #"{"a":[9007199254740993,0.5,null,true],"z":1}"#)
    #expect(try TaptionFinalierDocument.decode(files: first) == document)
    var missing = first
    missing[.media] = nil
    #expect(throws: (any Error).self) { try TaptionFinalierDocument.decode(files: missing) }
}

@Test func finalierMediaRecordRules() throws {
    let fp = TaptionFinalierMediaFingerprint(byteSize: 5, head: Data("hello".utf8), tail: Data("hello".utf8))
    let id = UUID()
    let external = TaptionFinalierMediaRecord(
        mediaID: id, mode: .external, fileName: "a.mov", byteSize: 5,
        bookmark: Data([1, 2, 3]), lastKnownPath: "/x/a.mov", fingerprint: fp,
        durationFrames: 100, fpsNumerator: 24000, fpsDenominator: 1001
    )
    try external.validate()
    let managed = TaptionFinalierMediaRecord(
        mediaID: id, mode: .managed, fileName: "a.mov", byteSize: 5, originBookmark: Data([9]),
        relativePath: TaptionFinalierPackageLayout.managedMediaRelativePath(mediaID: id, fileName: "a.mov"),
        fingerprint: fp
    )
    try managed.validate()
    let catalog = TaptionFinalierMediaCatalog(records: [external, managed])
    #expect(throws: (any Error).self) { try catalog.validate() }  // duplicate mediaID
    try TaptionFinalierMediaCatalog(records: [external]).validate()

    let noBookmark = TaptionFinalierMediaRecord(mediaID: id, mode: .external, fileName: "a.mov", byteSize: 5, fingerprint: fp)
    #expect(throws: (any Error).self) { try noBookmark.validate() }
    let traversal = TaptionFinalierMediaRecord(
        mediaID: id, mode: .managed, fileName: "a.mov", byteSize: 5,
        relativePath: "../../etc/a.mov", fingerprint: fp
    )
    #expect(throws: (any Error).self) { try traversal.validate() }
    let halfFPS = TaptionFinalierMediaRecord(
        mediaID: id, mode: .external, fileName: "a.mov", byteSize: 5, bookmark: Data([1]),
        fingerprint: fp, fpsNumerator: 30
    )
    #expect(throws: (any Error).self) { try halfFPS.validate() }
    let sizeMismatch = TaptionFinalierMediaRecord(
        mediaID: id, mode: .external, fileName: "a.mov", byteSize: 6, bookmark: Data([1]), fingerprint: fp
    )
    #expect(throws: (any Error).self) { try sizeMismatch.validate() }
    // Bookmark bytes survive a round trip untouched.
    let decoded = try TaptionFinalierCodec.decode(
        TaptionFinalierMediaRecord.self, from: TaptionFinalierCodec.encode(external)
    )
    #expect(decoded == external && decoded.bookmark == Data([1, 2, 3]))
}
