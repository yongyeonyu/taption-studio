import CryptoKit
import Foundation

public nonisolated enum SubtitleLearningArtifactKind: String, Codable, CaseIterable, Sendable {
    case correctionPolicy = "correction_policy"
    case packagingPolicy = "packaging_policy"
    case boundaryTimingModel = "boundary_timing_model"
    case llmAdapter = "llm_adapter"
    case dataset = "dataset"
}

/// The independent activation slot for one language and artifact kind.
///
/// Keeping the key value-based lets callers read the complete registry without
/// importing an app model, while the legacy `activeArtifact` property remains
/// available for older consumers that only ever had one artifact.
public nonisolated struct SubtitleLearningArtifactActivationKey: Codable, Equatable, Hashable, Sendable {
    public let language: String
    public let kind: SubtitleLearningArtifactKind

    public init(language: String, kind: SubtitleLearningArtifactKind) {
        self.language = CustomSubtitlePolicyLanguageKey.normalized(language)
            ?? language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.kind = kind
    }

    public var rawValue: String {
        "\(language)|\(kind.rawValue)"
    }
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

/// Owns only the subtitle-learning artifact namespace. Activation state is one
/// atomically-replaced registry record, so activating or rolling back one slot
/// never publishes a partially-updated pair of pointers. The decoder also
/// understands the original single-pointer record for on-device migration.
public nonisolated struct SubtitleLearningArtifactStore: Sendable {
    public static let rootDirectoryName = "subtitle-learning-artifacts-v1"
    public static let descriptorFileName = "descriptor.json"
    public static let payloadFileName = "payload.bin"
    public static let trustReceiptFileName = "trust-receipt.json"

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
        evaluateCore(artifactID, checkTrust: true)
    }

    private func evaluateWithoutTrust(_ artifactID: UUID) -> SubtitleLearningArtifactEvaluation {
        evaluateCore(artifactID, checkTrust: false)
    }

    private func evaluateCore(
        _ artifactID: UUID,
        checkTrust: Bool
    ) -> SubtitleLearningArtifactEvaluation {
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
        if checkTrust && FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(Self.trustReceiptFileName).path
        ), validatedTrustReceipt(for: descriptor) == nil {
            return .invalidManifest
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

    /// All valid currently active artifacts, independently keyed by language
    /// and kind. Invalid pointers are omitted (fail-closed).
    public var activeArtifacts: [SubtitleLearningArtifactActivationKey: SubtitleLearningArtifactDescriptor] {
        descriptors(for: readActivationState()?.activeArtifactIDs ?? [:])
    }

    /// All valid rollback candidates, independently keyed by language and kind.
    public var previousArtifacts: [SubtitleLearningArtifactActivationKey: SubtitleLearningArtifactDescriptor] {
        descriptors(for: readActivationState()?.previousArtifactIDs ?? [:])
    }

    public var activeArtifactIDs: [SubtitleLearningArtifactActivationKey: UUID] {
        (readActivationState()?.activeArtifactIDs ?? [:]).reduce(into: [:]) { result, entry in
            guard let key = key(from: entry.key) else { return }
            result[key] = entry.value
        }
    }

    public var previousArtifactIDs: [SubtitleLearningArtifactActivationKey: UUID] {
        (readActivationState()?.previousArtifactIDs ?? [:]).reduce(into: [:]) { result, entry in
            guard let key = key(from: entry.key) else { return }
            result[key] = entry.value
        }
    }

    /// Compatibility accessor for pre-registry consumers. New code should use
    /// `activeArtifact(for:kind:)`; this returns the artifact most recently
    /// published through this store, or the sole registry entry.
    public var activeArtifact: SubtitleLearningArtifactDescriptor? {
        guard let state = readActivationState() else { return nil }
        let candidateID = state.lastActivatedArtifactID ?? state.legacyActiveArtifactID
        if let candidateID,
           case let .valid(descriptor) = evaluate(candidateID) {
            return descriptor
        }
        guard state.activeArtifactIDs.count == 1,
              let onlyID = state.activeArtifactIDs.values.first,
              case let .valid(descriptor) = evaluate(onlyID) else { return nil }
        return descriptor
    }

    /// Compatibility accessor for pre-registry consumers.
    public var previousArtifact: SubtitleLearningArtifactDescriptor? {
        guard let state = readActivationState() else { return nil }
        let candidateID = state.legacyPreviousArtifactID
            ?? state.previousArtifactIDs.values.first
        guard let candidateID,
              case let .valid(descriptor) = evaluate(candidateID) else { return nil }
        return descriptor
    }

    public func activeArtifact(
        for language: String,
        kind: SubtitleLearningArtifactKind
    ) -> SubtitleLearningArtifactDescriptor? {
        activeArtifact(for: SubtitleLearningArtifactActivationKey(language: language, kind: kind))
    }

    public func activeArtifact(
        for key: SubtitleLearningArtifactActivationKey
    ) -> SubtitleLearningArtifactDescriptor? {
        guard let id = readActivationState()?.activeArtifactIDs[key.rawValue],
              case let .valid(descriptor) = evaluate(id),
              descriptor.language == key.language,
              descriptor.kind == key.kind else { return nil }
        return descriptor
    }

    public func previousArtifact(
        for language: String,
        kind: SubtitleLearningArtifactKind
    ) -> SubtitleLearningArtifactDescriptor? {
        previousArtifact(for: SubtitleLearningArtifactActivationKey(language: language, kind: kind))
    }

    public func previousArtifact(
        for key: SubtitleLearningArtifactActivationKey
    ) -> SubtitleLearningArtifactDescriptor? {
        guard let id = readActivationState()?.previousArtifactIDs[key.rawValue],
              case let .valid(descriptor) = evaluate(id),
              descriptor.language == key.language,
              descriptor.kind == key.kind else { return nil }
        return descriptor
    }

    /// Returns bytes only after re-reading and re-verifying the managed
    /// descriptor/payload pair. App adapters never need to reconstruct the
    /// private `versions` layout.
    public func validatedPayload(
        for descriptor: SubtitleLearningArtifactDescriptor
    ) -> Data? {
        guard evaluate(descriptor.artifactID) == .valid(descriptor) else { return nil }
        let payloadURL = artifactDirectoryURL(for: descriptor.artifactID)
            .appendingPathComponent(Self.payloadFileName)
        guard let data = try? Data(contentsOf: payloadURL),
              Int64(data.count) == descriptor.byteCount,
              digest(of: data) == descriptor.sha256 else { return nil }
        return data
    }

    /// Returns the optional trainer trust receipt persisted with this version.
    /// A legacy descriptor/payload activation intentionally returns nil.
    public func validatedTrustReceipt(
        for descriptor: SubtitleLearningArtifactDescriptor
    ) -> SubtitleLearningArtifactTrustReceipt? {
        guard evaluateWithoutTrust(descriptor.artifactID) == .valid(descriptor) else { return nil }
        let url = artifactDirectoryURL(for: descriptor.artifactID)
            .appendingPathComponent(Self.trustReceiptFileName)
        guard !isSymbolicLink(url),
              let data = try? Data(contentsOf: url),
              let receipt = try? JSONDecoder().decode(
                  SubtitleLearningArtifactTrustReceipt.self,
                  from: data
              ),
              receipt.isStructurallyValid,
              receipt.rolePayloadSHA256.caseInsensitiveCompare(descriptor.sha256) == .orderedSame,
              receipt.rolePayloadByteCount.map({ $0 == descriptor.byteCount }) ?? true,
              receipt.roleMatches(descriptor.kind) else { return nil }
        return receipt
    }

    public func validatedTrustReceipt(
        for language: String,
        kind: SubtitleLearningArtifactKind
    ) -> SubtitleLearningArtifactTrustReceipt? {
        guard let descriptor = activeArtifact(for: language, kind: kind) else { return nil }
        return validatedTrustReceipt(for: descriptor)
    }

    public func validatedPayload(
        for language: String,
        kind: SubtitleLearningArtifactKind
    ) -> Data? {
        guard let descriptor = activeArtifact(for: language, kind: kind) else { return nil }
        return validatedPayload(for: descriptor)
    }

    public func validatedPayload(
        for key: SubtitleLearningArtifactActivationKey
    ) -> Data? {
        guard let descriptor = activeArtifact(for: key) else { return nil }
        return validatedPayload(for: descriptor)
    }

    @discardableResult
    public func activate(
        descriptor: SubtitleLearningArtifactDescriptor,
        payload: Data
    ) throws -> SubtitleLearningArtifactDescriptor {
        try activate(descriptor: descriptor, payload: payload, trustReceipt: nil)
    }

    private func activate(
        descriptor: SubtitleLearningArtifactDescriptor,
        payload: Data,
        trustReceipt: SubtitleLearningArtifactTrustReceipt?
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
            if let trustReceipt {
                try writeTrustReceipt(trustReceipt, to: stagingURL)
            }
            try FileManager.default.moveItem(at: stagingURL, to: destinationURL)

            var nextState = previousState ?? ActivationState()
            let key = SubtitleLearningArtifactActivationKey(
                language: descriptor.language,
                kind: descriptor.kind
            )
            let legacyPreviousID: UUID? = {
                guard let legacyID = previousState?.legacyActiveArtifactID,
                      case let .valid(legacyDescriptor) = evaluate(legacyID),
                      legacyDescriptor.language == key.language,
                      legacyDescriptor.kind == key.kind else { return nil }
                return legacyID
            }()
            nextState.activeArtifactIDs[key.rawValue] = descriptor.artifactID
            nextState.previousArtifactIDs[key.rawValue] = previousState?.activeArtifactIDs[key.rawValue]
                ?? legacyPreviousID
            if nextState.previousArtifactIDs[key.rawValue] == nil {
                nextState.previousArtifactIDs.removeValue(forKey: key.rawValue)
            }
            nextState.lastActivatedArtifactID = descriptor.artifactID
            // Keep the old pointer fields populated for older consumers that
            // decode the record directly.
            nextState.legacyActiveArtifactID = descriptor.artifactID
            nextState.legacyPreviousArtifactID = previousState?.activeArtifactIDs[key.rawValue]
                ?? legacyPreviousID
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

    /// Release-facing import path. The old descriptor/payload API remains
    /// available for compatibility, while this overload requires the trainer
    /// provenance receipt unless the caller explicitly opts into development
    /// imports.
    @discardableResult
    public func activate(
        _ envelope: SubtitleLearningArtifactImportEnvelope,
        requireReleaseTrust: Bool = true
    ) throws -> SubtitleLearningArtifactDescriptor {
        let payload = try envelope.validate(requireReleaseTrust: requireReleaseTrust)
        return try activate(
            descriptor: envelope.descriptor,
            payload: payload,
            trustReceipt: envelope.trustReceipt
        )
    }

    @discardableResult
    public func rollback() throws -> SubtitleLearningArtifactDescriptor {
        guard let current = readActivationState() else {
            throw SubtitleLearningArtifactStoreError.nothingToRollback
        }
        if let legacyActive = current.legacyActiveArtifactID,
           let legacyPrevious = current.legacyPreviousArtifactID,
           current.activeArtifactIDs.isEmpty {
            guard case let .valid(descriptor) = evaluate(legacyPrevious) else {
                throw SubtitleLearningArtifactStoreError.rollbackArtifactInvalid
            }
            var next = current
            next.legacyActiveArtifactID = legacyPrevious
            next.legacyPreviousArtifactID = legacyActive
            next.lastActivatedArtifactID = legacyPrevious
            try writeActivationState(next)
            return descriptor
        }
        guard let key = mostRecentlyActivatedKey(in: current),
              let descriptor = try rollback(language: key.language, kind: key.kind) else {
            throw SubtitleLearningArtifactStoreError.nothingToRollback
        }
        return descriptor
    }

    @discardableResult
    public func rollback(
        language: String,
        kind: SubtitleLearningArtifactKind
    ) throws -> SubtitleLearningArtifactDescriptor? {
        let key = SubtitleLearningArtifactActivationKey(language: language, kind: kind)
        guard var state = readActivationState(),
              let activeID = state.activeArtifactIDs[key.rawValue],
              let previousID = state.previousArtifactIDs[key.rawValue] else {
            throw SubtitleLearningArtifactStoreError.nothingToRollback
        }
        guard case let .valid(descriptor) = evaluate(previousID),
              descriptor.language == key.language,
              descriptor.kind == key.kind else {
            throw SubtitleLearningArtifactStoreError.rollbackArtifactInvalid
        }
        state.activeArtifactIDs[key.rawValue] = previousID
        state.previousArtifactIDs[key.rawValue] = activeID
        state.lastActivatedArtifactID = previousID
        state.legacyActiveArtifactID = previousID
        state.legacyPreviousArtifactID = activeID
        try writeActivationState(state)
        return descriptor
    }

    public func remove(_ artifactID: UUID) throws {
        let directory = artifactDirectoryURL(for: artifactID)
        guard FileManager.default.fileExists(atPath: directory.path) else {
            throw SubtitleLearningArtifactStoreError.missingArtifact
        }

        if var current = readActivationState() {
            for key in current.activeArtifactIDs.keys where current.activeArtifactIDs[key] == artifactID {
                let previous = current.previousArtifactIDs[key]
                if let previous {
                    current.activeArtifactIDs[key] = previous
                } else {
                    current.activeArtifactIDs.removeValue(forKey: key)
                }
                current.previousArtifactIDs.removeValue(forKey: key)
            }
            current.previousArtifactIDs = current.previousArtifactIDs.filter { $0.value != artifactID }
            if current.legacyActiveArtifactID == artifactID {
                current.legacyActiveArtifactID = current.activeArtifactIDs.values.first
                current.legacyPreviousArtifactID = nil
            }
            if current.legacyPreviousArtifactID == artifactID {
                current.legacyPreviousArtifactID = nil
            }
            if current.lastActivatedArtifactID == artifactID {
                current.lastActivatedArtifactID = current.legacyActiveArtifactID
            }
            try writeActivationState(current)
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
        var activeArtifactIDs: [String: UUID] = [:]
        var previousArtifactIDs: [String: UUID] = [:]
        var legacyActiveArtifactID: UUID?
        var legacyPreviousArtifactID: UUID?
        var lastActivatedArtifactID: UUID?

        private enum CodingKeys: String, CodingKey {
            case activeArtifactIDs
            case previousArtifactIDs
            case activeArtifactID
            case previousArtifactID
            case lastActivatedArtifactID
        }

        init() {}

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            activeArtifactIDs = try container.decodeIfPresent(
                [String: UUID].self,
                forKey: .activeArtifactIDs
            ) ?? [:]
            previousArtifactIDs = try container.decodeIfPresent(
                [String: UUID].self,
                forKey: .previousArtifactIDs
            ) ?? [:]
            legacyActiveArtifactID = try container.decodeIfPresent(UUID.self, forKey: .activeArtifactID)
            legacyPreviousArtifactID = try container.decodeIfPresent(UUID.self, forKey: .previousArtifactID)
            lastActivatedArtifactID = try container.decodeIfPresent(UUID.self, forKey: .lastActivatedArtifactID)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(activeArtifactIDs, forKey: .activeArtifactIDs)
            try container.encode(previousArtifactIDs, forKey: .previousArtifactIDs)
            try container.encodeIfPresent(legacyActiveArtifactID, forKey: .activeArtifactID)
            try container.encodeIfPresent(legacyPreviousArtifactID, forKey: .previousArtifactID)
            try container.encodeIfPresent(lastActivatedArtifactID, forKey: .lastActivatedArtifactID)
        }
    }

    private func artifactDirectoryURL(for artifactID: UUID) -> URL {
        versionsURL.appendingPathComponent(artifactID.uuidString, isDirectory: true)
    }

    private func readActivationState() -> ActivationState? {
        guard let data = try? Data(contentsOf: activationURL) else { return nil }
        return try? JSONDecoder().decode(ActivationState.self, from: data)
    }

    private func key(from rawValue: String) -> SubtitleLearningArtifactActivationKey? {
        let components = rawValue.split(separator: "|", omittingEmptySubsequences: false)
        guard components.count == 2,
              let kind = SubtitleLearningArtifactKind(rawValue: String(components[1])),
              let language = CustomSubtitlePolicyLanguageKey.normalized(String(components[0])) else {
            return nil
        }
        return SubtitleLearningArtifactActivationKey(language: language, kind: kind)
    }

    private func descriptors(
        for ids: [String: UUID]
    ) -> [SubtitleLearningArtifactActivationKey: SubtitleLearningArtifactDescriptor] {
        ids.reduce(into: [:]) { result, entry in
            guard let key = key(from: entry.key),
                  case let .valid(descriptor) = evaluate(entry.value),
                  descriptor.language == key.language,
                  descriptor.kind == key.kind else { return }
            result[key] = descriptor
        }
    }

    private func mostRecentlyActivatedKey(
        in state: ActivationState
    ) -> SubtitleLearningArtifactActivationKey? {
        if let id = state.lastActivatedArtifactID {
            return state.activeArtifactIDs.first { $0.value == id }.flatMap { key(from: $0.key) }
        }
        if state.activeArtifactIDs.count == 1 {
            return state.activeArtifactIDs.keys.first.flatMap(key(from:))
        }
        return nil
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

    private func writeTrustReceipt(
        _ receipt: SubtitleLearningArtifactTrustReceipt,
        to directory: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try writeAtomically(
            try encoder.encode(receipt),
            to: directory.appendingPathComponent(Self.trustReceiptFileName)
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
            if relativePath == Self.trustReceiptFileName {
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
