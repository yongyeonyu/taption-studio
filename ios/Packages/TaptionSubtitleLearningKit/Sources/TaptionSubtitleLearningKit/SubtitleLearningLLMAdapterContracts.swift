import CryptoKit
import Foundation

public nonisolated enum SubtitleLearningLLMAdapterError: Error, Equatable, Sendable {
    case invalidData
    case unsupportedSchema(String)
    case invalidContract(String)
    case incompatible(String)
}

public nonisolated struct SubtitleLearningLLMAdapterBaseModel: Codable, Equatable, Sendable {
    public let id: String
    public let repository: String
    public let upstreamRepository: String
    public let revision: String
    public let modelLicense: String

    public init(
        id: String,
        repository: String,
        upstreamRepository: String,
        revision: String,
        modelLicense: String
    ) {
        self.id = id
        self.repository = repository
        self.upstreamRepository = upstreamRepository
        self.revision = revision
        self.modelLicense = modelLicense
    }

    private enum CodingKeys: String, CodingKey {
        case id, repository
        case upstreamRepository = "upstream_repository"
        case revision
        case modelLicense = "model_license"
    }
}

public nonisolated struct SubtitleLearningLLMAdapterRuntimeMetadata: Codable, Equatable, Sendable {
    public let name: String
    public let mlxSwiftVersion: String
    public let mlxSwiftLMVersion: String

    public init(name: String, mlxSwiftVersion: String, mlxSwiftLMVersion: String) {
        self.name = name
        self.mlxSwiftVersion = mlxSwiftVersion
        self.mlxSwiftLMVersion = mlxSwiftLMVersion
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case mlxSwiftVersion = "mlx_swift_version"
        case mlxSwiftLMVersion = "mlx_swift_lm_version"
    }
}

public nonisolated struct SubtitleLearningLLMAdapterValidationMetadata: Codable, Equatable, Sendable {
    public let status: String
    public let split: String
    public let metric: String
    public let comparison: String
    public let testSampleCount: Int
    public let testDatasetSHA256: String
    public let baseLoss: Double?
    public let basePerplexity: Double?
    public let adapterLoss: Double?
    public let adapterPerplexity: Double?
    public let promotionEligible: Bool

    public init(
        status: String,
        split: String = "source_media_disjoint",
        metric: String = "cross_entropy_loss",
        comparison: String = "adapter_loss_lte_base_loss",
        testSampleCount: Int,
        testDatasetSHA256: String,
        baseLoss: Double? = nil,
        basePerplexity: Double? = nil,
        adapterLoss: Double? = nil,
        adapterPerplexity: Double? = nil,
        promotionEligible: Bool
    ) {
        self.status = status
        self.split = split
        self.metric = metric
        self.comparison = comparison
        self.testSampleCount = testSampleCount
        self.testDatasetSHA256 = testDatasetSHA256
        self.baseLoss = baseLoss
        self.basePerplexity = basePerplexity
        self.adapterLoss = adapterLoss
        self.adapterPerplexity = adapterPerplexity
        self.promotionEligible = promotionEligible
    }

    public var isStructurallyValid: Bool {
        guard split == "source_media_disjoint",
              metric == "cross_entropy_loss",
              comparison == "adapter_loss_lte_base_loss",
              testSampleCount >= 0,
              testDatasetSHA256.count == 64,
              testDatasetSHA256.allSatisfy({ $0.isHexDigit }) else {
            return false
        }
        switch status {
        case "development_not_evaluated":
            return !promotionEligible
                && baseLoss == nil
                && basePerplexity == nil
                && adapterLoss == nil
                && adapterPerplexity == nil
        case "evaluated":
            guard testSampleCount > 0,
                  let baseLoss,
                  let basePerplexity,
                  let adapterLoss,
                  let adapterPerplexity,
                  baseLoss.isFinite,
                  baseLoss >= 0,
                  basePerplexity.isFinite,
                  basePerplexity > 0,
                  adapterLoss.isFinite,
                  adapterLoss >= 0,
                  adapterPerplexity.isFinite,
                  adapterPerplexity > 0 else {
                return false
            }
            return promotionEligible == (adapterLoss <= baseLoss)
        default:
            return false
        }
    }

    public var isPromotionEligible: Bool {
        isStructurallyValid && status == "evaluated" && promotionEligible
    }

    private enum CodingKeys: String, CodingKey {
        case status, split, metric, comparison
        case testSampleCount = "test_sample_count"
        case testDatasetSHA256 = "test_dataset_sha256"
        case baseLoss = "base_loss"
        case basePerplexity = "base_perplexity"
        case adapterLoss = "adapter_loss"
        case adapterPerplexity = "adapter_perplexity"
        case promotionEligible = "promotion_eligible"
    }
}

