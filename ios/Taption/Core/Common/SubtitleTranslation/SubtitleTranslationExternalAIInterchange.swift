import Foundation
import TaptionFileSupportKit

/// The request document used for a user-driven external AI translation run.
/// Only source text and fields required to bind a response are exported.
nonisolated struct SubtitleTranslationExternalAIRequestEnvelope: Codable, Equatable, Sendable {
    static let schema = "taption.subtitle_translation.external_ai.request.v1"
    static let schemaVersion = 1

    let schema: String
    let schemaVersion: Int
    let requestID: String
    let generationID: String
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let outputStyle: SubtitleTranslationOutputStyle
    let cues: [SubtitleTranslationExternalAIRequestCue]
    let instruction: String

    init(request: SubtitleTranslationRequest, instruction: String) throws {
        try SubtitleTranslationExternalAIInterchange.validateRequest(request)
        guard instruction == SubtitleTranslationExternalAIInterchange.instruction(for: request) else {
            throw SubtitleTranslationExternalAIInterchangeError.invalidInstruction
        }
        guard instruction.count <= SubtitleTranslationExternalAIInterchange.maximumInstructionLength else {
            throw SubtitleTranslationExternalAIInterchangeError.payloadTooLarge
        }
        self.schema = Self.schema
        self.schemaVersion = Self.schemaVersion
        self.requestID = request.requestID
        self.generationID = request.generationID
        self.sourceRevision = request.sourceRevision
        self.sourceLanguage = request.sourceLanguage
        self.targetLanguageTag = request.targetLanguageTag
        self.providerID = request.providerID
        self.outputStyle = request.outputStyle
        self.cues = request.sourceSegments.map { SubtitleTranslationExternalAIRequestCue(cueID: $0.id, sourceText: $0.text) }
        self.instruction = instruction
    }

    init(request: SubtitleTranslationRequest) throws {
        try self.init(request: request, instruction: SubtitleTranslationExternalAIInterchange.instruction(for: request))
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, schemaVersion, requestID, generationID, sourceRevision, sourceLanguage
        case targetLanguageTag, providerID, outputStyle, cues, instruction
    }

    init(from decoder: Decoder) throws {
        try SubtitleTranslationExternalAICoding.validateKeys(decoder, allowed: CodingKeys.allCases)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = try container.decode(String.self, forKey: .schema)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        requestID = try container.decode(String.self, forKey: .requestID)
        generationID = try container.decode(String.self, forKey: .generationID)
        sourceRevision = try container.decode(Int.self, forKey: .sourceRevision)
        sourceLanguage = try container.decode(SubtitleSourceLanguageProvenance.self, forKey: .sourceLanguage)
        targetLanguageTag = try container.decode(String.self, forKey: .targetLanguageTag)
        providerID = try container.decode(SubtitleTranslationProviderID.self, forKey: .providerID)
        outputStyle = try container.decode(SubtitleTranslationOutputStyle.self, forKey: .outputStyle)
        cues = try container.decode([SubtitleTranslationExternalAIRequestCue].self, forKey: .cues)
        instruction = try container.decode(String.self, forKey: .instruction)
        try SubtitleTranslationExternalAICoding.validateNestedSourceLanguage(decoder, key: CodingKeys.sourceLanguage.stringValue)
    }
}

nonisolated struct SubtitleTranslationExternalAIRequestCue: Codable, Equatable, Sendable {
    let cueID: UUID
    let sourceText: String
    init(cueID: UUID, sourceText: String) { self.cueID = cueID; self.sourceText = sourceText }

    private enum CodingKeys: String, CodingKey, CaseIterable { case cueID, sourceText }
    init(from decoder: Decoder) throws {
        try SubtitleTranslationExternalAICoding.validateKeys(decoder, allowed: CodingKeys.allCases)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cueID = try c.decode(UUID.self, forKey: .cueID)
        sourceText = try c.decode(String.self, forKey: .sourceText)
    }
}

