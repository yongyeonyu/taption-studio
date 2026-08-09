import Foundation

nonisolated enum SpeakerAvatarPackKind: String, CaseIterable, Codable, Sendable {
    case talking
    case expression
}

nonisolated struct SpeakerAvatarTileSelection: Equatable, Codable, Sendable {
    static let validTileRange = 1...25

    let pack: SpeakerAvatarPackKind
    let tile: Int

    init(pack: SpeakerAvatarPackKind, tile: Int) {
        self.pack = pack
        self.tile = min(Self.validTileRange.upperBound, max(Self.validTileRange.lowerBound, tile))
    }
}

nonisolated struct SpeakerAvatarPackCapabilities: Equatable, Sendable {
    static let complete = SpeakerAvatarPackCapabilities(
        talkingTiles: Array(SpeakerAvatarTileSelection.validTileRange),
        expressionTiles: Array(SpeakerAvatarTileSelection.validTileRange)
    )
    static let representativeOnly = SpeakerAvatarPackCapabilities(
        talkingTiles: [1],
        expressionTiles: []
    )

    let talkingTiles: [Int]
    let expressionTiles: [Int]

    init(talkingTiles: [Int], expressionTiles: [Int]) {
        self.talkingTiles = Self.normalized(talkingTiles)
        self.expressionTiles = Self.normalized(expressionTiles)
    }

    var supportsAutomaticTalking: Bool {
        talkingTiles.count > 1
    }

    var hasExpressions: Bool {
        !expressionTiles.isEmpty
    }

    func tiles(for kind: SpeakerAvatarPackKind) -> [Int] {
        kind == .talking ? talkingTiles : expressionTiles
    }

    func contains(_ selection: SpeakerAvatarTileSelection) -> Bool {
        tiles(for: selection.pack).contains(selection.tile)
    }

    private static func normalized(_ tiles: [Int]) -> [Int] {
        Array(Set(tiles.filter(SpeakerAvatarTileSelection.validTileRange.contains))).sorted()
    }
}

nonisolated enum SpeakerAvatarPlaybackMode: String, CaseIterable, Codable, Sendable {
    case representative
    case automatic
    case manual
}

nonisolated enum SpeakerAvatarProjectShape: String, CaseIterable, Codable, Sendable {
    case circle
    case square

    var cropMode: SpeakerAvatarCropMode {
        self == .circle ? .circle : .original
    }

    init(cropMode: SpeakerAvatarCropMode) {
        self = cropMode == .circle ? .circle : .square
    }
}

nonisolated struct SpeakerAvatarCharacterReference: Equatable, Codable, Hashable, Sendable {
    static let tokenPrefix = "avatar-character:"

    let characterID: String
    let versionID: String
    let isImported: Bool

    init(characterID: String, versionID: String, isImported: Bool = false) {
        self.characterID = Self.normalizedIdentifier(characterID)
        self.versionID = Self.normalizedIdentifier(versionID)
        self.isImported = isImported
    }

    private enum CodingKeys: String, CodingKey {
        case characterID
        case versionID
        case isImported
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            characterID: try container.decode(String.self, forKey: .characterID),
            versionID: try container.decode(String.self, forKey: .versionID),
            isImported: try container.decodeIfPresent(Bool.self, forKey: .isImported) ?? false
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(characterID, forKey: .characterID)
        try container.encode(versionID, forKey: .versionID)
        try container.encode(isImported, forKey: .isImported)
    }

    var storageToken: String {
        Self.tokenPrefix
            + (isImported ? "imported:" : "built-in:")
            + characterID
            + ":"
            + versionID
    }

    static func parse(storageToken: String) -> SpeakerAvatarCharacterReference? {
        guard storageToken.hasPrefix(tokenPrefix) else { return nil }
        let payload = storageToken.dropFirst(tokenPrefix.count)
        let components = payload.split(separator: ":", omittingEmptySubsequences: false)
        guard components.count == 3,
              components[0] == "built-in" || components[0] == "imported",
              !components[1].isEmpty,
              !components[2].isEmpty else {
            return nil
        }
        return SpeakerAvatarCharacterReference(
            characterID: String(components[1]),
            versionID: String(components[2]),
            isImported: components[0] == "imported"
        )
    }

    private static func normalizedIdentifier(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let scalars = value.lowercased().unicodeScalars.filter { allowed.contains($0) }
        let result = String(scalars)
        return result.isEmpty ? "unknown" : String(result.prefix(96))
    }
}