public nonisolated struct SubtitleLearningLLMAdapterTrainingMetadata: Codable, Equatable, Sendable {
    public let environment: String
    public let networkAccess: Bool
    public let sourceMediaIDs: [String]
    public let split: String
    public let validation: SubtitleLearningLLMAdapterValidationMetadata?

    public init(
        environment: String,
        networkAccess: Bool,
        sourceMediaIDs: [String],
        split: String,
        validation: SubtitleLearningLLMAdapterValidationMetadata? = nil
    ) {
        self.environment = environment
        self.networkAccess = networkAccess
        self.sourceMediaIDs = sourceMediaIDs
        self.split = split
        self.validation = validation
    }

    private enum CodingKeys: String, CodingKey {
        case environment
        case networkAccess = "network_access"
        case sourceMediaIDs = "source_media_ids"
        case split
        case validation
    }
}

public nonisolated struct SubtitleLearningLLMAdapterFile: Codable, Equatable, Sendable {
    public let path: String
    public let size: Int64
    public let sha256: String

    public init(path: String, size: Int64, sha256: String) {
        self.path = path
        self.size = size
        self.sha256 = sha256
    }
}

public nonisolated struct SubtitleLearningLLMAdapterDescriptor: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_llm_adapter.v1"
    public static let artifactType = "llm_adapter"
    public static let adapterFormat = "mlx_lora_peft"

    public let schema: String
    public let artifactType: String
    public let adapterFormat: String
    public let language: String
    public let baseModel: SubtitleLearningLLMAdapterBaseModel
    public let runtime: SubtitleLearningLLMAdapterRuntimeMetadata
    public let training: SubtitleLearningLLMAdapterTrainingMetadata
    public let files: [SubtitleLearningLLMAdapterFile]

    public init(
        schema: String = Self.schema,
        artifactType: String = Self.artifactType,
        adapterFormat: String = Self.adapterFormat,
        language: String,
        baseModel: SubtitleLearningLLMAdapterBaseModel,
        runtime: SubtitleLearningLLMAdapterRuntimeMetadata,
        training: SubtitleLearningLLMAdapterTrainingMetadata,
        files: [SubtitleLearningLLMAdapterFile]
    ) {
        self.schema = schema
        self.artifactType = artifactType
        self.adapterFormat = adapterFormat
        self.language = language
        self.baseModel = baseModel
        self.runtime = runtime
        self.training = training
        self.files = files
    }

    public static func decode(data: Data) throws -> Self {
        guard !data.isEmpty else { throw SubtitleLearningLLMAdapterError.invalidData }
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch let error as SubtitleLearningLLMAdapterError {
            throw error
        } catch {
            throw SubtitleLearningLLMAdapterError.invalidData
        }
    }

    public var isStructurallyValid: Bool {
        guard schema == Self.schema,
              artifactType == Self.artifactType,
              adapterFormat == Self.adapterFormat,
              CustomSubtitlePolicyLanguageKey.normalized(language) == language,
              Self.nonEmpty(baseModel.id),
              Self.nonEmpty(baseModel.repository),
              Self.nonEmpty(baseModel.upstreamRepository),
              Self.nonEmpty(baseModel.revision),
              Self.nonEmpty(baseModel.modelLicense),
              Self.nonEmpty(runtime.name),
              Self.nonEmpty(runtime.mlxSwiftVersion),
              Self.nonEmpty(runtime.mlxSwiftLMVersion),
              training.environment == "mac_local",
              training.networkAccess == false,
              training.split == "source_media_disjoint",
              training.sourceMediaIDs.allSatisfy({ Self.nonEmpty($0) }),
              training.validation?.isStructurallyValid ?? true,
              files.count >= 2 else {
            return false
        }
        let paths = files.map(\.path)
        guard Set(paths).count == paths.count,
              files.allSatisfy({
                  Self.isSafeRelativePath($0.path)
                      && $0.size > 0
                      && Self.isSHA256($0.sha256)
              }) else { return false }
        let hasConfig = files.contains {
            let name = URL(fileURLWithPath: $0.path).lastPathComponent
            return name == "adapter_config.json" || name == "config.json"
        }
        let hasWeights = files.contains {
            URL(fileURLWithPath: $0.path).pathExtension.lowercased() == "safetensors"
        }
        return hasConfig && hasWeights
    }

    public var isRuntimeEligible: Bool {
        isStructurallyValid && training.validation?.isPromotionEligible == true
    }

    public func isCompatible(
        with expected: SubtitleLearningLLMAdapterCompatibility
    ) -> Bool {
        isStructurallyValid
            && baseModel.id == expected.modelID
            && baseModel.revision == expected.modelRevision
            && runtime.name == expected.runtimeName
            && runtime.mlxSwiftVersion == expected.mlxSwiftVersion
            && runtime.mlxSwiftLMVersion == expected.mlxSwiftLMVersion
    }

    public static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.contains("\\"),
              !path.contains("\0"),
              !path.hasPrefix("/") else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return !components.isEmpty
            && components.allSatisfy({ component in
                !component.isEmpty && component != "." && component != ".."
            })
    }

    private static func nonEmpty(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isHexDigit }
    }

    private enum CodingKeys: String, CodingKey {
        case schema
        case artifactType = "artifact_type"
        case adapterFormat = "adapter_format"
        case language
        case baseModel = "base_model"
        case runtime
        case training
        case files
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            schema: try container.decode(String.self, forKey: .schema),
            artifactType: try container.decode(String.self, forKey: .artifactType),
            adapterFormat: try container.decode(String.self, forKey: .adapterFormat),
            language: try container.decode(String.self, forKey: .language),
            baseModel: try container.decode(
                SubtitleLearningLLMAdapterBaseModel.self,
                forKey: .baseModel
            ),
            runtime: try container.decode(
                SubtitleLearningLLMAdapterRuntimeMetadata.self,
                forKey: .runtime
            ),
            training: try container.decode(
                SubtitleLearningLLMAdapterTrainingMetadata.self,
                forKey: .training
            ),
            files: try container.decode([SubtitleLearningLLMAdapterFile].self, forKey: .files)
        )
        guard isStructurallyValid else {
            if schema != Self.schema {
                throw SubtitleLearningLLMAdapterError.unsupportedSchema(schema)
            }
            throw SubtitleLearningLLMAdapterError.invalidContract("metadata")
        }
    }
}

