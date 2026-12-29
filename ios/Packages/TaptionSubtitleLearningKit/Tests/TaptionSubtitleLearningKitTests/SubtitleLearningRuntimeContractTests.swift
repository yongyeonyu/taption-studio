import CryptoKit
import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitleLearningRuntimeContractTests {
    @Test func omittedFieldsMustNotTurnAnUnchangedCueIntoAnEdit() throws {
        let cue = SubtitleLearningCueSnapshot(cueID: "a", text: "원문", startFrame: 0, endFrame: 10)
        let snapshot = SubtitleLearningCanonicalCueSnapshot(generation: 1, sourceRevision: 2, cues: [cue])
        func validate(_ change: SubtitleLearningCueChange, kind: SubtitleLearningProposalKind) throws {
            let proposal = SubtitleLearningProposal(
                generation: 1, sourceRevision: 2, language: "kor",
                kind: kind, sourceCues: [cue], cues: [change]
            )
            try SubtitleLearningProposalValidator.validate(proposal: proposal, against: snapshot)
        }

        #expect(throws: SubtitleLearningProposalValidationError.noOpProposal) {
            try validate(.init(cueID: "a", endFrame: 10), kind: .boundaryTiming)
        }
        #expect(throws: SubtitleLearningProposalValidationError.noOpProposal) {
            try validate(.init(cueID: "a", text: "원문"), kind: .llmAdapter)
        }
        try validate(.init(cueID: "a", endFrame: 11), kind: .boundaryTiming)
        try validate(.init(cueID: "a", text: "수정"), kind: .llmAdapter)
    }

    @Test func sparseChangesRespectSourceOrderAndUnchangedNeighbours() throws {
        let source = (0..<5).map {
            SubtitleLearningCueSnapshot(cueID: String($0), text: "a", startFrame: $0 * 10, endFrame: $0 * 10 + 8)
        }
        let snapshot = SubtitleLearningCanonicalCueSnapshot(generation: 2, sourceRevision: 1, cues: source)
        func validate(_ changes: [SubtitleLearningCueChange]) throws {
            let proposal = SubtitleLearningProposal(
                generation: 2, sourceRevision: 1, language: "kor",
                kind: .boundaryTiming, sourceCues: source, cues: changes
            )
            try SubtitleLearningProposalValidator.validate(proposal: proposal, against: snapshot)
        }
        let left = SubtitleLearningCueChange(cueID: "1", endFrame: 20)
        let right = SubtitleLearningCueChange(cueID: "3", startFrame: 28)
        try validate([left, right])
        #expect(throws: SubtitleLearningProposalValidationError.invalidFrameRange) {
            try validate([left, .init(cueID: "3", startFrame: 27)])
        }
        #expect(throws: SubtitleLearningProposalValidationError.cueOrderMismatch) { try validate([right, left]) }
        #expect(throws: SubtitleLearningProposalValidationError.duplicateCueID) { try validate([left, left]) }
        #expect(throws: SubtitleLearningProposalValidationError.unknownCueID) {
            try validate([right, left, .init(cueID: "missing", endFrame: 50)])
        }
    }

    private func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func model(
        promotionEligible: Bool = true,
        intercept: Double = 0.5
    ) -> SubtitleLearningBoundaryTimingModel {
        SubtitleLearningBoundaryTimingModel(
            language: "kor",
            version: "1.0.0",
            featureNames: ["gap", "signal"],
            normalization: .init(mean: [0, 0], scale: [1, 1]),
            weights: [intercept, 0, 0],
            sourceMediaIDs: ["source-a"],
            training: .init(sampleCount: 10, split: "source_media_disjoint", ridge: 0.000001),
            validation: .init(
                sampleCount: 3,
                maeRatio: 0.1,
                baselineMAERatio: 0.2,
                maeFrames: 1,
                promotionEligible: promotionEligible
            )
        )
    }

    private func zipStored(_ entries: [(String, Data)]) -> Data {
        var output = Data()
        var central: [(name: Data, crc: UInt32, size: Int, offset: Int)] = []
        for (name, payload) in entries {
            let nameData = Data(name.utf8)
            let offset = output.count
            let crc = crc32(payload)
            output.append(contentsOf: [0x50, 0x4b, 0x03, 0x04])
            append16(20, to: &output); append16(0, to: &output); append16(0, to: &output)
            append16(0, to: &output); append16(0, to: &output); append32(crc, to: &output)
            append32(UInt32(payload.count), to: &output); append32(UInt32(payload.count), to: &output)
            append16(nameData.count, to: &output); append16(0, to: &output)
            output.append(nameData); output.append(payload)
            central.append((nameData, crc, payload.count, offset))
        }
        let centralOffset = output.count
        for item in central {
            output.append(contentsOf: [0x50, 0x4b, 0x01, 0x02])
            append16(20, to: &output); append16(20, to: &output); append16(0, to: &output)
            append16(0, to: &output); append16(0, to: &output); append16(0, to: &output)
            append32(item.crc, to: &output); append32(UInt32(item.size), to: &output)
            append32(UInt32(item.size), to: &output); append16(item.name.count, to: &output)
            append16(0, to: &output); append16(0, to: &output); append16(0, to: &output)
            append16(0, to: &output); append32(0, to: &output); append32(UInt32(item.offset), to: &output)
            output.append(item.name)
        }
        output.append(contentsOf: [0x50, 0x4b, 0x05, 0x06])
        append16(0, to: &output); append16(0, to: &output); append16(central.count, to: &output)
        append16(central.count, to: &output); append32(UInt32(output.count - centralOffset - 12), to: &output)
        append32(UInt32(centralOffset), to: &output); append16(0, to: &output)
        return output
    }

    private func append16(_ value: Int, to data: inout Data) {
        data.append(UInt8(value & 0xff)); data.append(UInt8((value >> 8) & 0xff))
    }

    private func append32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xff)); data.append(UInt8((value >> 8) & 0xff))
        data.append(UInt8((value >> 16) & 0xff)); data.append(UInt8((value >> 24) & 0xff))
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffff_ffff
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xedb8_8320 : crc >> 1 }
        }
        return ~crc
    }

    @Test func boundaryModelDecodesAndClampsInsideIntegerFrameGap() throws {
        let decoded = try SubtitleLearningBoundaryTimingModel.decode(
            data: JSONEncoder().encode(model())
        )
        let result = try decoded.prediction(
            for: .init(
                leftEndFrame: 10,
                rightStartFrame: 20,
                sourceFPS: 30,
                features: ["gap": 2, "signal": 0]
            )
        )
        #expect(result.boundaryFrame == 15)
        #expect(result.predictedRatio == 0.5)
        #expect(!result.wasClamped)
    }

    @Test func boundaryModelRequiresExactFeatureSetAndPromotion() throws {
        #expect(throws: SubtitleLearningBoundaryTimingModelError.invalidInput) {
            try model().prediction(
                for: .init(
                    leftEndFrame: 10,
                    rightStartFrame: 20,
                    sourceFPS: 30,
                    features: ["gap": 2]
                )
            )
        }
        #expect(throws: SubtitleLearningBoundaryTimingModelError.notPromotionEligible) {
            try model(promotionEligible: false).prediction(
                for: .init(
                    leftEndFrame: 10,
                    rightStartFrame: 20,
                    sourceFPS: 30,
                    features: ["gap": 2, "signal": 0]
                )
            )
        }
    }

    @Test func boundaryRuntimeProducesStableIDProposalWithoutCanonicalMutation() throws {
        let source = [
            SubtitleLearningCueSnapshot(cueID: "left", text: "왼쪽", startFrame: 0, endFrame: 10),
            SubtitleLearningCueSnapshot(cueID: "right", text: "오른쪽", startFrame: 20, endFrame: 30)
        ]
        let proposal = try #require(
            SubtitleLearningBoundaryTimingProposalRuntime.propose(
                model: model(),
                generation: 1,
                sourceRevision: 4,
                language: "kor",
                sourceCues: source,
                boundaries: [
                    .init(
                        leftCueID: "left",
                        rightCueID: "right",
                        input: .init(
                            leftEndFrame: 10,
                            rightStartFrame: 20,
                            sourceFPS: 30,
                            features: ["gap": 2, "signal": 0]
                        )
                    )
                ]
            )
        )
        #expect(proposal.generation == 1)
        #expect(proposal.sourceRevision == 4)
        #expect(proposal.cues.map(\.cueID) == ["left", "right"])
        #expect(proposal.cues.allSatisfy { $0.text == nil && $0.confidence == nil })
        try SubtitleLearningProposalValidator.validate(
            proposal: proposal,
            against: .init(generation: 1, sourceRevision: 4, cues: source)
        )
    }

    @Test func boundaryRuntimeOmitsAnUnchangedEndpointAfterClamping() throws {
        let source = [
            SubtitleLearningCueSnapshot(cueID: "left", text: "왼쪽", startFrame: 0, endFrame: 10),
            SubtitleLearningCueSnapshot(cueID: "right", text: "오른쪽", startFrame: 20, endFrame: 30)
        ]
        let proposal = try #require(
            SubtitleLearningBoundaryTimingProposalRuntime.propose(
                model: model(intercept: 2),
                generation: 1,
                sourceRevision: 4,
                language: "kor",
                sourceCues: source,
                boundaries: [
                    .init(
                        leftCueID: "left",
                        rightCueID: "right",
                        input: .init(
                            leftEndFrame: 10,
                            rightStartFrame: 20,
                            sourceFPS: 30,
                            features: ["gap": 2, "signal": 0]
                        )
                    )
                ]
            )
        )
        #expect(proposal.cues.map(\.cueID) == ["left"])
        #expect(proposal.cues.first?.endFrame == 20)
    }

    @Test func proposalPermissionsRejectTextOrTimingMutationForWrongKind() {
        let source = [
            SubtitleLearningCueSnapshot(cueID: "cue", text: "원문", startFrame: 0, endFrame: 10)
        ]
        let snapshot = SubtitleLearningCanonicalCueSnapshot(generation: 1, sourceRevision: 2, cues: source)
        let textChange = SubtitleLearningProposal(
            generation: 1,
            sourceRevision: 2,
            language: "kor",
            kind: .boundaryTiming,
            sourceCues: source,
            cues: [.init(cueID: "cue", text: "변경")]
        )
        #expect(throws: SubtitleLearningProposalValidationError.canonicalTextMutation) {
            try SubtitleLearningProposalValidator.validate(proposal: textChange, against: snapshot)
        }
        let frameChange = SubtitleLearningProposal(
            generation: 1,
            sourceRevision: 2,
            language: "kor",
            kind: .llmAdapter,
            sourceCues: source,
            cues: [.init(cueID: "cue", startFrame: 1)]
        )
        #expect(throws: SubtitleLearningProposalValidationError.canonicalFrameMutation) {
            try SubtitleLearningProposalValidator.validate(proposal: frameChange, against: snapshot)
        }
    }

    @Test func trustReceiptRejectsDevelopmentUnsignedReleaseButValidatesPayload() throws {
        let payload = Data("boundary".utf8)
        let hash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let descriptor = SubtitleLearningArtifactDescriptor(
            datasetID: UUID(),
            language: "kor",
            kind: .boundaryTimingModel,
            sourceRevision: 3,
            byteCount: Int64(payload.count),
            sha256: hash,
            createdAtMillis: 1
        )
        let receipt = SubtitleLearningArtifactTrustReceipt(
            manifestSHA256: String(repeating: "a", count: 64),
            signatureAlgorithm: "none-dev-only",
            modelID: "qwen3-1.7b-4bit",
            modelRevision: "revision",
            promotionEligible: true,
            role: "boundary_timing",
            rolePayloadSHA256: hash,
            model: .init(id: "qwen3-1.7b-4bit", revision: "revision"),
            rolePayload: .init(sha256: hash, byteCount: Int64(payload.count)),
            rolePayloadByteCount: Int64(payload.count),
            promotionEligibility: ["boundary_timing": true],
            networkAccess: false,
            externalTransfer: false
        )
        let envelope = SubtitleLearningArtifactImportEnvelope(
            descriptor: descriptor,
            payload: payload,
            trustReceipt: receipt
        )
        #expect(try envelope.validate(requireReleaseTrust: false) == payload)
        #expect(throws: SubtitleLearningArtifactImportError.developmentSignatureNotAdmissible) {
            try envelope.validate(requireReleaseTrust: true)
        }
        let hmacReceipt = SubtitleLearningArtifactTrustReceipt(
            manifestSHA256: receipt.manifestSHA256,
            signatureAlgorithm: "hmac-sha256",
            modelID: receipt.modelID,
            modelRevision: receipt.modelRevision,
            promotionEligible: true,
            role: receipt.role,
            rolePayloadSHA256: receipt.rolePayloadSHA256,
            signatureStatus: "development_hmac",
            model: receipt.model,
            rolePayload: receipt.rolePayload,
            rolePayloadByteCount: receipt.rolePayloadByteCount,
            promotionEligibility: receipt.promotionEligibility,
            networkAccess: false,
            externalTransfer: false
        )
        #expect(hmacReceipt.isStructurallyValid)
        #expect(!hmacReceipt.isReleaseEligible)
    }

    @Test func llmAdapterPlanVerifiesStoredZipAndReturnsRuntimeDirectory() throws {
        let config = Data("{\"fine_tune_type\":\"lora\"}".utf8)
        let weights = Data("weights".utf8)
        let configHash = SHA256.hash(data: config).map { String(format: "%02x", $0) }.joined()
        let weightsHash = SHA256.hash(data: weights).map { String(format: "%02x", $0) }.joined()
        let descriptor = SubtitleLearningLLMAdapterDescriptor(
            language: "kor",
            baseModel: .init(
                id: "qwen3-1.7b-4bit",
                repository: "mlx-community/Qwen3-1.7B-4bit",
                upstreamRepository: "Qwen/Qwen3-1.7B",
                revision: "revision",
                modelLicense: "Apache-2.0"
            ),
            runtime: .init(name: "mlx", mlxSwiftVersion: "0.21", mlxSwiftLMVersion: "0.21"),
            training: .init(
                environment: "mac_local",
                networkAccess: false,
                sourceMediaIDs: ["source"],
                split: "source_media_disjoint",
                validation: .init(
                    status: "evaluated",
                    testSampleCount: 3,
                    testDatasetSHA256: String(repeating: "a", count: 64),
                    baseLoss: 1.5,
                    basePerplexity: 4.48,
                    adapterLoss: 1.25,
                    adapterPerplexity: 3.49,
                    promotionEligible: true
                )
            ),
            files: [
                .init(path: "adapter_config.json", size: Int64(config.count), sha256: configHash),
                .init(path: "adapters.safetensors", size: Int64(weights.count), sha256: weightsHash)
            ]
        )
        let descriptorData = try JSONEncoder().encode(descriptor)
        let payload = zipStored([
            ("llm_adapter_descriptor.json", descriptorData),
            ("llm_adapter/adapter_config.json", config),
            ("llm_adapter/adapters.safetensors", weights)
        ])
        let plan = try SubtitleLearningLLMAdapterExtractionPlan.make(from: payload)
        #expect(plan.descriptor == descriptor)
        #expect(plan.descriptor.isRuntimeEligible)
        #expect(plan.adapterRelativeDirectory == "llm_adapter")
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("adapter-\(UUID().uuidString)", isDirectory: true)
        let runtimeDirectory = try plan.materializeAdapter(payload, to: root)
        #expect(runtimeDirectory.lastPathComponent == "llm_adapter")
        #expect(FileManager.default.fileExists(
            atPath: runtimeDirectory.appendingPathComponent("adapter_config.json").path
        ))
        try? FileManager.default.removeItem(at: root)
    }

    @Test func llmAdapterRequiresHeldOutEvidenceBeforeRuntimeUse() {
        let descriptor = SubtitleLearningLLMAdapterDescriptor(
            language: "kor",
            baseModel: .init(
                id: "qwen3-1.7b-4bit",
                repository: "mlx-community/Qwen3-1.7B-4bit",
                upstreamRepository: "Qwen/Qwen3-1.7B",
                revision: "revision",
                modelLicense: "Apache-2.0"
            ),
            runtime: .init(name: "mlx", mlxSwiftVersion: "0.21", mlxSwiftLMVersion: "0.21"),
            training: .init(
                environment: "mac_local",
                networkAccess: false,
                sourceMediaIDs: ["source"],
                split: "source_media_disjoint",
                validation: .init(
                    status: "development_not_evaluated",
                    testSampleCount: 1,
                    testDatasetSHA256: String(repeating: "b", count: 64),
                    promotionEligible: false
                )
            ),
            files: [
                .init(path: "adapter_config.json", size: 1, sha256: String(repeating: "c", count: 64)),
                .init(path: "adapters.safetensors", size: 1, sha256: String(repeating: "d", count: 64))
            ]
        )
        #expect(descriptor.isStructurallyValid)
        #expect(!descriptor.isRuntimeEligible)
    }

    @Test func trainerTrustReceiptFixtureDecodesWithSharedSchema() throws {
        let fixture = """
        {
          "descriptor": {
            "schemaVersion": "taption.subtitle_learning_artifact.v1",
            "artifactID": "11111111-1111-4111-8111-111111111111",
            "datasetID": "22222222-2222-4222-8222-222222222222",
            "language": "kor",
            "kind": "boundary_timing_model",
            "sourceRevision": 3,
            "byteCount": 8,
            "sha256": "931534c0c145d0a99631a32025f23f88c67fc6b34a608a73d0410bc04cf7bdce",
            "createdAtMillis": 1
          },
          "payloadBase64": "Ym91bmRhcnk=",
          "trustReceipt": {
            "schema": "taption.subtitle_learning_manifest_trust_receipt.v1",
            "version": "1.0.0",
            "manifest_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            "signature_algorithm": "openssl-sha256-rsa-or-ecdsa",
            "signature_status": "verified_signed",
            "model_id": "qwen3-1.7b-4bit",
            "model_revision": "revision",
            "model": {"id": "qwen3-1.7b-4bit", "revision": "revision"},
            "role": "boundary_timing",
            "role_payload": {"sha256": "931534c0c145d0a99631a32025f23f88c67fc6b34a608a73d0410bc04cf7bdce", "byte_count": 8},
            "role_payload_sha256": "931534c0c145d0a99631a32025f23f88c67fc6b34a608a73d0410bc04cf7bdce",
            "role_payload_byte_count": 8,
            "promotion_eligibility": {"style_policy": false, "boundary_timing": true, "llm_adapter": false},
            "promotion_eligible": true,
            "network_access": false,
            "external_transfer": false
          }
        }
        """
        let envelope = try SubtitleLearningArtifactImportEnvelope.decode(data: Data(fixture.utf8))
        #expect(envelope.trustReceipt?.schema == SubtitleLearningArtifactTrustReceipt.schema)
        #expect(try envelope.validate(requireReleaseTrust: true) == Data("boundary".utf8))
    }

    @Test func adapterExtractionRejectsDuplicateSuffixCandidates() throws {
        let config = Data("{\"fine_tune_type\":\"lora\"}".utf8)
        let weights = Data("weights".utf8)
        let descriptor = SubtitleLearningLLMAdapterDescriptor(
            language: "kor",
            baseModel: .init(
                id: "qwen3-1.7b-4bit",
                repository: "mlx-community/Qwen3-1.7B-4bit",
                upstreamRepository: "Qwen/Qwen3-1.7B",
                revision: "revision",
                modelLicense: "Apache-2.0"
            ),
            runtime: .init(name: "mlx", mlxSwiftVersion: "0.21", mlxSwiftLMVersion: "0.21"),
            training: .init(
                environment: "mac_local",
                networkAccess: false,
                sourceMediaIDs: ["source"],
                split: "source_media_disjoint"
            ),
            files: [
                .init(
                    path: "adapter_config.json",
                    size: Int64(config.count),
                    sha256: sha256(config)
                ),
                .init(
                    path: "adapters.safetensors",
                    size: Int64(weights.count),
                    sha256: sha256(weights)
                )
            ]
        )
        let payload = zipStored([
            ("descriptor.json", try JSONEncoder().encode(descriptor)),
            ("first/adapter_config.json", config),
            ("second/adapter_config.json", config),
            ("first/adapters.safetensors", weights)
        ])
        #expect(throws: SubtitleLearningLLMAdapterExtractionError.missingRequiredFile("adapter_config.json")) {
            try SubtitleLearningLLMAdapterExtractionPlan.make(from: payload)
        }
    }

    @Test func adapterExtractionRejectsTraversalEntryBeforeMaterialization() throws {
        let payload = zipStored([
            ("../descriptor.json", Data("{}".utf8))
        ])
        #expect(throws: SubtitleLearningLLMAdapterExtractionError.unsafePath("central-directory")) {
            try SubtitleLearningLLMAdapterExtractionPlan.make(from: payload)
        }
    }
}