nonisolated enum SpeakerAvatarFrameToken {
    static let prefix = "avatar-frame:"

    struct Value: Equatable, Sendable {
        let character: SpeakerAvatarCharacterReference
        let selection: SpeakerAvatarTileSelection
    }

    static func make(
        character: SpeakerAvatarCharacterReference,
        selection: SpeakerAvatarTileSelection
    ) -> String {
        prefix
            + (character.isImported ? "imported:" : "built-in:")
            + character.characterID
            + ":"
            + character.versionID
            + ":"
            + selection.pack.rawValue
            + ":"
            + String(selection.tile)
    }

    static func parse(_ token: String) -> Value? {
        guard token.hasPrefix(prefix) else { return nil }
        let payload = token.dropFirst(prefix.count)
        let components = payload.split(separator: ":", omittingEmptySubsequences: false)
        guard components.count == 5,
              components[0] == "built-in" || components[0] == "imported",
              let pack = SpeakerAvatarPackKind(rawValue: String(components[3])),
              let tile = Int(components[4]),
              SpeakerAvatarTileSelection.validTileRange.contains(tile) else {
            return nil
        }
        return Value(
            character: SpeakerAvatarCharacterReference(
                characterID: String(components[1]),
                versionID: String(components[2]),
                isImported: components[0] == "imported"
            ),
            selection: SpeakerAvatarTileSelection(pack: pack, tile: tile)
        )
    }
}

nonisolated enum SpeakerAvatarTransitionToken {
    static let prefix = "avatar-transition:"

    struct Value: Equatable, Sendable {
        let character: SpeakerAvatarCharacterReference
        let outgoing: SpeakerAvatarTileSelection
        let incoming: SpeakerAvatarTileSelection
        let progressStep: Int
    }

    static func make(
        character: SpeakerAvatarCharacterReference,
        outgoing: SpeakerAvatarTileSelection,
        incoming: SpeakerAvatarTileSelection,
        progress: Double
    ) -> String {
        let step = min(2, max(1, Int((progress * 2).rounded())))
        return prefix
            + (character.isImported ? "imported:" : "built-in:")
            + character.characterID + ":" + character.versionID + ":"
            + outgoing.pack.rawValue + ":" + String(outgoing.tile) + ":"
            + incoming.pack.rawValue + ":" + String(incoming.tile) + ":"
            + String(step)
    }

    static func parse(_ token: String) -> Value? {
        guard token.hasPrefix(prefix) else { return nil }
        let components = token.dropFirst(prefix.count).split(
            separator: ":",
            omittingEmptySubsequences: false
        )
        guard components.count == 8,
              components[0] == "built-in" || components[0] == "imported",
              let outgoingPack = SpeakerAvatarPackKind(rawValue: String(components[3])),
              let outgoingTile = Int(components[4]),
              let incomingPack = SpeakerAvatarPackKind(rawValue: String(components[5])),
              let incomingTile = Int(components[6]),
              let step = Int(components[7]),
              SpeakerAvatarTileSelection.validTileRange.contains(outgoingTile),
              SpeakerAvatarTileSelection.validTileRange.contains(incomingTile),
              (1...2).contains(step) else { return nil }
        return Value(
            character: SpeakerAvatarCharacterReference(
                characterID: String(components[1]),
                versionID: String(components[2]),
                isImported: components[0] == "imported"
            ),
            outgoing: SpeakerAvatarTileSelection(pack: outgoingPack, tile: outgoingTile),
            incoming: SpeakerAvatarTileSelection(pack: incomingPack, tile: incomingTile),
            progressStep: step
        )
    }
}