public nonisolated struct SubtitleLearningLLMAdapterCompatibility: Codable, Equatable, Sendable {
    public let modelID: String
    public let modelRevision: String
    public let runtimeName: String
    public let mlxSwiftVersion: String
    public let mlxSwiftLMVersion: String

    public init(
        modelID: String,
        modelRevision: String,
        runtimeName: String,
        mlxSwiftVersion: String,
        mlxSwiftLMVersion: String
    ) {
        self.modelID = modelID
        self.modelRevision = modelRevision
        self.runtimeName = runtimeName
        self.mlxSwiftVersion = mlxSwiftVersion
        self.mlxSwiftLMVersion = mlxSwiftLMVersion
    }

    public func matches(_ descriptor: SubtitleLearningLLMAdapterDescriptor) -> Bool {
        descriptor.isCompatible(with: self)
    }
}

public typealias LLMAdapterDescriptor = SubtitleLearningLLMAdapterDescriptor
public typealias LLMAdapterCompatibility = SubtitleLearningLLMAdapterCompatibility

public nonisolated struct SubtitleLearningLLMAdapterArchiveLimits: Equatable, Sendable {
    public let maximumFileCount: Int
    public let maximumFileBytes: Int64
    public let maximumTotalBytes: Int64

    public init(
        maximumFileCount: Int = 256,
        maximumFileBytes: Int64 = 256 * 1024 * 1024,
        maximumTotalBytes: Int64 = 512 * 1024 * 1024
    ) {
        self.maximumFileCount = max(1, maximumFileCount)
        self.maximumFileBytes = max(1, maximumFileBytes)
        self.maximumTotalBytes = max(1, maximumTotalBytes)
    }
}