/// The strict result envelope ChatGPT must return for a manual interchange.
nonisolated struct SubtitleTranslationExternalAIResultEnvelope: Codable, Equatable, Sendable {
    static let schema = "taption.subtitle_translation.external_ai.result.v1"
    static let schemaVersion = 1

    let schema: String
    let schemaVersion: Int
    let requestID: String
    let generationID: String
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let outputStyle: SubtitleTranslationOutputStyle
    let cues: [SubtitleTranslationExternalAIResultCue]

    init(request: SubtitleTranslationRequest, cues: [SubtitleTranslationExternalAIResultCue]) throws {
        try SubtitleTranslationExternalAIInterchange.validateRequest(request)
        schema = Self.schema; schemaVersion = Self.schemaVersion
        requestID = request.requestID; generationID = request.generationID
        sourceRevision = request.sourceRevision; sourceLanguage = request.sourceLanguage
        targetLanguageTag = request.targetLanguageTag; providerID = request.providerID
        outputStyle = request.outputStyle; self.cues = cues
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, schemaVersion, requestID, generationID, sourceRevision, sourceLanguage
        case targetLanguageTag, providerID, outputStyle, cues
    }
    init(from decoder: Decoder) throws {
        try SubtitleTranslationExternalAICoding.validateKeys(decoder, allowed: CodingKeys.allCases)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decode(String.self, forKey: .schema)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        requestID = try c.decode(String.self, forKey: .requestID)
        generationID = try c.decode(String.self, forKey: .generationID)
        sourceRevision = try c.decode(Int.self, forKey: .sourceRevision)
        sourceLanguage = try c.decode(SubtitleSourceLanguageProvenance.self, forKey: .sourceLanguage)
        targetLanguageTag = try c.decode(String.self, forKey: .targetLanguageTag)
        providerID = try c.decode(SubtitleTranslationProviderID.self, forKey: .providerID)
        outputStyle = try c.decode(SubtitleTranslationOutputStyle.self, forKey: .outputStyle)
        cues = try c.decode([SubtitleTranslationExternalAIResultCue].self, forKey: .cues)
        try SubtitleTranslationExternalAICoding.validateNestedSourceLanguage(decoder, key: CodingKeys.sourceLanguage.stringValue)
    }
}

nonisolated struct SubtitleTranslationExternalAIResultCue: Codable, Equatable, Sendable {
    let cueID: UUID
    let sourceText: String
    let translatedText: String
    init(cueID: UUID, sourceText: String, translatedText: String) {
        self.cueID = cueID; self.sourceText = sourceText; self.translatedText = translatedText
    }
    private enum CodingKeys: String, CodingKey, CaseIterable { case cueID, sourceText, translatedText }
    init(from decoder: Decoder) throws {
        try SubtitleTranslationExternalAICoding.validateKeys(decoder, allowed: CodingKeys.allCases)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cueID = try c.decode(UUID.self, forKey: .cueID)
        sourceText = try c.decode(String.self, forKey: .sourceText)
        translatedText = try c.decode(String.self, forKey: .translatedText)
    }
}

nonisolated enum SubtitleTranslationExternalAIInterchangeError: Error, Equatable, Sendable {
    case invalidSchema, unsupportedSchemaVersion, invalidJSON, payloadTooLarge
    case unknownField(String), invalidInstruction, invalidRequest, tooManyCues, cueTextTooLong, translatedTextTooLong
    case duplicateCueID, cueOrderMismatch, sourceTextMismatch, requestMetadataMismatch, emptyTranslatedText
    case proposalValidation(SubtitleTranslationProposalValidationError)
}

