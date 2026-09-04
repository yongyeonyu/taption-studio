import CryptoKit
import Foundation

public nonisolated enum SubtitleLearningArtifactKind: String, Codable, CaseIterable, Sendable {
    case correctionPolicy = "correction_policy"
    case packagingPolicy = "packaging_policy"
    case boundaryTimingModel = "boundary_timing_model"
    case llmAdapter = "llm_adapter"
    case dataset = "dataset"
}

public nonisolated struct SubtitleLearningArtifactDescriptor: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_artifact.v1"

    public let schemaVersion: String
    public let artifactID: UUID
    public let datasetID: UUID
    public let language: String
    public let kind: SubtitleLearningArtifactKind
    public let sourceRevision: Int
    public let byteCount: Int64
    public let sha256: String
    public let createdAtMillis: Int64

    public init(
        artifactID: UUID = UUID(),
        datasetID: UUID,
        language: String,
        kind: SubtitleLearningArtifactKind,
        sourceRevision: Int,
        byteCount: Int64,
        sha256: String,
        createdAtMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1_000)
    ) {
        self.schemaVersion = Self.schema
        self.artifactID = artifactID
        self.datasetID = datasetID
        self.language = language
        self.kind = kind
        self.sourceRevision = sourceRevision
        self.byteCount = byteCount
        self.sha256 = sha256
        self.createdAtMillis = createdAtMillis
    }

    public var isStructurallyValid: Bool {
        guard schemaVersion == Self.schema,
              artifactID.uuidString != "00000000-0000-0000-0000-000000000000",
              datasetID.uuidString != "00000000-0000-0000-0000-000000000000",
              language.unicodeScalars.count == 3,
              language.unicodeScalars.allSatisfy({ $0.value >= 97 && $0.value <= 122 }),
              sourceRevision >= 0,
              byteCount > 0,
              sha256.count == 64,
              sha256.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            return false
        }
        return true
    }
}

public nonisolated enum SubtitleLearningArtifactEvaluation: Equatable, Sendable {
    case valid(SubtitleLearningArtifactDescriptor)
    case missing
    case invalidManifest
    case missingPayload
    case unexpectedFile(String)
    case byteCountMismatch(expected: Int64, actual: Int64)
    case digestMismatch
    case unreadable
}

public nonisolated enum SubtitleLearningArtifactStoreError: Error, Equatable, Sendable {
    case invalidDescriptor
    case payloadMismatch
    case artifactAlreadyExists
    case missingArtifact
    case nothingToRollback
    case rollbackArtifactInvalid
    case fileOperationFailed
}