nonisolated struct SpeakerAvatarVoiceEnvelope: Equatable, Codable, Sendable {
    static let sampleRate = 12
    static let maximumStoredSampleCount = 120_000

    let samples: [UInt8]
    /// Exact source-frame VAD decisions for this subtitle. `nil` preserves
    /// compatibility with projects created before frame-aligned silence was
    /// stored; an empty/non-empty array is authoritative when present.
    let voiceActivityFrames: [UInt8]?
    /// Stored with the envelope so preview, reopen and export use the same
    /// energy fallback when an authoritative VAD result is unavailable.
    let silenceThreshold: UInt8?

    init(samples: [UInt8], voiceActivityFrames: [UInt8]? = nil) {
        let storedSamples = Array(samples.prefix(Self.maximumStoredSampleCount))
        self.samples = storedSamples
        self.voiceActivityFrames = voiceActivityFrames.map {
            Array($0.prefix(Self.maximumStoredSampleCount)).map { $0 == 0 ? 0 : 255 }
        }
        self.silenceThreshold = Self.adaptiveSilenceThreshold(for: storedSamples)
    }

    func normalizedEnergy(atFrameOffset frameOffset: Int, fps: Double) -> Double? {
        guard !samples.isEmpty else { return nil }
        let index = energySampleIndex(atFrameOffset: frameOffset, fps: fps)
        return Double(samples[index]) / 255.0
    }

    /// `nil` means no audio evidence exists and subtitle timing remains the
    /// fallback. A Boolean is O(1) and source-frame aligned.
    func isVoiceActive(atFrameOffset frameOffset: Int, fps: Double) -> Bool? {
        if let voiceActivityFrames, !voiceActivityFrames.isEmpty {
            let index = min(
                voiceActivityFrames.count - 1,
                max(0, frameOffset)
            )
            return voiceActivityFrames[index] != 0
        }
        guard !samples.isEmpty else { return nil }
        let index = energySampleIndex(atFrameOffset: frameOffset, fps: fps)
        return samples[index] > resolvedSilenceThreshold
    }

    /// Used only to calculate speaking cadence. Exact VAD frames win; energy
    /// samples are the deterministic fallback for older or not-yet-analyzed
    /// media.
    var activeSpeechRatio: Double? {
        if let voiceActivityFrames, !voiceActivityFrames.isEmpty {
            let activeCount = voiceActivityFrames.reduce(into: 0) { count, value in
                if value != 0 { count += 1 }
            }
            return Double(activeCount) / Double(voiceActivityFrames.count)
        }
        guard !samples.isEmpty else { return nil }
        let activeCount = samples.reduce(into: 0) { count, value in
            if value > resolvedSilenceThreshold { count += 1 }
        }
        return Double(activeCount) / Double(samples.count)
    }

    var meanEnergy: Double {
        guard !samples.isEmpty else { return 0 }
        return samples.reduce(0.0) { $0 + Double($1) } / (Double(samples.count) * 255.0)
    }

    var peakEnergy: Double {
        Double(samples.max() ?? 0) / 255.0
    }

    var variation: Double {
        guard samples.count > 1 else { return 0 }
        let total = zip(samples, samples.dropFirst()).reduce(0.0) { partial, pair in
            partial + abs(Double(pair.1) - Double(pair.0)) / 255.0
        }
        return total / Double(samples.count - 1)
    }

    private var resolvedSilenceThreshold: UInt8 {
        silenceThreshold ?? Self.adaptiveSilenceThreshold(for: samples)
    }

    private func energySampleIndex(atFrameOffset frameOffset: Int, fps: Double) -> Int {
        let safeFPS = FrameTimeQuantizer.normalizeFPS(fps)
        return min(
            samples.count - 1,
            max(
                0,
                Int(
                    (
                        Double(max(0, frameOffset))
                            * Double(Self.sampleRate)
                            / safeFPS
                    ).rounded(.down)
                )
            )
        )
    }

    private static func adaptiveSilenceThreshold(for samples: [UInt8]) -> UInt8 {
        guard !samples.isEmpty else { return 8 }
        let sorted = samples.sorted()
        let noiseIndex = min(
            sorted.count - 1,
            Int((Double(sorted.count - 1) * 0.2).rounded(.down))
        )
        let noiseFloor = Int(sorted[noiseIndex])
        let peak = Int(sorted.last ?? 0)
        if peak <= 8 { return 8 }
        let dynamicRange = peak - noiseFloor
        if dynamicRange < 12 {
            return UInt8(min(254, max(8, Int((Double(peak) * 0.45).rounded()))))
        }
        return UInt8(
            min(
                254,
                max(8, noiseFloor + max(8, Int((Double(dynamicRange) * 0.18).rounded())))
            )
        )
    }
}

nonisolated struct SpeakerAvatarAIExpression: Equatable, Codable, Sendable {
    let selection: SpeakerAvatarTileSelection
    let confidence: Double
    let highlightStartFrameOffset: Int
    let highlightDurationFrames: Int
    let detectedLanguage: String?
    let analyzerVersion: String

    init(
        selection: SpeakerAvatarTileSelection,
        confidence: Double,
        highlightStartFrameOffset: Int,
        highlightDurationFrames: Int,
        detectedLanguage: String?,
        analyzerVersion: String
    ) {
        self.selection = SpeakerAvatarTileSelection(pack: .expression, tile: selection.tile)
        self.confidence = min(1, max(0, confidence.isFinite ? confidence : 0))
        self.highlightStartFrameOffset = max(0, highlightStartFrameOffset)
        self.highlightDurationFrames = max(1, highlightDurationFrames)
        self.detectedLanguage = detectedLanguage
        self.analyzerVersion = analyzerVersion
    }
}

