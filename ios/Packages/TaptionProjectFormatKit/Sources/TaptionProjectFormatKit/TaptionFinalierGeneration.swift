import Foundation

/// `generation.json`: the immutable ledger of one published generation.
/// Written last; its root hash binds identity, lineage, files and blobs.
public struct TaptionFinalierGeneration: Codable, Equatable, Sendable {
    public static let format = "finalier.generation"

    public struct File: Codable, Equatable, Sendable {
        public let name: String
        public let role: String
        public let byteSize: Int
        public let sha256: String

        public init(name: String, role: String, byteSize: Int, sha256: String) {
            self.name = name
            self.role = role
            self.byteSize = byteSize
            self.sha256 = sha256
        }
    }

    public let format: String
    public let formatVersion: Int
    public let minReaderVersion: Int
    public let projectID: UUID
    public let sequence: Int
    public let generationID: UUID
    /// Sorted by `uuidString`; empty only for sequence 1.
    public let parentGenerationIDs: [UUID]
    public let savedAtMilliseconds: Int64
    public let appBuild: String
    public let files: [File]
    public let blobs: [TaptionFinalierBlobRef]
    public let rootHash: String

    private init(
        projectID: UUID, sequence: Int, generationID: UUID, parentGenerationIDs: [UUID],
        savedAtMilliseconds: Int64, appBuild: String, files: [File],
        blobs: [TaptionFinalierBlobRef], rootHash: String
    ) {
        self.format = Self.format
        self.formatVersion = TaptionFinalierSchema.supportedFormatVersion
        self.minReaderVersion = TaptionFinalierSchema.supportedFormatVersion
        self.projectID = projectID
        self.sequence = sequence
        self.generationID = generationID
        self.parentGenerationIDs = parentGenerationIDs
        self.savedAtMilliseconds = savedAtMilliseconds
        self.appBuild = appBuild
        self.files = files
        self.blobs = blobs
        self.rootHash = rootHash
    }

    /// Builds a sealed generation: files from the canonical bytes, normalised
    /// ordering and a computed root hash.
    public static func seal(
        projectID: UUID,
        sequence: Int,
        generationID: UUID,
        parentGenerationIDs: [UUID],
        savedAt: Date,
        appBuild: String,
        canonicalFiles: [TaptionFinalierCanonicalFile: Data],
        blobs: [TaptionFinalierBlobRef]
    ) -> Self {
        let files = TaptionFinalierCanonicalFile.allCases.compactMap { file -> File? in
            guard let data = canonicalFiles[file] else { return nil }
            return File(
                name: file.fileName, role: file.role, byteSize: data.count,
                sha256: TaptionFinalierPackageLayout.sha256Hex(data)
            )
        }
        var seenBlobs = Set<TaptionFinalierBlobRef>()
        let orderedBlobs = blobs.filter { seenBlobs.insert($0).inserted }
            .sorted { ($0.sha256, $0.role) < ($1.sha256, $1.role) }
        let parents = Array(Set(parentGenerationIDs)).sorted { $0.uuidString < $1.uuidString }
        let millis = TaptionFinalierPackageLayout.millis(savedAt)
        let hash = computeRootHash(
            projectID: projectID, sequence: sequence, generationID: generationID,
            parents: parents, savedAtMilliseconds: millis, appBuild: appBuild,
            files: files, blobs: orderedBlobs
        )
        return Self(
            projectID: projectID, sequence: sequence, generationID: generationID,
            parentGenerationIDs: parents, savedAtMilliseconds: millis, appBuild: appBuild,
            files: files, blobs: orderedBlobs, rootHash: hash
        )
    }

    public var savedAt: Date {
        TaptionFinalierPackageLayout.date(fromMillis: savedAtMilliseconds)
    }

    public var directoryName: String {
        TaptionFinalierPackageLayout.generationDirectoryName(
            sequence: sequence, generationID: generationID
        )
    }

    public func file(_ canonical: TaptionFinalierCanonicalFile) -> File? {
        files.first { $0.name == canonical.fileName }
    }

    public func encoded() throws -> Data { try TaptionFinalierCodec.encode(self) }