public nonisolated struct SubtitleLearningLLMAdapterArchiveFile: Equatable, Sendable {
    public let path: String
    public let byteCount: Int64
    public let sha256: String

    public init(path: String, byteCount: Int64, sha256: String) {
        self.path = path
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

public nonisolated enum SubtitleLearningLLMAdapterExtractionError: Error, Equatable, Sendable {
    case invalidArchive
    case archiveTooLarge
    case unsupportedCompression
    case encryptedArchive
    case unsafePath(String)
    case duplicatePath(String)
    case symbolicLink(String)
    case missingDescriptor
    case descriptorInvalid
    case missingRequiredFile(String)
    case unexpectedFile(String)
    case fileSizeMismatch(String)
    case fileHashMismatch(String)
    case checksumMismatch(String)
    case destinationUnsafe
    case fileOperationFailed
}

/// A validated, reproducible extraction plan for the trainer's ZIP_STORED
/// adapter payload. Creating a plan verifies every central-directory entry,
/// local-header range, size and CRC before any destination is touched.
public nonisolated struct SubtitleLearningLLMAdapterExtractionPlan: Equatable, Sendable {
    public let descriptor: SubtitleLearningLLMAdapterDescriptor
    public let descriptorPath: String
    /// Relative directory containing the validated `adapter_config.json` and
    /// safetensors files. MLX consumers should use this path after
    /// materialization rather than reconstructing archive layout themselves.
    public let adapterRelativeDirectory: String
    public let files: [SubtitleLearningLLMAdapterArchiveFile]
    public let archiveSHA256: String
    public let totalByteCount: Int64

    private let limits: SubtitleLearningLLMAdapterArchiveLimits

    public static func make(
        from payload: Data,
        limits: SubtitleLearningLLMAdapterArchiveLimits = .init()
    ) throws -> Self {
        let archive = try ZipStoredArchive(data: payload, limits: limits)
        let descriptorEntries = archive.entries.filter {
            let basename = URL(fileURLWithPath: $0.path).lastPathComponent
            return basename == "llm_adapter_descriptor.json" || basename == "descriptor.json"
        }
        guard descriptorEntries.count == 1,
              let descriptorEntry = descriptorEntries.first else {
            throw SubtitleLearningLLMAdapterExtractionError.missingDescriptor
        }
        let descriptorData = archive.bytes(for: descriptorEntry)
        let descriptor: SubtitleLearningLLMAdapterDescriptor
        do {
            descriptor = try SubtitleLearningLLMAdapterDescriptor.decode(data: descriptorData)
        } catch {
            throw SubtitleLearningLLMAdapterExtractionError.descriptorInvalid
        }

        var matched = Set<String>()
        for file in descriptor.files {
            let candidates = archive.entries.filter {
                $0.path == file.path || $0.path.hasSuffix("/\(file.path)")
            }
            guard candidates.count == 1, let candidate = candidates.first else {
                throw SubtitleLearningLLMAdapterExtractionError.missingRequiredFile(file.path)
            }
            guard candidate.byteCount == file.size else {
                throw SubtitleLearningLLMAdapterExtractionError.fileSizeMismatch(file.path)
            }
            guard candidate.sha256.caseInsensitiveCompare(file.sha256) == .orderedSame else {
                throw SubtitleLearningLLMAdapterExtractionError.fileHashMismatch(file.path)
            }
            matched.insert(candidate.path)
        }

        let config = archive.entries.filter {
            let basename = URL(fileURLWithPath: $0.path).lastPathComponent
            return basename == "adapter_config.json" || basename == "config.json"
        }
        guard config.count == 1 else {
            throw SubtitleLearningLLMAdapterExtractionError.missingRequiredFile("adapter_config.json")
        }
        let weights = archive.entries.filter {
            URL(fileURLWithPath: $0.path).pathExtension.lowercased() == "safetensors"
        }
        guard !weights.isEmpty else {
            throw SubtitleLearningLLMAdapterExtractionError.missingRequiredFile("*.safetensors")
        }
        guard matched.contains(config[0].path), weights.allSatisfy({ matched.contains($0.path) }) else {
            throw SubtitleLearningLLMAdapterExtractionError.descriptorInvalid
        }

        let allowed = matched.union([descriptorEntry.path])
        for entry in archive.entries where !allowed.contains(entry.path) {
            throw SubtitleLearningLLMAdapterExtractionError.unexpectedFile(entry.path)
        }

        if let fineTuneType = (try? JSONSerialization.jsonObject(with: archive.bytes(for: config[0])) as? [String: Any])?["fine_tune_type"] as? String,
           fineTuneType.lowercased() != "lora" {
            throw SubtitleLearningLLMAdapterExtractionError.descriptorInvalid
        }

        let files = archive.entries.map {
            SubtitleLearningLLMAdapterArchiveFile(
                path: $0.path,
                byteCount: $0.byteCount,
                sha256: $0.sha256
            )
        }
        return Self(
            descriptor: descriptor,
            descriptorPath: descriptorEntry.path,
            adapterRelativeDirectory: Self.parentDirectory(of: config[0].path),
            files: files,
            archiveSHA256: SHA256.hash(data: payload).hexString,
            totalByteCount: archive.totalByteCount,
            limits: limits
        )
    }

    public init(
        payload: Data,
        limits: SubtitleLearningLLMAdapterArchiveLimits = .init()
    ) throws {
        self = try Self.make(from: payload, limits: limits)
    }

    /// Materializes only the validated archive files. Existing destinations
    /// and symlink destinations are rejected, and failed writes leave no
    /// partial adapter directory behind.
    @discardableResult
    public func materialize(
        _ payload: Data,
        to destination: URL
    ) throws -> URL {
        guard SHA256.hash(data: payload).hexString == archiveSHA256 else {
            throw SubtitleLearningLLMAdapterExtractionError.checksumMismatch("archive")
        }
        let current = try Self.make(from: payload, limits: limits)
        guard current == self else {
            throw SubtitleLearningLLMAdapterExtractionError.descriptorInvalid
        }
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            throw SubtitleLearningLLMAdapterExtractionError.destinationUnsafe
        }
        let parent = destination.deletingLastPathComponent()
        if fileManager.fileExists(atPath: parent.path), isSymlink(parent) {
            throw SubtitleLearningLLMAdapterExtractionError.destinationUnsafe
        }
        let staging = parent.appendingPathComponent(
            ".subtitle-learning-adapter-\(UUID().uuidString)",
            isDirectory: true
        )
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            let archive = try ZipStoredArchive(data: payload, limits: limits)
            for entry in archive.entries {
                let target = staging.appendingPathComponent(entry.path)
                guard SubtitleLearningLLMAdapterDescriptor.isSafeRelativePath(entry.path) else {
                    throw SubtitleLearningLLMAdapterExtractionError.unsafePath(entry.path)
                }
                try fileManager.createDirectory(
                    at: target.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try archive.bytes(for: entry).write(to: target, options: [.atomic])
            }
            try fileManager.moveItem(at: staging, to: destination)
            return destination
        } catch let error as SubtitleLearningLLMAdapterExtractionError {
            try? fileManager.removeItem(at: staging)
            throw error
        } catch {
            try? fileManager.removeItem(at: staging)
            throw SubtitleLearningLLMAdapterExtractionError.fileOperationFailed
        }
    }

    public func extract(
        from payload: Data,
        to destination: URL
    ) throws -> URL {
        try materialize(payload, to: destination)
    }

    /// Materializes and returns the directory that directly contains the
    /// adapter config, which is the runtime-facing adapter root.
    public func materializeAdapter(
        _ payload: Data,
        to destination: URL
    ) throws -> URL {
        try materialize(payload, to: destination)
        return destination.appendingPathComponent(adapterRelativeDirectory, isDirectory: true)
    }

    private init(
        descriptor: SubtitleLearningLLMAdapterDescriptor,
        descriptorPath: String,
        adapterRelativeDirectory: String,
        files: [SubtitleLearningLLMAdapterArchiveFile],
        archiveSHA256: String,
        totalByteCount: Int64,
        limits: SubtitleLearningLLMAdapterArchiveLimits
    ) {
        self.descriptor = descriptor
        self.descriptorPath = descriptorPath
        self.adapterRelativeDirectory = adapterRelativeDirectory
        self.files = files
        self.archiveSHA256 = archiveSHA256
        self.totalByteCount = totalByteCount
        self.limits = limits
    }

    private func isSymlink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    private static func parentDirectory(of path: String) -> String {
        let components = path.split(separator: "/", omittingEmptySubsequences: true)
        guard components.count > 1 else { return "" }
        return components.dropLast().joined(separator: "/")
    }
}

public enum SubtitleLearningLLMAdapterExtractor {
    public static func makePlan(
        from payload: Data,
        limits: SubtitleLearningLLMAdapterArchiveLimits = .init()
    ) throws -> SubtitleLearningLLMAdapterExtractionPlan {
        try SubtitleLearningLLMAdapterExtractionPlan.make(from: payload, limits: limits)
    }

    @discardableResult
    public static func materialize(
        _ payload: Data,
        to destination: URL,
        limits: SubtitleLearningLLMAdapterArchiveLimits = .init()
    ) throws -> URL {
        let plan = try makePlan(from: payload, limits: limits)
        return try plan.materialize(payload, to: destination)
    }

    @discardableResult
    public static func materializeAdapter(
        _ payload: Data,
        to destination: URL,
        limits: SubtitleLearningLLMAdapterArchiveLimits = .init()
    ) throws -> URL {
        let plan = try makePlan(from: payload, limits: limits)
        return try plan.materializeAdapter(payload, to: destination)
    }
}

private struct ZipStoredArchive: Sendable {
    struct Entry: Equatable, Sendable {
        let path: String
        let dataOffset: Int
        let byteCount: Int64
        let crc32: UInt32
        let sha256: String
    }

    let data: Data
    let entries: [Entry]
    let totalByteCount: Int64

    init(data: Data, limits: SubtitleLearningLLMAdapterArchiveLimits) throws {
        guard data.count >= 22 else { throw SubtitleLearningLLMAdapterExtractionError.invalidArchive }
        let eocd = Self.findEOCD(in: data) ?? -1
        guard eocd >= 0,
              let disk = data.u16(at: eocd + 4),
              let centralDisk = data.u16(at: eocd + 6),
              let entriesOnDisk = data.u16(at: eocd + 8),
              let entryCount = data.u16(at: eocd + 10),
              let centralSize = data.u32(at: eocd + 12),
              let centralOffset = data.u32(at: eocd + 16),
              disk == 0,
              centralDisk == 0,
              entriesOnDisk == entryCount,
              entryCount > 0,
              entryCount != 0xffff,
              centralSize != 0xffff_ffff,
              centralOffset != 0xffff_ffff else {
            throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
        }
        let centralStart = Int(centralOffset)
        let centralLength = Int(centralSize)
        guard centralStart >= 0,
              centralLength >= 0,
              centralStart <= data.count,
              centralLength <= data.count - centralStart,
              centralStart + centralLength <= eocd else {
            throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
        }
        guard Int(entryCount) <= limits.maximumFileCount else {
            throw SubtitleLearningLLMAdapterExtractionError.archiveTooLarge
        }

        var entries: [Entry] = []
        var seen = Set<String>()
        var offset = centralStart
        var total: Int64 = 0
        var dataRanges: [Range<Int>] = []
        for _ in 0..<Int(entryCount) {
            guard data.u32(at: offset) == 0x0201_4b50,
                  let madeBy = data.u16(at: offset + 4),
                  let flags = data.u16(at: offset + 8),
                  let method = data.u16(at: offset + 10),
                  let crc = data.u32(at: offset + 16),
                  let compressedSize = data.u32(at: offset + 20),
                  let uncompressedSize = data.u32(at: offset + 24),
                  let nameLength = data.u16(at: offset + 28),
                  let extraLength = data.u16(at: offset + 30),
                  let commentLength = data.u16(at: offset + 32),
                  let externalAttributes = data.u32(at: offset + 38),
                  let localOffset = data.u32(at: offset + 42),
                  flags & 0x0001 == 0,
                  flags & ~0x0808 == 0,
                  method == 0,
                  compressedSize == uncompressedSize,
                  compressedSize != 0xffff_ffff,
                  uncompressedSize != 0xffff_ffff else {
                if data.u16(at: offset + 8).map({ $0 & 0x0001 != 0 }) == true {
                    throw SubtitleLearningLLMAdapterExtractionError.encryptedArchive
                }
                if data.u16(at: offset + 10).map({ $0 != 0 }) == true {
                    throw SubtitleLearningLLMAdapterExtractionError.unsupportedCompression
                }
                throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
            }
            let recordLength = 46 + Int(nameLength) + Int(extraLength) + Int(commentLength)
            guard recordLength >= 46,
                  offset <= data.count,
                  recordLength <= data.count - offset,
                  let name = data.stringUTF8(at: offset + 46, length: Int(nameLength)),
                  SubtitleLearningLLMAdapterDescriptor.isSafeRelativePath(name) else {
                throw SubtitleLearningLLMAdapterExtractionError.unsafePath("central-directory")
            }
            if !seen.insert(name).inserted {
                throw SubtitleLearningLLMAdapterExtractionError.duplicatePath(name)
            }
            let unixType = (madeBy >> 8) == 3 ? externalAttributes >> 16 & 0xf000 : 0
            if unixType == 0xa000 || externalAttributes & 0x10 != 0 {
                throw SubtitleLearningLLMAdapterExtractionError.symbolicLink(name)
            }
            let local = Int(localOffset)
            guard local >= 0,
                  local + 30 <= centralStart,
                  data.u32(at: local) == 0x0403_4b50,
                  let localFlags = data.u16(at: local + 6),
                  let localMethod = data.u16(at: local + 8),
                  let localNameLength = data.u16(at: local + 26),
                  let localExtraLength = data.u16(at: local + 28),
                  localFlags == flags,
                  localMethod == method,
                  local + 30 + Int(localNameLength) + Int(localExtraLength) <= centralStart,
                  data.stringUTF8(at: local + 30, length: Int(localNameLength)) == name else {
                throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
            }
            let payloadStart = local + 30 + Int(localNameLength) + Int(localExtraLength)
            let payloadLength = Int(compressedSize)
            guard payloadStart >= 0,
                  payloadLength <= data.count - payloadStart,
                  payloadStart + payloadLength <= centralStart,
                  Int64(payloadLength) <= limits.maximumFileBytes,
                  total <= limits.maximumTotalBytes - Int64(payloadLength) else {
                throw SubtitleLearningLLMAdapterExtractionError.archiveTooLarge
            }
            let payloadRange = payloadStart..<(payloadStart + payloadLength)
            guard !dataRanges.contains(where: { $0.overlaps(payloadRange) }) else {
                throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
            }
            dataRanges.append(payloadRange)
            let payload = data.subdata(in: payloadRange)
            guard Self.crc32(payload) == crc else {
                throw SubtitleLearningLLMAdapterExtractionError.checksumMismatch(name)
            }
            entries.append(
                Entry(
                    path: name,
                    dataOffset: payloadStart,
                    byteCount: Int64(payloadLength),
                    crc32: crc,
                    sha256: SHA256.hash(data: payload).hexString
                )
            )
            total += Int64(payloadLength)
            offset += recordLength
        }
        guard offset == centralStart + centralLength else {
            throw SubtitleLearningLLMAdapterExtractionError.invalidArchive
        }
        self.data = data
        self.entries = entries
        self.totalByteCount = total
    }

    func bytes(for entry: Entry) -> Data {
        data.subdata(in: entry.dataOffset..<(entry.dataOffset + Int(entry.byteCount)))
    }

    private static func findEOCD(in data: Data) -> Int? {
        let lowerBound = max(0, data.count - 22 - 65_535)
        guard data.count >= 22 else { return nil }
        for offset in stride(from: data.count - 22, through: lowerBound, by: -1) {
            if data.u32(at: offset) == 0x0605_4b50 {
                return offset
            }
        }
        return nil
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffff_ffff
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xedb8_8320 : crc >> 1
            }
        }
        return ~crc
    }
}

private extension Data {
    func u16(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        return UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func u32(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        return UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }

    func stringUTF8(at offset: Int, length: Int) -> String? {
        guard offset >= 0, length >= 0, length <= count - offset else { return nil }
        return String(data: subdata(in: offset..<(offset + length)), encoding: .utf8)
    }
}

private extension SHA256.Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