nonisolated struct SpeakerAvatarCuePerformance: Equatable, Codable, Sendable {
    var modeOverride: SpeakerAvatarPlaybackMode?
    var manualSelection: SpeakerAvatarTileSelection?
    var aiExpression: SpeakerAvatarAIExpression?
    var animationSeed: UInt64
    var voiceEnvelope: SpeakerAvatarVoiceEnvelope?
    var analyzedTextFingerprint: UInt64?

    init(
        modeOverride: SpeakerAvatarPlaybackMode? = nil,
        manualSelection: SpeakerAvatarTileSelection? = nil,
        aiExpression: SpeakerAvatarAIExpression? = nil,
        animationSeed: UInt64,
        voiceEnvelope: SpeakerAvatarVoiceEnvelope? = nil,
        analyzedTextFingerprint: UInt64? = nil
    ) {
        self.modeOverride = modeOverride
        self.manualSelection = manualSelection
        self.aiExpression = aiExpression
        self.animationSeed = animationSeed
        self.voiceEnvelope = voiceEnvelope
        self.analyzedTextFingerprint = analyzedTextFingerprint
    }

    var normalized: SpeakerAvatarCuePerformance {
        var value = self
        if let manualSelection {
            value.manualSelection = SpeakerAvatarTileSelection(
                pack: manualSelection.pack,
                tile: manualSelection.tile
            )
            value.modeOverride = .manual
        } else if value.modeOverride == .manual {
            value.modeOverride = nil
        }
        return value
    }
}

nonisolated struct SpeakerAvatarSpeakerBehavior: Equatable, Codable, Sendable {
    var character: SpeakerAvatarCharacterReference?
    var mode: SpeakerAvatarPlaybackMode
    var defaultSelection: SpeakerAvatarTileSelection?
    var animationSeed: UInt64

    init(
        character: SpeakerAvatarCharacterReference? = nil,
        mode: SpeakerAvatarPlaybackMode = .representative,
        defaultSelection: SpeakerAvatarTileSelection? = nil,
        animationSeed: UInt64
    ) {
        self.character = character
        self.mode = mode
        self.defaultSelection = defaultSelection
        self.animationSeed = animationSeed
    }

    func normalized(slotIndex: Int) -> SpeakerAvatarSpeakerBehavior {
        var value = self
        if value.animationSeed == 0 {
            value.animationSeed = SpeakerAvatarStableHash.combine(
                0x54415054494F4E,
                UInt64(max(0, slotIndex) + 1)
            )
        }
        if value.mode == .manual, value.defaultSelection == nil {
            value.mode = .representative
        }
        return value
    }
}

nonisolated struct SpeakerAvatarProjectConfiguration: Equatable, Codable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var shape: SpeakerAvatarProjectShape
    var speakerBehaviors: [SpeakerAvatarSpeakerBehavior]

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        shape: SpeakerAvatarProjectShape = .circle,
        speakerBehaviors: [SpeakerAvatarSpeakerBehavior] = []
    ) {
        self.schemaVersion = schemaVersion
        self.shape = shape
        self.speakerBehaviors = speakerBehaviors
    }

    static let empty = SpeakerAvatarProjectConfiguration()

    var normalized: SpeakerAvatarProjectConfiguration {
        var behaviors = Array(speakerBehaviors.prefix(SpeakerPresentation.slots.count))
        while behaviors.count < SpeakerPresentation.slots.count {
            let slot = behaviors.count
            behaviors.append(
                SpeakerAvatarSpeakerBehavior(
                    animationSeed: SpeakerAvatarStableHash.combine(
                        0x54415054494F4E,
                        UInt64(slot + 1)
                    )
                )
            )
        }
        for index in behaviors.indices {
            behaviors[index] = behaviors[index].normalized(slotIndex: index)
        }
        return SpeakerAvatarProjectConfiguration(
            schemaVersion: Self.currentSchemaVersion,
            shape: shape,
            speakerBehaviors: behaviors
        )
    }

    func behavior(for slotIndex: Int) -> SpeakerAvatarSpeakerBehavior {
        let values = normalized.speakerBehaviors
        return values[min(values.count - 1, max(0, slotIndex))]
    }

    mutating func updateBehavior(
        for slotIndex: Int,
        _ transform: (inout SpeakerAvatarSpeakerBehavior) -> Void
    ) {
        self = normalized
        let index = min(speakerBehaviors.count - 1, max(0, slotIndex))
        transform(&speakerBehaviors[index])
        speakerBehaviors[index] = speakerBehaviors[index].normalized(slotIndex: index)
    }
}