/// Owns only the subtitle-learning artifact namespace. Activation state is a
/// single atomically-replaced record, so activation and rollback never require
/// a partially-updated pair of pointers.
public nonisolated struct SubtitleLearningArtifactStore: Sendable {
    public static let rootDirectoryName = "subtitle-learning-artifacts-v1"
    public static let descriptorFileName = "descriptor.json"
    public static let payloadFileName = "payload.bin"

    /// These are literal, bounded legacy paths. Reset never scans for a prefix
    /// or deletes arbitrary files outside this exact list.
    public static let legacyFileRelativePaths = [
        "subtitle-learning.json",
        "subtitle-learning-state.json",
        "subtitle-learning-dataset.json",
        "subtitle-learning-artifact.json",
        "subtitle-learning-model.bin",
        "custom-subtitle-policy.json"
    ]

    private let rootURL: URL
    private let managedRootURL: URL
    private let versionsURL: URL
    private let activationURL: URL

    public init(rootURL: URL) {
        self.rootURL = rootURL.standardizedFileURL
        self.managedRootURL = self.rootURL.appendingPathComponent(
            Self.rootDirectoryName,
            isDirectory: true
        )
        self.versionsURL = self.managedRootURL.appendingPathComponent(
            "versions",
            isDirectory: true
        )
        self.activationURL = self.managedRootURL.appendingPathComponent(
            "activation.json",
            isDirectory: false
        )
    }

    public var managedDirectoryURL: URL { managedRootURL }

    public func evaluate(_ artifactID: UUID) -> SubtitleLearningArtifactEvaluation {
        let directory = artifactDirectoryURL(for: artifactID)
        let descriptorURL = directory.appendingPathComponent(Self.descriptorFileName)
        let payloadURL = directory.appendingPathComponent(Self.payloadFileName)
        guard FileManager.default.fileExists(atPath: directory.path) else { return .missing }
        guard let data = try? Data(contentsOf: descriptorURL),
              let descriptor = try? JSONDecoder().decode(
                  SubtitleLearningArtifactDescriptor.self,
                  from: data
              ),
              descriptor.artifactID == artifactID,
              descriptor.isStructurallyValid else {
            return .invalidManifest
        }
        guard FileManager.default.fileExists(atPath: payloadURL.path) else {
            return .missingPayload
        }
        guard !isSymbolicLink(descriptorURL), !isSymbolicLink(payloadURL) else {
            return .unreadable
        }
        if let extraFile = unexpectedFile(in: directory) {
            if extraFile == "__unreadable__" { return .unreadable }
            return .unexpectedFile(extraFile)
        }
        guard let actualByteCount = fileSize(of: payloadURL) else { return .unreadable }
        guard actualByteCount == descriptor.byteCount else {
            return .byteCountMismatch(expected: descriptor.byteCount, actual: actualByteCount)
        }
        guard sha256(of: payloadURL) == descriptor.sha256 else { return .digestMismatch }
        return .valid(descriptor)
    }

    public var activeArtifact: SubtitleLearningArtifactDescriptor? {
        guard let state = readActivationState(),
              let activeArtifactID = state.activeArtifactID else { return nil }
        guard case let .valid(descriptor) = evaluate(activeArtifactID) else { return nil }
        return descriptor
    }

    public var previousArtifact: SubtitleLearningArtifactDescriptor? {
        guard let state = readActivationState(),
              let previousArtifactID = state.previousArtifactID else { return nil }
        guard case let .valid(descriptor) = evaluate(previousArtifactID) else { return nil }
        return descriptor
    }

    @discardableResult
    public func activate(
        descriptor: SubtitleLearningArtifactDescriptor,
        payload: Data
    ) throws -> SubtitleLearningArtifactDescriptor {
        guard descriptor.isStructurallyValid else {
            throw SubtitleLearningArtifactStoreError.invalidDescriptor
        }
        guard Int64(payload.count) == descriptor.byteCount,
              digest(of: payload) == descriptor.sha256 else {
            throw SubtitleLearningArtifactStoreError.payloadMismatch
        }

        let destinationURL = artifactDirectoryURL(for: descriptor.artifactID)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            throw SubtitleLearningArtifactStoreError.artifactAlreadyExists
        }
        let previousState = readActivationState()
        let stagingURL = managedRootURL.appendingPathComponent(
            ".staging-\(UUID().uuidString)",
            isDirectory: true
        )

        do {
            try FileManager.default.createDirectory(
                at: versionsURL,
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: stagingURL,
                withIntermediateDirectories: true
            )
            try writeDescriptor(descriptor, to: stagingURL)
            try payload.write(
                to: stagingURL.appendingPathComponent(Self.payloadFileName),
                options: [.atomic]
            )
            try FileManager.default.moveItem(at: stagingURL, to: destinationURL)

            let nextState = ActivationState(
                activeArtifactID: descriptor.artifactID,
                previousArtifactID: previousState?.activeArtifactID
            )
            try writeActivationState(nextState)
            return descriptor
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try? FileManager.default.removeItem(at: destinationURL)
            }
            throw error is SubtitleLearningArtifactStoreError
                ? error
                : SubtitleLearningArtifactStoreError.fileOperationFailed
        }
    }

    @discardableResult
    public func rollback() throws -> SubtitleLearningArtifactDescriptor {
        guard let current = readActivationState(),
              let activeArtifactID = current.activeArtifactID,
              let previousArtifactID = current.previousArtifactID else {
            throw SubtitleLearningArtifactStoreError.nothingToRollback
        }
        guard case let .valid(descriptor) = evaluate(previousArtifactID) else {
            throw SubtitleLearningArtifactStoreError.rollbackArtifactInvalid
        }
        try writeActivationState(
            ActivationState(
                activeArtifactID: previousArtifactID,
                previousArtifactID: activeArtifactID
            )
        )
        return descriptor
    }

    public func remove(_ artifactID: UUID) throws {
        let directory = artifactDirectoryURL(for: artifactID)
        guard FileManager.default.fileExists(atPath: directory.path) else {
            throw SubtitleLearningArtifactStoreError.missingArtifact
        }

        if let current = readActivationState() {
            let removingActive = current.activeArtifactID == artifactID
            let nextActive = removingActive
                ? current.previousArtifactID
                : current.activeArtifactID
            let nextPrevious = removingActive || current.previousArtifactID == artifactID
                ? nil
                : current.previousArtifactID
            try writeActivationState(
                ActivationState(
                    activeArtifactID: nextActive == artifactID ? nil : nextActive,
                    previousArtifactID: nextPrevious == artifactID ? nil : nextPrevious
                )
            )
        }
        do {
            try FileManager.default.removeItem(at: directory)
        } catch {
            throw SubtitleLearningArtifactStoreError.fileOperationFailed
        }
    }

    /// Deletes this store's namespace and only the literal legacy paths above.
    public func reset() throws {
        if FileManager.default.fileExists(atPath: managedRootURL.path) {
            do {
                try FileManager.default.removeItem(at: managedRootURL)
            } catch {
                throw SubtitleLearningArtifactStoreError.fileOperationFailed
            }
        }
        for relativePath in Self.legacyFileRelativePaths {
            let legacyURL = rootURL.appendingPathComponent(relativePath, isDirectory: false)
            guard FileManager.default.fileExists(atPath: legacyURL.path) else { continue }
            do {
                try FileManager.default.removeItem(at: legacyURL)
            } catch {
                throw SubtitleLearningArtifactStoreError.fileOperationFailed
            }
        }
    }

    private struct ActivationState: Codable, Equatable, Sendable {
        let activeArtifactID: UUID?
        let previousArtifactID: UUID?
    }

    private func artifactDirectoryURL(for artifactID: UUID) -> URL {
        versionsURL.appendingPathComponent(artifactID.uuidString, isDirectory: true)
    }

    private func readActivationState() -> ActivationState? {
        guard let data = try? Data(contentsOf: activationURL) else { return nil }
        return try? JSONDecoder().decode(ActivationState.self, from: data)
    }

    private func writeActivationState(_ state: ActivationState) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            try writeAtomically(try encoder.encode(state), to: activationURL)
        } catch {
            throw SubtitleLearningArtifactStoreError.fileOperationFailed
        }
    }

    private func writeDescriptor(
        _ descriptor: SubtitleLearningArtifactDescriptor,
        to directory: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try writeAtomically(
            try encoder.encode(descriptor),
            to: directory.appendingPathComponent(Self.descriptorFileName)
        )
    }

    private func writeAtomically(_ data: Data, to url: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let temporaryURL = url.deletingLastPathComponent().appendingPathComponent(
            ".\(url.lastPathComponent).tmp-\(UUID().uuidString)"
        )
        defer { try? fileManager.removeItem(at: temporaryURL) }
        try data.write(to: temporaryURL, options: [.atomic])
        if fileManager.fileExists(atPath: url.path) {
            _ = try fileManager.replaceItemAt(url, withItemAt: temporaryURL)
        } else {
            try fileManager.moveItem(at: temporaryURL, to: url)
        }
    }

    private func unexpectedFile(in directory: URL) -> String? {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: []
        ) else { return "__unreadable__" }
        let rootPath = directory.resolvingSymlinksInPath().path
        while let url = enumerator.nextObject() as? URL {
            let candidatePath = url.resolvingSymlinksInPath().path
            guard candidatePath.hasPrefix(rootPath + "/") else { return "__unreadable__" }
            let relativePath = String(candidatePath.dropFirst(rootPath.count + 1))
            if relativePath == Self.descriptorFileName || relativePath == Self.payloadFileName {
                continue
            }
            return relativePath
        }
        return nil
    }

    private func isSymbolicLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    private func fileSize(of url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap(Int64.init)
    }

    private func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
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

    private func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
