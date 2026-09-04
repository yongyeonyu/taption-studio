import CryptoKit
import Foundation

public nonisolated enum AIModelID: String, CaseIterable, Codable, Hashable, Sendable {
    case qwen3_1_7b_4bit = "qwen3_1.7b_4bit"
    case qwen3_4b_4bit = "qwen3_4b_4bit"

    public static let recommended = AIModelID.qwen3_1_7b_4bit

    public static func normalized(_ rawValue: String?) -> AIModelID? {
        guard let rawValue else { return nil }
        let value = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !value.isEmpty else { return nil }
        return Self(rawValue: value)
    }
}

/// One file that is allowed to be downloaded for a local LLM.
public nonisolated struct AIModelArtifactEntry: Equatable, Sendable {
    public let relativePath: String
    public let byteCount: Int64
    public let sha256: String

    public init(_ relativePath: String, _ byteCount: Int64, _ sha256: String) {
        self.relativePath = relativePath
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

/// A revision- and file-digest-pinned MLX model snapshot.
public nonisolated struct AIModelArtifactManifest: Equatable, Sendable {
    public static let algorithm = "sha256-file-manifest-v1"

    public let repository: String
    public let revision: String
    public let entries: [AIModelArtifactEntry]
    public let manifestDigest: String

    public init(
        repository: String,
        revision: String,
        entries: [AIModelArtifactEntry],
        manifestDigest: String
    ) {
        self.repository = repository
        self.revision = revision
        self.entries = entries
        self.manifestDigest = manifestDigest
    }

    public var totalByteCount: Int64 {
        entries.reduce(0) { $0 + $1.byteCount }
    }

    public func downloadURL(for entry: AIModelArtifactEntry) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "huggingface.co"
        components.path = "/\(repository)/resolve/\(revision)/\(entry.relativePath)"
        return components.url
    }

    public static func digest(of entries: [AIModelArtifactEntry]) -> String {
        var hasher = SHA256()
        for entry in entries.sorted(by: { $0.relativePath < $1.relativePath }) {
            hasher.update(data: Data(entry.relativePath.utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(String(entry.byteCount).utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(entry.sha256.utf8))
            hasher.update(data: Data([10]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public var manifestDigestIsIntact: Bool {
        Self.digest(of: entries) == manifestDigest
    }

    public var entriesAreWellFormed: Bool {
        guard !entries.isEmpty,
              revision.count == 40,
              revision.allSatisfy(\.isHexDigit),
              repository.split(separator: "/").count == 2 else {
            return false
        }

        var paths = Set<String>()
        return entries.allSatisfy { entry in
            let path = entry.relativePath
            guard entry.byteCount > 0,
                  entry.sha256.count == 64,
                  entry.sha256.allSatisfy({ "0123456789abcdef".contains($0) }),
                  !path.isEmpty,
                  !path.hasPrefix("/"),
                  !path.contains("\\"),
                  !path.split(separator: "/").contains(".."),
                  paths.insert(path).inserted else {
                return false
            }
            return URL(fileURLWithPath: path).standardizedFileURL.path
                == URL(fileURLWithPath: path).path
        }
    }
}

public nonisolated struct AIModelDescriptor: Equatable, Sendable {
    public let id: AIModelID
    public let displayName: String
    public let modelRepository: String
    public let revision: String
    public let artifactSourceURL: String
    public let upstreamModelURL: String
    public let codeLicense: String
    public let modelLicense: String
    public let requiresAttributionNotice: Bool
    public let expectedByteCount: Int64
    public let checksumAlgorithm: String
    public let checksum: String
    public let mlxSwiftVersion: String
    public let mlxSwiftLMVersion: String
    public let isRuntimeBound: Bool

    public init(
        id: AIModelID,
        displayName: String,
        modelRepository: String,
        revision: String,
        artifactSourceURL: String,
        upstreamModelURL: String,
        codeLicense: String,
        modelLicense: String,
        requiresAttributionNotice: Bool,
        expectedByteCount: Int64,
        checksumAlgorithm: String,
        checksum: String,
        mlxSwiftVersion: String,
        mlxSwiftLMVersion: String,
        isRuntimeBound: Bool
    ) {
        self.id = id
        self.displayName = displayName
        self.modelRepository = modelRepository
        self.revision = revision
        self.artifactSourceURL = artifactSourceURL
        self.upstreamModelURL = upstreamModelURL
        self.codeLicense = codeLicense
        self.modelLicense = modelLicense
        self.requiresAttributionNotice = requiresAttributionNotice
        self.expectedByteCount = expectedByteCount
        self.checksumAlgorithm = checksumAlgorithm
        self.checksum = checksum
        self.mlxSwiftVersion = mlxSwiftVersion
        self.mlxSwiftLMVersion = mlxSwiftLMVersion
        self.isRuntimeBound = isRuntimeBound
    }

    public var hasPinnedArtifactManifest: Bool {
        guard let manifest = AIModelCatalogStore.manifest(for: id) else { return false }
        return manifest.repository == modelRepository
            && manifest.revision == revision
            && manifest.totalByteCount == expectedByteCount
            && manifest.manifestDigest == checksum
            && manifest.manifestDigestIsIntact
            && manifest.entriesAreWellFormed
            && checksumAlgorithm == AIModelArtifactManifest.algorithm
    }
}

public nonisolated enum AIModelArtifactVerificationOutcome: Equatable, Sendable {
    case verified
    case manifestTampered
    case missingFile(String)
    case sizeMismatch(path: String, expected: Int64, actual: Int64)
    case digestMismatch(String)
    case unexpectedFile(String)
    case unreadableFile(String)
}

/// Pure disk verifier shared by install, launch readback and tests.
public nonisolated enum AIModelArtifactVerifier {
    public static func verify(
        manifest: AIModelArtifactManifest,
        installedAt directoryURL: URL,
        fileManager: FileManager = .default
    ) -> AIModelArtifactVerificationOutcome {
        guard manifest.entriesAreWellFormed, manifest.manifestDigestIsIntact else {
            return .manifestTampered
        }

        let expectedPaths = Set(manifest.entries.map(\.relativePath))
        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return .unreadableFile(directoryURL.path)
        }

        while let fileURL = enumerator.nextObject() as? URL {
            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values?.isSymbolicLink != true else {
                return .unexpectedFile(relativePath(of: fileURL, under: directoryURL))
            }
            guard values?.isRegularFile == true else { continue }
            let path = relativePath(of: fileURL, under: directoryURL)
            guard expectedPaths.contains(path) else {
                return .unexpectedFile(path)
            }
        }

        for entry in manifest.entries {
            let fileURL = directoryURL.appendingPathComponent(entry.relativePath, isDirectory: false)
            guard fileManager.fileExists(atPath: fileURL.path) else {
                return .missingFile(entry.relativePath)
            }
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
                  let actualSize = values.fileSize.map(Int64.init) else {
                return .unreadableFile(entry.relativePath)
            }
            guard actualSize == entry.byteCount else {
                return .sizeMismatch(
                    path: entry.relativePath,
                    expected: entry.byteCount,
                    actual: actualSize
                )
            }
            guard let digest = sha256(of: fileURL), digest == entry.sha256 else {
                return .digestMismatch(entry.relativePath)
            }
        }
        return .verified
    }

    public static func sha256(of fileURL: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try? handle.read(upToCount: 1024 * 1024), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func relativePath(of fileURL: URL, under directoryURL: URL) -> String {
        let root = directoryURL.standardizedFileURL.path
        let path = fileURL.standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }
}

/// The approved local-LLM catalog. Only the JSON/tokenizer files and the
/// safetensors weight file are needed by MLX Swift LM.
public nonisolated enum AIModelCatalogStore {
    public static let descriptors: [AIModelDescriptor] = [
        AIModelDescriptor(
            id: .qwen3_1_7b_4bit,
            displayName: "Qwen3 1.7B 4-bit",
            modelRepository: "mlx-community/Qwen3-1.7B-4bit",
            revision: "3b1b1768f8f8cf8351c712464f906e86c2b8269e",
            artifactSourceURL: "https://huggingface.co/mlx-community/Qwen3-1.7B-4bit",
            upstreamModelURL: "https://huggingface.co/Qwen/Qwen3-1.7B",
            codeLicense: "MIT",
            modelLicense: "Apache-2.0",
            requiresAttributionNotice: true,
            expectedByteCount: 982_341_391,
            checksumAlgorithm: AIModelArtifactManifest.algorithm,
            checksum: "597b43fdfeba9b41ce5c2de075bb14c93a83c55d84cce2dfade6b9cd5ee22c1f",
            mlxSwiftVersion: "0.31.6",
            mlxSwiftLMVersion: "3.31.4",
            isRuntimeBound: false
        ),
        AIModelDescriptor(
            id: .qwen3_4b_4bit,
            displayName: "Qwen3 4B 4-bit",
            modelRepository: "mlx-community/Qwen3-4B-4bit",
            revision: "4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25",
            artifactSourceURL: "https://huggingface.co/mlx-community/Qwen3-4B-4bit",
            upstreamModelURL: "https://huggingface.co/Qwen/Qwen3-4B",
            codeLicense: "MIT",
            modelLicense: "Apache-2.0",
            requiresAttributionNotice: true,
            expectedByteCount: 2_277_297_903,
            checksumAlgorithm: AIModelArtifactManifest.algorithm,
            checksum: "fc5d43c14b9f01711eb3d66b3e18d2f2df71e3f6ccedf58a3ef1238c322bdd5d",
            mlxSwiftVersion: "0.31.6",
            mlxSwiftLMVersion: "3.31.4",
            isRuntimeBound: false
        )
    ]

    public static func descriptor(for id: AIModelID) -> AIModelDescriptor? {
        descriptors.first { $0.id == id }
    }

    public static var selectableDescriptors: [AIModelDescriptor] { descriptors }

    public static func manifest(for id: AIModelID) -> AIModelArtifactManifest? {
        switch id {
        case .qwen3_1_7b_4bit:
            return AIModelArtifactManifest(
                repository: "mlx-community/Qwen3-1.7B-4bit",
                revision: "3b1b1768f8f8cf8351c712464f906e86c2b8269e",
                entries: [
                    .init("added_tokens.json", 707, "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
                    .init("config.json", 937, "507a6701220524eb8b283425bf0856a9ae4f21f4052e563896ddd668994b1dc7"),
                    .init("model.safetensors", 968_080_210, "0e86d9677e519323849eac1bc272caae88567a481ff188c431f70be543d9995f"),
                    .init("model.safetensors.index.json", 49_731, "1e3058d4ba4b04e4de35b74467725cbef90ff022198404218e48f21adc9cfa15"),
                    .init("special_tokens_map.json", 613, "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
                    .init("tokenizer.json", 11_422_654, "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
                    .init("tokenizer_config.json", 9_706, "253153d0738ceb4c668d2eff957714dd2bea0b56de772a9fdccd96cbf517e6a0"),
                    .init("vocab.json", 2_776_833, "ca10d7e9fb3ed18575dd1e277a2579c16d108e32f27439684afa0e10b1440910")
                ],
                manifestDigest: "597b43fdfeba9b41ce5c2de075bb14c93a83c55d84cce2dfade6b9cd5ee22c1f"
            )
        case .qwen3_4b_4bit:
            return AIModelArtifactManifest(
                repository: "mlx-community/Qwen3-4B-4bit",
                revision: "4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25",
                entries: [
                    .init("added_tokens.json", 707, "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
                    .init("config.json", 937, "b5efdcf3b0035a3638e7228dad4d85f5c4a23f156eb7cdb0b44c8366a5d34d9b"),
                    .init("model.safetensors", 2_263_022_529, "e240c0bdc0ebb0681bf0da0f98d9719fd6ebe269a3633f81542c13e81345651d"),
                    .init("model.safetensors.index.json", 63_924, "f7825defe5865d179c3b593173d37056be5f202dcb7153985cf74e75ecf1628b"),
                    .init("special_tokens_map.json", 613, "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
                    .init("tokenizer.json", 11_422_654, "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
                    .init("tokenizer_config.json", 9_706, "253153d0738ceb4c668d2eff957714dd2bea0b56de772a9fdccd96cbf517e6a0"),
                    .init("vocab.json", 2_776_833, "ca10d7e9fb3ed18575dd1e277a2579c16d108e32f27439684afa0e10b1440910")
                ],
                manifestDigest: "fc5d43c14b9f01711eb3d66b3e18d2f2df71e3f6ccedf58a3ef1238c322bdd5d"
            )
        }
    }
}