nonisolated enum SpeakerAvatarExpressionCatalog {
    struct Descriptor: Equatable, Sendable {
        let tile: Int
        let semanticTag: String
        let automaticCore: Bool
    }

    static let descriptors: [Descriptor] = [
        Descriptor(tile: 1, semanticTag: "default_smile", automaticCore: true),
        Descriptor(tile: 2, semanticTag: "joy", automaticCore: true),
        Descriptor(tile: 3, semanticTag: "laughter", automaticCore: true),
        Descriptor(tile: 4, semanticTag: "affection", automaticCore: true),
        Descriptor(tile: 5, semanticTag: "encouragement", automaticCore: true),
        Descriptor(tile: 6, semanticTag: "agreement", automaticCore: true),
        Descriptor(tile: 7, semanticTag: "thinking", automaticCore: true),
        Descriptor(tile: 8, semanticTag: "surprise", automaticCore: true),
        Descriptor(tile: 9, semanticTag: "sadness", automaticCore: true),
        Descriptor(tile: 10, semanticTag: "anger", automaticCore: true),
        Descriptor(tile: 11, semanticTag: "curiosity", automaticCore: false),
        Descriptor(tile: 12, semanticTag: "confusion", automaticCore: false),
        Descriptor(tile: 13, semanticTag: "embarrassment", automaticCore: false),
        Descriptor(tile: 14, semanticTag: "worry", automaticCore: false),
        Descriptor(tile: 15, semanticTag: "crying", automaticCore: false),
        Descriptor(tile: 16, semanticTag: "apology", automaticCore: false),
        Descriptor(tile: 17, semanticTag: "sleepy", automaticCore: false),
        Descriptor(tile: 18, semanticTag: "bored", automaticCore: false),
        Descriptor(tile: 19, semanticTag: "frustrated", automaticCore: false),
        Descriptor(tile: 20, semanticTag: "celebration", automaticCore: false),
        Descriptor(tile: 21, semanticTag: "heart_gesture", automaticCore: false),
        Descriptor(tile: 22, semanticTag: "satisfied", automaticCore: false),
        Descriptor(tile: 23, semanticTag: "hungry", automaticCore: false),
        Descriptor(tile: 24, semanticTag: "hot", automaticCore: false),
        Descriptor(tile: 25, semanticTag: "cold", automaticCore: false)
    ]

    static func descriptor(for tile: Int) -> Descriptor? {
        descriptors.first { $0.tile == tile }
    }
}

nonisolated enum SpeakerAvatarStableHash {
    static func text(_ value: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }

    static func combine(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        mix(lhs ^ (rhs &+ 0x9E3779B97F4A7C15))
    }

    static func mix(_ value: UInt64) -> UInt64 {
        var mixed = value
        mixed ^= mixed >> 30
        mixed &*= 0xBF58476D1CE4E5B9
        mixed ^= mixed >> 27
        mixed &*= 0x94D049BB133111EB
        mixed ^= mixed >> 31
        return mixed
    }
}

nonisolated struct SpeakerAvatarResolvedPresentation: Equatable, Sendable {
    let character: SpeakerAvatarCharacterReference
    let selection: SpeakerAvatarTileSelection
    let outgoingSelection: SpeakerAvatarTileSelection?
    let transitionProgress: Double

    var token: String {
        if let outgoingSelection {
            return SpeakerAvatarTransitionToken.make(
                character: character,
                outgoing: outgoingSelection,
                incoming: selection,
                progress: transitionProgress
            )
        }
        return SpeakerAvatarFrameToken.make(character: character, selection: selection)
    }

    var outgoingToken: String? {
        outgoingSelection.map {
            SpeakerAvatarFrameToken.make(character: character, selection: $0)
        }
    }

    var renderKey: String {
        token
    }
}