    public var computedRootHash: String {
        Self.computeRootHash(
            projectID: projectID, sequence: sequence, generationID: generationID,
            parents: parentGenerationIDs, savedAtMilliseconds: savedAtMilliseconds,
            appBuild: appBuild, files: files, blobs: blobs
        )
    }

    private static func computeRootHash(
        projectID: UUID, sequence: Int, generationID: UUID, parents: [UUID],
        savedAtMilliseconds: Int64, appBuild: String, files: [File],
        blobs: [TaptionFinalierBlobRef]
    ) -> String {
        var lines = [
            "\(format)/\(TaptionFinalierSchema.supportedFormatVersion)",
            "project:\(projectID.uuidString.lowercased())",
            "sequence:\(sequence)",
            "id:\(generationID.uuidString.lowercased())",
            "parents:\(parents.map { $0.uuidString.lowercased() }.joined(separator: ","))",
            "saved:\(savedAtMilliseconds)",
            "build:\(appBuild)",
        ]
        for file in files.sorted(by: { $0.name < $1.name }) {
            lines.append("file:\(file.name):\(file.role):\(file.byteSize):\(file.sha256)")
        }
        for blob in blobs.sorted(by: { ($0.sha256, $0.role) < ($1.sha256, $1.role) }) {
            lines.append("blob:\(blob.sha256):\(blob.byteSize):\(blob.role)")
        }
        return TaptionFinalierPackageLayout.sha256Hex(Data(lines.joined(separator: "\n").utf8))
    }

    /// Structural validation (no file access): schema, lineage, canonical file
    /// set, hash syntax and root hash.
    public func validate() throws {
        guard format == Self.format else {
            throw TaptionFinalierFormatError.unsupportedFormat(format)
        }
        guard formatVersion >= 1, minReaderVersion >= 1, minReaderVersion <= formatVersion else {
            throw TaptionFinalierFormatError.invalid("generation versions")
        }
        guard sequence >= 1, savedAtMilliseconds >= 0 else {
            throw TaptionFinalierFormatError.invalid("generation sequence")
        }
        guard Set(parentGenerationIDs).count == parentGenerationIDs.count,
              !parentGenerationIDs.contains(generationID),
              parentGenerationIDs == parentGenerationIDs.sorted(by: { $0.uuidString < $1.uuidString }),
              (sequence == 1) == parentGenerationIDs.isEmpty
        else { throw TaptionFinalierFormatError.invalid("generation lineage") }

        guard files.count == TaptionFinalierCanonicalFile.allCases.count else {
            throw TaptionFinalierFormatError.invalid("generation file set")
        }
        for canonical in TaptionFinalierCanonicalFile.allCases {
            let matches = files.filter { $0.name == canonical.fileName }
            guard matches.count == 1, let entry = matches.first,
                  entry.role == canonical.role, entry.byteSize >= 0,
                  TaptionFinalierPackageLayout.isValidSHA256Hex(entry.sha256)
            else { throw TaptionFinalierFormatError.invalid("generation file \(canonical.fileName)") }
        }
        var seen = Set<TaptionFinalierBlobRef>()
        for blob in blobs {
            try blob.validate()
            guard seen.insert(blob).inserted else {
                throw TaptionFinalierFormatError.invalid("duplicate blob \(blob.sha256)")
            }
        }
        guard rootHash == computedRootHash else {
            throw TaptionFinalierFormatError.hashMismatch(name: TaptionFinalierPackageLayout.generationFileName)
        }
    }

    /// Verifies bytes of one canonical file against the ledger.
    public func verify(_ canonical: TaptionFinalierCanonicalFile, data: Data) throws {
        guard let entry = file(canonical),
              entry.byteSize == data.count,
              entry.sha256 == TaptionFinalierPackageLayout.sha256Hex(data)
        else { throw TaptionFinalierFormatError.hashMismatch(name: canonical.fileName) }
    }

    /// Gate, strict decode and structural validation.
    public static func decode(_ data: Data) throws -> Self {
        try TaptionFinalierSchema.gate(data, expectedFormat: format)
        let value = try TaptionFinalierCodec.decode(Self.self, from: data)
        try value.validate()
        return value
    }
}
