import CryptoKit
import Foundation

/// Trainer provenance carried beside the iPad payload. The receipt does not
/// pretend to be a signature verifier; it preserves the signed-manifest
/// identity and lets release admission reject missing/dev-only trust.
public nonisolated struct SubtitleLearningArtifactTrustReceipt: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_manifest_trust_receipt.v1"

    public let schema: String
    public let manifestSHA256: String
    public let signatureAlgorithm: String
    public let modelID: String
    public let modelRevision: String
    public let promotionEligible: Bool
    public let role: String
    public let rolePayloadSHA256: String
    public let version: String
    public let signatureStatus: String?
    public let model: ModelIdentity?
    public let rolePayload: RolePayload?
    public let rolePayloadByteCount: Int64?
    public let promotionEligibility: [String: Bool]?
    public let networkAccess: Bool?
    public let externalTransfer: Bool?

    public struct ModelIdentity: Codable, Equatable, Sendable {
        public let id: String
        public let revision: String

        public init(id: String, revision: String) {
            self.id = id
            self.revision = revision
        }
    }

    public struct RolePayload: Codable, Equatable, Sendable {
        public let sha256: String
        public let byteCount: Int64

        public init(sha256: String, byteCount: Int64) {
            self.sha256 = sha256
            self.byteCount = byteCount
        }

        private enum CodingKeys: String, CodingKey {
            case sha256
            case byteCount = "byte_count"
        }
    }

    public init(
        manifestSHA256: String,
        signatureAlgorithm: String,
        modelID: String,
        modelRevision: String,
        promotionEligible: Bool,
        role: String,
        rolePayloadSHA256: String,
        schema: String = Self.schema,
        version: String = "1.0.0",
        signatureStatus: String? = nil,
        model: ModelIdentity? = nil,
        rolePayload: RolePayload? = nil,
        rolePayloadByteCount: Int64? = nil,
        promotionEligibility: [String: Bool]? = nil,
        networkAccess: Bool? = nil,
        externalTransfer: Bool? = nil
    ) {
        self.schema = schema
        self.manifestSHA256 = manifestSHA256
        self.signatureAlgorithm = signatureAlgorithm
        self.modelID = modelID
        self.modelRevision = modelRevision
        self.promotionEligible = promotionEligible
        self.role = role
        self.rolePayloadSHA256 = rolePayloadSHA256
        self.version = version
        self.signatureStatus = signatureStatus
        self.model = model
        self.rolePayload = rolePayload
        self.rolePayloadByteCount = rolePayloadByteCount
        self.promotionEligibility = promotionEligibility
        self.networkAccess = networkAccess
        self.externalTransfer = externalTransfer
    }

    public var isStructurallyValid: Bool {
        schema == Self.schema
            && Self.isSHA256(manifestSHA256)
            && !signatureAlgorithm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelRevision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !role.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Self.isSHA256(rolePayloadSHA256)
            && !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && model.map({ $0.id == modelID && $0.revision == modelRevision }) ?? true
            && rolePayload.map({
                $0.sha256.caseInsensitiveCompare(rolePayloadSHA256) == .orderedSame
                    && $0.byteCount > 0
            }) ?? true
            && rolePayloadByteCount.map { count in
                count > 0 && (rolePayload.map { payload in payload.byteCount == count } ?? true)
            } ?? true
            && promotionEligibility.map({ $0[role] == promotionEligible }) ?? true
            && networkAccess.map { $0 == false } ?? true
            && externalTransfer.map { $0 == false } ?? true
            && signatureStatus.map { $0 != "unknown" } ?? true
    }

    /// Development HMAC and unsigned receipts are intentionally never
    /// release-admissible. A release receipt must carry the trainer's verified
    /// asymmetric-signature status; this contract does not re-run crypto.
    public var isReleaseEligible: Bool {
        isStructurallyValid
            && promotionEligible
            && signatureAlgorithm.lowercased() == "openssl-sha256-rsa-or-ecdsa"
            && signatureStatus == "verified_signed"
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isHexDigit }
    }

    private enum CodingKeys: String, CodingKey {
        case schema
        case manifestSHA256 = "manifest_sha256"
        case signatureAlgorithm = "signature_algorithm"
        case modelID = "model_id"
        case modelRevision = "model_revision"
        case promotionEligible = "promotion_eligible"
        case role
        case rolePayloadSHA256 = "role_payload_sha256"
        case version
        case signatureStatus = "signature_status"
        case model
        case rolePayload = "role_payload"
        case rolePayloadByteCount = "role_payload_byte_count"
        case promotionEligibility = "promotion_eligibility"
        case networkAccess = "network_access"
        case externalTransfer = "external_transfer"
    }
}