nonisolated enum SpeakerAvatarFrameResolver {
    static let transitionFrameCount = 2
    static let shortCueThreshold: TimeInterval = 0.5

    static func presentation(
        segment: SubtitleSegment,
        lineIndex: Int,
        settings: SubtitleStyleSettings,
        projectFrame: Int,
        fps: Double
    ) -> SpeakerAvatarResolvedPresentation? {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(for: segment.text)
        let lineCount = max(1, displayLines.count)
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: lineCount)
        guard assignments.indices.contains(lineIndex),
              let slotIndex = SubtitleStyleSettings.slotIndex(forSpeakerID: assignments[lineIndex]) else {
            return nil
        }
        let configuration = settings.speakerAvatarProjectConfiguration.normalized
        let behavior = configuration.behavior(for: slotIndex)
        guard let character = behavior.character else { return nil }
        let capabilities = SpeakerAvatarPackCapabilityRegistry.shared.capabilities(
            for: character
        )

        let performance = segment.speakerAvatarPerformance(at: lineIndex)?.normalized
        let mode = performance?.manualSelection == nil
            ? (performance?.modeOverride ?? behavior.mode)
            : .manual

        switch mode {
        case .representative:
            return fixed(
                character: character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
            )
        case .manual:
            return fixed(
                character: character,
                selection: supportedSelection(
                    performance?.manualSelection
                    ?? behavior.defaultSelection
                    ?? SpeakerAvatarTileSelection(pack: .talking, tile: 1),
                    capabilities: capabilities
                )
            )
        case .automatic:
            guard capabilities.supportsAutomaticTalking else {
                return fixed(
                    character: character,
                    selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
                )
            }
            return automaticPresentation(
                segment: segment,
                performance: performance,
                behavior: behavior,
                character: character,
                capabilities: capabilities,
                subtitleText: displayLines.indices.contains(lineIndex)
                    ? displayLines[lineIndex]
                    : segment.text,
                projectFrame: projectFrame,
                fps: fps
            )
        }
    }

    /// Deterministic talking animation for the subtitle-style preview. It uses
    /// the same frame-quantized tile resolver and two-frame transition contract
    /// as the real timeline without inventing a disposable subtitle segment.
    static func previewPresentation(
        settings: SubtitleStyleSettings,
        speakerIndex: Int,
        previewFrame: Int,
        fps: Double
    ) -> SpeakerAvatarResolvedPresentation? {
        let normalized = settings.normalized
        let behavior = normalized.speakerAvatarProjectConfiguration
            .normalized
            .behavior(for: speakerIndex)
        guard let character = behavior.character else { return nil }
        let capabilities = SpeakerAvatarPackCapabilityRegistry.shared.capabilities(
            for: character
        )
        switch behavior.mode {
        case .representative:
            return fixed(
                character: character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
            )
        case .manual:
            return fixed(
                character: character,
                selection: supportedSelection(
                    behavior.defaultSelection
                        ?? SpeakerAvatarTileSelection(pack: .talking, tile: 1),
                    capabilities: capabilities
                )
            )
        case .automatic:
            guard capabilities.supportsAutomaticTalking else {
                return fixed(
                    character: character,
                    selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
                )
            }
            let safeFPS = FrameTimeQuantizer.normalizeFPS(fps)
            let framesPerStep = max(
                transitionFrameCount + 1,
                Int((safeFPS / 6).rounded())
            )
            func selection(at frame: Int) -> SpeakerAvatarTileSelection {
                let safeFrame = max(0, frame)
                let step = safeFrame / framesPerStep
                return talkingSelection(
                    step: step,
                    projectFrame: step * framesPerStep,
                    segmentStartFrame: 0,
                    fps: safeFPS,
                    seed: behavior.animationSeed,
                    envelope: nil,
                    capabilities: capabilities
                )
            }
            let current = selection(at: previewFrame)
            let previous = selection(at: previewFrame - 1)
            let beforePrevious = selection(at: previewFrame - 2)
            let outgoing: SpeakerAvatarTileSelection?
            let progress: Double
            if current != previous {
                outgoing = previous
                progress = 0.5
            } else if previous != beforePrevious {
                outgoing = beforePrevious
                progress = 1
            } else {
                outgoing = nil
                progress = 1
            }
            return SpeakerAvatarResolvedPresentation(
                character: character,
                selection: current,
                outgoingSelection: outgoing,
                transitionProgress: progress
            )
        }
    }

    private static func automaticPresentation(
        segment: SubtitleSegment,
        performance: SpeakerAvatarCuePerformance?,
        behavior: SpeakerAvatarSpeakerBehavior,
        character: SpeakerAvatarCharacterReference,
        capabilities: SpeakerAvatarPackCapabilities,
        subtitleText: String,
        projectFrame: Int,
        fps: Double
    ) -> SpeakerAvatarResolvedPresentation {
        let safeFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: safeFPS)
        let interval = segmentRange.lowerBound..<segmentRange.upperBound
        let clampedFrame = min(max(interval.lowerBound, projectFrame), max(interval.lowerBound, interval.upperBound - 1))
        // The speaker seed and absolute project frame make adjacent cues from
        // the same speaker one continuous deterministic performance.
        let seed = behavior.animationSeed

        let framesPerMouthStep = mouthStepFrameCount(
            subtitleText: subtitleText,
            durationFrames: interval.count,
            fps: safeFPS,
            voiceEnvelope: performance?.voiceEnvelope
        )
        let current = automaticSelection(
            interval: interval,
            performance: performance,
            projectFrame: clampedFrame,
            fps: safeFPS,
            seed: seed,
            framesPerMouthStep: framesPerMouthStep,
            capabilities: capabilities
        )
        let previousFrame = clampedFrame - 1
        let previous = automaticSelection(
            interval: interval,
            performance: performance,
            projectFrame: previousFrame,
            fps: safeFPS,
            seed: seed,
            framesPerMouthStep: framesPerMouthStep,
            capabilities: capabilities
        )
        let beforePrevious = automaticSelection(
            interval: interval,
            performance: performance,
            projectFrame: clampedFrame - 2,
            fps: safeFPS,
            seed: seed,
            framesPerMouthStep: framesPerMouthStep,
            capabilities: capabilities
        )
        let outgoing: SpeakerAvatarTileSelection?
        let progress: Double
        if current != previous {
            outgoing = previous
            progress = 0.5
        } else if previous != beforePrevious {
            outgoing = beforePrevious
            progress = 1
        } else {
            outgoing = nil
            progress = 1
        }
        return SpeakerAvatarResolvedPresentation(
            character: character,
            selection: current,
            outgoingSelection: outgoing,
            transitionProgress: progress
        )
    }

    private static func automaticSelection(
        interval: Range<Int>,
        performance: SpeakerAvatarCuePerformance?,
        projectFrame: Int,
        fps: Double,
        seed: UInt64,
        framesPerMouthStep: Int,
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        let relativeFrame = max(0, projectFrame - interval.lowerBound)
        let voiceIsActive = performance?.voiceEnvelope?.isVoiceActive(
            atFrameOffset: relativeFrame,
            fps: fps
        )
        if voiceIsActive == false {
            return idleClosedMouthSelection(
                projectFrame: projectFrame,
                fps: fps,
                seed: seed,
                capabilities: capabilities
            )
        }

        let shortCueFrameThreshold = max(
            1,
            Int((fps * shortCueThreshold).rounded(.up))
        )
        if interval.count < shortCueFrameThreshold {
            let state = SpeakerAvatarStableHash.combine(seed, 0x53484F5254)
            let available = capabilities.talkingTiles.filter { $0 != 1 }
            let tiles = available.isEmpty ? capabilities.talkingTiles : available
            let tile = tiles[Int(state % UInt64(max(1, tiles.count)))]
            return SpeakerAvatarTileSelection(pack: .talking, tile: tile)
        }

        if let expression = performance?.aiExpression,
           expression.confidence >= 0.62,
           relativeFrame >= expression.highlightStartFrameOffset,
           relativeFrame < expression.highlightStartFrameOffset + expression.highlightDurationFrames,
           capabilities.contains(expression.selection) {
            return expression.selection
        }

        let cadenceFrame = max(0, projectFrame)
        let step = cadenceFrame / framesPerMouthStep
        return talkingSelection(
            step: step,
            projectFrame: step * framesPerMouthStep,
            segmentStartFrame: interval.lowerBound,
            fps: fps,
            seed: seed,
            envelope: performance?.voiceEnvelope,
            capabilities: capabilities
        )
    }

    /// Resolves one deterministic mouth-change cadence from subtitle density,
    /// then quantizes it to whole source frames. A short/slow line bottoms out
    /// at 3 changes per second, a normal line stays near 6, and a dense/fast
    /// line tops out at 9. Two transition frames plus at least one settled
    /// source frame are therefore always available.
    static func mouthStepFrameCount(
        subtitleText: String,
        durationFrames: Int,
        fps: Double,
        voiceEnvelope: SpeakerAvatarVoiceEnvelope? = nil
    ) -> Int {
        let safeFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let spokenUnitCount = max(
            1,
            subtitleText.reduce(into: 0) { count, character in
                if !character.isWhitespace {
                    count += 1
                }
            }
        )
        let activeSpeechFrames: Int
        if let activeSpeechRatio = voiceEnvelope?.activeSpeechRatio,
           activeSpeechRatio > 0 {
            activeSpeechFrames = max(
                transitionFrameCount + 1,
                Int((Double(max(1, durationFrames)) * activeSpeechRatio).rounded())
            )
        } else {
            activeSpeechFrames = max(1, durationFrames)
        }
        let spokenUnitsPerSecond = Double(spokenUnitCount)
            * safeFPS
            / Double(activeSpeechFrames)
        let targetChangesPerSecond = min(9, max(3, spokenUnitsPerSecond))
        return max(
            transitionFrameCount + 1,
            Int((safeFPS / targetChangesPerSecond).rounded())
        )
    }

    private static func talkingSelection(
        step: Int,
        projectFrame: Int,
        segmentStartFrame: Int,
        fps: Double,
        seed: UInt64,
        envelope: SpeakerAvatarVoiceEnvelope?,
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        if capabilities.talkingTiles.count < SpeakerAvatarTileSelection.validTileRange.count {
            let tiles = capabilities.talkingTiles.isEmpty ? [1] : capabilities.talkingTiles
            let offset = Int(
                SpeakerAvatarStableHash.combine(seed, 0x535041525345) % UInt64(tiles.count)
            )
            return SpeakerAvatarTileSelection(
                pack: .talking,
                tile: tiles[(max(0, step) + offset) % tiles.count]
            )
        }
        let tile = rawTalkingTile(
            step: step,
            projectFrame: projectFrame,
            segmentStartFrame: segmentStartFrame,
            fps: fps,
            seed: seed,
            envelope: envelope
        )
        return SpeakerAvatarTileSelection(pack: .talking, tile: tile)
    }

    private static func idleClosedMouthSelection(
        projectFrame: Int,
        fps: Double,
        seed: UInt64,
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        let idleDuration = 1.5 + Double(
            SpeakerAvatarStableHash.combine(seed, 0x49444C45445552) % 1_501
        ) / 1_000.0
        let idleFrames = max(1, Int((fps * idleDuration).rounded()))
        let epoch = max(0, projectFrame / idleFrames)
        let row = Int(
            SpeakerAvatarStableHash.combine(seed ^ 0x49444C45, UInt64(epoch)) % 5
        )
        // Column zero is closed-mouth on every Talking sheet. Rows are free
        // to vary eyes, ears and whiskers subtly while silence remains closed.
        let preferred = (row * 5) + 1
        let closedMouthTiles = capabilities.talkingTiles.filter { ($0 - 1).isMultiple(of: 5) }
        let available = closedMouthTiles.isEmpty ? [1] : closedMouthTiles
        let tile = available.contains(preferred)
            ? preferred
            : available[row % available.count]
        return SpeakerAvatarTileSelection(pack: .talking, tile: tile)
    }

    private static func rawTalkingTile(
        step: Int,
        projectFrame: Int,
        segmentStartFrame: Int,
        fps: Double,
        seed: UInt64,
        envelope: SpeakerAvatarVoiceEnvelope?
    ) -> Int {
        let gestureDuration = 1.0 + Double(
            SpeakerAvatarStableHash.combine(seed, 0x47455354555245) % 1_001
        ) / 1_000.0
        let gazeDuration = 1.5 + Double(
            SpeakerAvatarStableHash.combine(seed, 0x47415A45445552) % 1_501
        ) / 1_000.0
        let gestureFrames = max(1, Int((fps * gestureDuration).rounded()))
        let gazeFrames = max(1, Int((fps * gazeDuration).rounded()))
        let gestureEpoch = max(0, projectFrame / gestureFrames)
        let gazeEpoch = max(0, projectFrame / gazeFrames)
        let gesture = Int(SpeakerAvatarStableHash.combine(seed, UInt64(gestureEpoch)) % 5)
        let gaze = Int(SpeakerAvatarStableHash.combine(seed ^ 0x47415A45, UInt64(gazeEpoch)) % 5)
        let mouth: Int
        if let energy = envelope?.normalizedEnergy(
            atFrameOffset: max(0, projectFrame - segmentStartFrame),
            fps: fps
        ) {
            mouth = min(4, max(1, Int((energy * 4).rounded(.up))))
        } else {
            mouth = 1 + Int(
                SpeakerAvatarStableHash.combine(
                    seed ^ 0x4D4F555448,
                    UInt64(max(0, step))
                ) % 4
            )
        }
        var state = 1 + ((mouth - 1 + gaze) % 4)
        // Alternate the column parity at the frame-quantized mouth cadence. Gesture and
        // gaze still choose the content, while this final one-step adjustment
        // proves that the exact same tile can never appear three times in a
        // row (in practice it cannot repeat on adjacent mouth steps).
        if state.isMultiple(of: 2) != step.isMultiple(of: 2) {
            state = state == 4 ? 3 : state + 1
        }
        let row = (gesture + gaze) % 5
        return row * 5 + state + 1
    }

    private static func fixed(
        character: SpeakerAvatarCharacterReference,
        selection: SpeakerAvatarTileSelection
    ) -> SpeakerAvatarResolvedPresentation {
        SpeakerAvatarResolvedPresentation(
            character: character,
            selection: selection,
            outgoingSelection: nil,
            transitionProgress: 1
        )
    }

    private static func supportedSelection(
        _ selection: SpeakerAvatarTileSelection,
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        capabilities.contains(selection)
            ? selection
            : SpeakerAvatarTileSelection(pack: .talking, tile: 1)
    }
}