/// Manual external-AI request/response interchange. No transport, clipboard,
/// credentials or document mutation are performed here.
nonisolated enum SubtitleTranslationExternalAIInterchange {
    static let maximumPayloadByteCount = 512 * 1_024
    static let maximumCueCount = 500
    static let maximumSourceTextLength = 20_000
    static let maximumTranslatedTextLength = 20_000
    static let maximumInstructionLength = 4_096

    static func makeRequestEnvelope(for request: SubtitleTranslationRequest) throws -> SubtitleTranslationExternalAIRequestEnvelope {
        try SubtitleTranslationExternalAIRequestEnvelope(request: request)
    }

    static func exportRequest(for request: SubtitleTranslationRequest) throws -> Data {
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        let data: Data
        do { data = try encoder.encode(try makeRequestEnvelope(for: request)) }
        catch let error as SubtitleTranslationExternalAIInterchangeError { throw error }
        catch { throw SubtitleTranslationExternalAIInterchangeError.invalidJSON }
        guard data.count <= maximumPayloadByteCount else { throw SubtitleTranslationExternalAIInterchangeError.payloadTooLarge }
        return data
    }

    static func exportRequestText(for request: SubtitleTranslationRequest) throws -> String {
        guard let text = String(data: try exportRequest(for: request), encoding: .utf8) else { throw SubtitleTranslationExternalAIInterchangeError.invalidJSON }
        return text
    }

    static func instruction(for request: SubtitleTranslationRequest) -> String {
        "Translate every subtitle cue from \(request.sourceLanguage.languageTag) to \(request.targetLanguageTag). Return exactly one JSON object and no markdown, commentary, timing, speaker, avatar, style, or project metadata. Preserve cue order. For every cue, copy cueID and sourceText exactly and put only the translation in translatedText. Do not add, remove, split, merge, or reorder cues. Keep translatedText non-empty. Use this response schema: {\"schema\":\"\(SubtitleTranslationExternalAIResultEnvelope.schema)\",\"schemaVersion\":1,\"requestID\":\"\(request.requestID)\",\"generationID\":\"\(request.generationID)\",\"sourceRevision\":\(request.sourceRevision),\"sourceLanguage\":{\"languageTag\":\"\(request.sourceLanguage.languageTag)\",\"origin\":\"\(request.sourceLanguage.origin.rawValue)\"},\"targetLanguageTag\":\"\(request.targetLanguageTag)\",\"providerID\":\"\(request.providerID.rawValue)\",\"outputStyle\":\"\(request.outputStyle.rawValue)\",\"cues\":[{\"cueID\":\"UUID\",\"sourceText\":\"exact source text\",\"translatedText\":\"translation\"}]}. Return valid UTF-8 JSON only."
    }

    static func importProposal(_ data: Data, for request: SubtitleTranslationRequest) throws -> SubtitleTranslationProposal {
        guard data.count <= maximumPayloadByteCount else { throw SubtitleTranslationExternalAIInterchangeError.payloadTooLarge }
        let envelope: SubtitleTranslationExternalAIResultEnvelope
        do { envelope = try JSONDecoder().decode(SubtitleTranslationExternalAIResultEnvelope.self, from: data) }
        catch let error as SubtitleTranslationExternalAIInterchangeError { throw error }
        catch { throw SubtitleTranslationExternalAIInterchangeError.invalidJSON }
        return try makeProposal(from: envelope, for: request)
    }

    static func importProposal(_ text: String, for request: SubtitleTranslationRequest) throws -> SubtitleTranslationProposal {
        guard let data = text.data(using: .utf8) else { throw SubtitleTranslationExternalAIInterchangeError.invalidJSON }
        return try importProposal(data, for: request)
    }

    static func importProposal(_ data: Data, for request: SubtitleTranslationRequest, currentSourceSegments: [SubtitleSegment], currentSourceRevision: Int) throws -> SubtitleTranslationProposal {
        let proposal = try importProposal(data, for: request)
        do { try SubtitleTranslationProposalValidator.validate(request: request, proposal: proposal, currentSourceSegments: currentSourceSegments, currentSourceRevision: currentSourceRevision) }
        catch let error as SubtitleTranslationProposalValidationError { throw SubtitleTranslationExternalAIInterchangeError.proposalValidation(error) }
        catch { throw SubtitleTranslationExternalAIInterchangeError.invalidRequest }
        return proposal
    }

    static func makeProposal(from envelope: SubtitleTranslationExternalAIResultEnvelope, for request: SubtitleTranslationRequest) throws -> SubtitleTranslationProposal {
        guard envelope.schema == SubtitleTranslationExternalAIResultEnvelope.schema else { throw SubtitleTranslationExternalAIInterchangeError.invalidSchema }
        guard envelope.schemaVersion == SubtitleTranslationExternalAIResultEnvelope.schemaVersion else { throw SubtitleTranslationExternalAIInterchangeError.unsupportedSchemaVersion }
        try validateRequest(request)
        guard envelope.requestID == request.requestID, envelope.generationID == request.generationID, envelope.sourceRevision == request.sourceRevision, envelope.sourceLanguage == request.sourceLanguage, envelope.targetLanguageTag.caseInsensitiveCompare(request.targetLanguageTag) == .orderedSame, envelope.providerID == request.providerID, envelope.outputStyle == request.outputStyle else { throw SubtitleTranslationExternalAIInterchangeError.requestMetadataMismatch }
        guard envelope.cues.count == request.sourceSegments.count else { throw SubtitleTranslationExternalAIInterchangeError.cueOrderMismatch }
        if envelope.cues.contains(where: { $0.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { throw SubtitleTranslationExternalAIInterchangeError.emptyTranslatedText }
        if envelope.cues.contains(where: { $0.sourceText.count > maximumSourceTextLength }) { throw SubtitleTranslationExternalAIInterchangeError.cueTextTooLong }
        if envelope.cues.contains(where: { $0.translatedText.count > maximumTranslatedTextLength }) { throw SubtitleTranslationExternalAIInterchangeError.translatedTextTooLong }
        guard Set(envelope.cues.map(\.cueID)).count == envelope.cues.count else { throw SubtitleTranslationExternalAIInterchangeError.duplicateCueID }
        guard envelope.cues.map(\.cueID) == request.sourceSegments.map(\.id) else { throw SubtitleTranslationExternalAIInterchangeError.cueOrderMismatch }
        for (source, response) in zip(request.sourceSegments, envelope.cues) { guard source.text == response.sourceText else { throw SubtitleTranslationExternalAIInterchangeError.sourceTextMismatch } }
        let proposal = SubtitleTranslationProposal(requestID: envelope.requestID, generationID: envelope.generationID, sourceRevision: envelope.sourceRevision, sourceLanguage: envelope.sourceLanguage, targetLanguageTag: envelope.targetLanguageTag, providerID: envelope.providerID, outputStyle: envelope.outputStyle, sourceSegments: request.sourceSegments, cues: envelope.cues.map { SubtitleTranslationProposalCue(cueID: $0.cueID, translatedText: $0.translatedText) })
        do { try SubtitleTranslationProposalValidator.validate(request: request, proposal: proposal) }
        catch let error as SubtitleTranslationProposalValidationError { throw SubtitleTranslationExternalAIInterchangeError.proposalValidation(error) }
        catch { throw SubtitleTranslationExternalAIInterchangeError.invalidRequest }
        return proposal
    }

    fileprivate static func validateRequest(_ request: SubtitleTranslationRequest) throws {
        guard !request.requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !request.generationID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !request.sourceLanguage.languageTag.isEmpty, !request.targetLanguageTag.isEmpty, !request.sourceSegments.isEmpty, request.sourceSegments.count <= maximumCueCount, Set(request.sourceSegments.map(\.id)).count == request.sourceSegments.count, request.sourceSegments.allSatisfy({ !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.text.count <= maximumSourceTextLength }) else {
            if request.sourceSegments.count > maximumCueCount { throw SubtitleTranslationExternalAIInterchangeError.tooManyCues }
            if request.sourceSegments.contains(where: { $0.text.count > maximumSourceTextLength }) { throw SubtitleTranslationExternalAIInterchangeError.cueTextTooLong }
            throw SubtitleTranslationExternalAIInterchangeError.invalidRequest
        }
    }
}

private enum SubtitleTranslationExternalAICoding {
    static func validateKeys<K: CodingKey>(_ decoder: Decoder, allowed: [K]) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let allowedNames = Set(allowed.map(\.stringValue))
        for key in container.allKeys where !allowedNames.contains(key.stringValue) { throw SubtitleTranslationExternalAIInterchangeError.unknownField(key.stringValue) }
    }

    static func validateNestedSourceLanguage(_ decoder: Decoder, key: String) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let nested = try container.superDecoder(forKey: AnyCodingKey(stringValue: key))
        try validateKeys(nested, allowed: [AnyCodingKey(stringValue: "languageTag"), AnyCodingKey(stringValue: "origin")])
    }
}

private struct AnyCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?
    init(stringValue: String) { self.stringValue = stringValue; intValue = nil }
    init?(intValue: Int) { stringValue = String(intValue); self.intValue = intValue }
}

typealias SubtitleTranslationManualRequestEnvelope = SubtitleTranslationExternalAIRequestEnvelope
typealias SubtitleTranslationManualResultEnvelope = SubtitleTranslationExternalAIResultEnvelope
typealias SubtitleTranslationManualInterchange = SubtitleTranslationExternalAIInterchange