public nonisolated enum SubtitleLearningArtifactImportError: Error, Equatable, Sendable {
    case invalidEnvelope
    case invalidDescriptor
    case payloadMismatch
    case missingTrustReceipt
    case invalidTrustReceipt
    case developmentSignatureNotAdmissible
    case promotionNotEligible
    case roleMismatch
}

/// The trainer's descriptor + base64 envelope, with optional trust for
/// backwards compatibility. Callers admitting a release must pass
/// `requireReleaseTrust: true`.
public nonisolated struct SubtitleLearningArtifactImportEnvelope: Codable, Equatable, Sendable {
    public let descriptor: SubtitleLearningArtifactDescriptor
    public let payloadBase64: String
    public let trustReceipt: SubtitleLearningArtifactTrustReceipt?

    public init(
        descriptor: SubtitleLearningArtifactDescriptor,
        payload: Data,
        trustReceipt: SubtitleLearningArtifactTrustReceipt? = nil
    ) {
        self.descriptor = descriptor
        self.payloadBase64 = payload.base64EncodedString()
        self.trustReceipt = trustReceipt
    }

    public init(
        descriptor: SubtitleLearningArtifactDescriptor,
        payloadBase64: String,
        trustReceipt: SubtitleLearningArtifactTrustReceipt? = nil
    ) {
        self.descriptor = descriptor
        self.payloadBase64 = payloadBase64
        self.trustReceipt = trustReceipt
    }

    public var payload: Data? {
        Data(base64Encoded: payloadBase64)
    }

    public static func decode(data: Data) throws -> Self {
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch {
            throw SubtitleLearningArtifactImportError.invalidEnvelope
        }
    }

    public func validate(requireReleaseTrust: Bool = true) throws -> Data {
        guard descriptor.isStructurallyValid else {
            throw SubtitleLearningArtifactImportError.invalidDescriptor
        }
        guard let payload,
              Int64(payload.count) == descriptor.byteCount,
              SHA256.hash(data: payload).hexString == descriptor.sha256 else {
            throw SubtitleLearningArtifactImportError.payloadMismatch
        }
        guard let trustReceipt else {
            if requireReleaseTrust { throw SubtitleLearningArtifactImportError.missingTrustReceipt }
            return payload
        }
        guard trustReceipt.isStructurallyValid,
              trustReceipt.rolePayloadSHA256.caseInsensitiveCompare(descriptor.sha256) == .orderedSame,
              trustReceipt.rolePayloadByteCount.map({ $0 == descriptor.byteCount }) ?? true,
              trustReceipt.roleMatches(descriptor.kind) else {
            throw SubtitleLearningArtifactImportError.invalidTrustReceipt
        }
        guard trustReceipt.promotionEligible else {
            throw SubtitleLearningArtifactImportError.promotionNotEligible
        }
        if requireReleaseTrust && !trustReceipt.isReleaseEligible {
            throw SubtitleLearningArtifactImportError.developmentSignatureNotAdmissible
        }
        return payload
    }

    private enum CodingKeys: String, CodingKey {
        case descriptor
        case payloadBase64
        case trustReceipt
        case trust
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        descriptor = try container.decode(SubtitleLearningArtifactDescriptor.self, forKey: .descriptor)
        payloadBase64 = try container.decode(String.self, forKey: .payloadBase64)
        trustReceipt = try container.decodeIfPresent(
            SubtitleLearningArtifactTrustReceipt.self,
            forKey: .trustReceipt
        ) ?? container.decodeIfPresent(
            SubtitleLearningArtifactTrustReceipt.self,
            forKey: .trust
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(descriptor, forKey: .descriptor)
        try container.encode(payloadBase64, forKey: .payloadBase64)
        try container.encodeIfPresent(trustReceipt, forKey: .trustReceipt)
    }
}

extension SubtitleLearningArtifactTrustReceipt {
    func roleMatches(_ kind: SubtitleLearningArtifactKind) -> Bool {
        let normalized = role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch kind {
        case .packagingPolicy: return normalized == "style_policy" || normalized == "packaging_policy"
        case .boundaryTimingModel: return normalized == "boundary_timing" || normalized == "boundary_timing_model"
        case .llmAdapter: return normalized == "llm_adapter"
        case .correctionPolicy: return normalized == "correction_policy"
        case .dataset: return normalized == "dataset"
        }
    }
}

private extension SHA256.Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
