import Foundation
import TaptionAvatarPolicy

// App-facing adapters preserve project Codable and source compatibility while
// the UI-free normalization, token and stable-hash rules live in the package.
nonisolated enum SpeakerAvatarPackKind: String, CaseIterable, Codable, Sendable {
    case talking
    case expression

    var packageValue: TaptionAvatarPolicy.SpeakerAvatarPackKind {
        switch self {
        case .talking: .talking
        case .expression: .expression
        }
    }

    init(_ packageValue: TaptionAvatarPolicy.SpeakerAvatarPackKind) {
        switch packageValue {
        case .talking: self = .talking
        case .expression: self = .expression
        }
    }
}

nonisolated struct SpeakerAvatarTileSelection: Equatable, Codable, Sendable {
    static let validTileRange =
        TaptionAvatarPolicy.SpeakerAvatarTileSelection.validTileRange

    let pack: SpeakerAvatarPackKind
    let tile: Int

    init(pack: SpeakerAvatarPackKind, tile: Int) {
        let value = TaptionAvatarPolicy.SpeakerAvatarTileSelection(
            pack: pack.packageValue,
            tile: tile
        )
        self.pack = SpeakerAvatarPackKind(value.pack)
        self.tile = value.tile
    }

    fileprivate init(
        _ packageValue: TaptionAvatarPolicy.SpeakerAvatarTileSelection
    ) {
        self.init(
            pack: SpeakerAvatarPackKind(packageValue.pack),
            tile: packageValue.tile
        )
    }

    fileprivate var packageValue: TaptionAvatarPolicy.SpeakerAvatarTileSelection {
        TaptionAvatarPolicy.SpeakerAvatarTileSelection(
            pack: pack.packageValue,
            tile: tile
        )
    }
}

nonisolated struct SpeakerAvatarPackCapabilities: Equatable, Sendable {
    static let complete = SpeakerAvatarPackCapabilities(
        TaptionAvatarPolicy.SpeakerAvatarPackCapabilities.complete
    )
    static let representativeOnly = SpeakerAvatarPackCapabilities(
        TaptionAvatarPolicy.SpeakerAvatarPackCapabilities.representativeOnly
    )

    let talkingTiles: [Int]
    let expressionTiles: [Int]

    init(talkingTiles: [Int], expressionTiles: [Int]) {
        self.init(
            TaptionAvatarPolicy.SpeakerAvatarPackCapabilities(
                talkingTiles: talkingTiles,
                expressionTiles: expressionTiles
            )
        )
    }

    private init(
        _ packageValue: TaptionAvatarPolicy.SpeakerAvatarPackCapabilities
    ) {
        talkingTiles = packageValue.talkingTiles
        expressionTiles = packageValue.expressionTiles
    }

    var supportsAutomaticTalking: Bool {
        packageValue.supportsAutomaticTalking
    }

    var hasExpressions: Bool {
        packageValue.hasExpressions
    }

    func tiles(for kind: SpeakerAvatarPackKind) -> [Int] {
        packageValue.tiles(for: kind.packageValue)
    }

    func contains(_ selection: SpeakerAvatarTileSelection) -> Bool {
        packageValue.contains(selection.packageValue)
    }

    private var packageValue: TaptionAvatarPolicy.SpeakerAvatarPackCapabilities {
        TaptionAvatarPolicy.SpeakerAvatarPackCapabilities(
            talkingTiles: talkingTiles,
            expressionTiles: expressionTiles
        )
    }
}

nonisolated enum SpeakerAvatarPlaybackMode: String, CaseIterable, Codable, Sendable {
    case representative
    case automatic
    case manual
}

nonisolated enum SpeakerAvatarProjectShape: String, CaseIterable, Codable, Sendable {
    case none
    case circle
    case square

    var cropMode: SpeakerAvatarCropMode {
        switch self {
        case .none: .none
        case .circle: .circle
        case .square: .original
        }
    }

    init(cropMode: SpeakerAvatarCropMode) {
        switch cropMode {
        case .none: self = .none
        case .circle: self = .circle
        case .original: self = .square
        }
    }
}

nonisolated struct SpeakerAvatarCharacterReference: Equatable, Codable, Hashable, Sendable {
    static let tokenPrefix =
        TaptionAvatarPolicy.SpeakerAvatarCharacterReference.tokenPrefix

    let characterID: String
    let versionID: String
    let isImported: Bool

    init(characterID: String, versionID: String, isImported: Bool = false) {
        self.init(
            TaptionAvatarPolicy.SpeakerAvatarCharacterReference(
                characterID: characterID,
                versionID: versionID,
                isImported: isImported
            )
        )
    }

    fileprivate init(
        _ packageValue: TaptionAvatarPolicy.SpeakerAvatarCharacterReference
    ) {
        characterID = packageValue.characterID
        versionID = packageValue.versionID
        isImported = packageValue.isImported
    }

    init(from decoder: Decoder) throws {
        self.init(
            try TaptionAvatarPolicy.SpeakerAvatarCharacterReference(from: decoder)
        )
    }

    func encode(to encoder: Encoder) throws {
        try packageValue.encode(to: encoder)
    }

    var storageToken: String {
        packageValue.storageToken
    }

    static func parse(storageToken: String) -> SpeakerAvatarCharacterReference? {
        TaptionAvatarPolicy.SpeakerAvatarCharacterReference
            .parse(storageToken: storageToken)
            .map(SpeakerAvatarCharacterReference.init)
    }

    fileprivate var packageValue: TaptionAvatarPolicy.SpeakerAvatarCharacterReference {
        TaptionAvatarPolicy.SpeakerAvatarCharacterReference(
            characterID: characterID,
            versionID: versionID,
            isImported: isImported
        )
    }
}

nonisolated enum SpeakerAvatarFrameToken {
    static let prefix = TaptionAvatarPolicy.SpeakerAvatarFrameToken.prefix

    struct Value: Equatable, Sendable {
        let character: SpeakerAvatarCharacterReference
        let selection: SpeakerAvatarTileSelection
    }

    static func make(
        character: SpeakerAvatarCharacterReference,
        selection: SpeakerAvatarTileSelection
    ) -> String {
        TaptionAvatarPolicy.SpeakerAvatarFrameToken.make(
            character: character.packageValue,
            selection: selection.packageValue
        )
    }

    static func parse(_ token: String) -> Value? {
        TaptionAvatarPolicy.SpeakerAvatarFrameToken.parse(token).map {
            Value(
                character: SpeakerAvatarCharacterReference($0.character),
                selection: SpeakerAvatarTileSelection($0.selection)
            )
        }
    }
}

nonisolated enum SpeakerAvatarTransitionToken {
    static let prefix = TaptionAvatarPolicy.SpeakerAvatarTransitionToken.prefix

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
        TaptionAvatarPolicy.SpeakerAvatarTransitionToken.make(
            character: character.packageValue,
            outgoing: outgoing.packageValue,
            incoming: incoming.packageValue,
            progress: progress
        )
    }

    static func parse(_ token: String) -> Value? {
        TaptionAvatarPolicy.SpeakerAvatarTransitionToken.parse(token).map {
            Value(
                character: SpeakerAvatarCharacterReference($0.character),
                outgoing: SpeakerAvatarTileSelection($0.outgoing),
                incoming: SpeakerAvatarTileSelection($0.incoming),
                progressStep: $0.progressStep
            )
        }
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

    /// Maps stored amplitude to four visibly distinct talking mouth states.
    /// WebRTC VAD remains the authoritative speech gate; this curve only
    /// controls how strongly an already-active speech frame opens the mouth.
    /// A sub-linear response makes normal speech visibly active without
    /// requiring clipping-level peaks.
    func responsiveMouthIntensity(atFrameOffset frameOffset: Int, fps: Double) -> Int? {
        guard let energy = normalizedEnergy(atFrameOffset: frameOffset, fps: fps) else {
            return nil
        }
        let floor = Double(resolvedSilenceThreshold) / 255.0
        let dynamicEnergy = min(
            1,
            max(0, (energy - floor) / max(1.0 / 255.0, 1 - floor))
        )
        let responsiveEnergy = pow(dynamicEnergy, 0.55)
        return min(4, max(1, Int((responsiveEnergy * 4).rounded(.up))))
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
        TaptionAvatarPolicy.SpeakerAvatarStableHash.text(value)
    }

    static func combine(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        TaptionAvatarPolicy.SpeakerAvatarStableHash.combine(lhs, rhs)
    }

    static func mix(_ value: UInt64) -> UInt64 {
        TaptionAvatarPolicy.SpeakerAvatarStableHash.mix(value)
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
                return previewTalkingSelection(
                    step: step,
                    seed: behavior.animationSeed,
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
        let currentVoiceIsActive = performance?.voiceEnvelope?.isVoiceActive(
            atFrameOffset: max(0, clampedFrame - interval.lowerBound),
            fps: safeFPS
        )
        // An authoritative silent VAD frame is a hard presentation gate. It
        // settles directly on the neutral tile and never crossfades or advances
        // an idle expression while silence continues.
        if currentVoiceIsActive == false {
            return SpeakerAvatarResolvedPresentation(
                character: character,
                selection: current,
                outgoingSelection: nil,
                transitionProgress: 1
            )
        }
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
            return idleClosedMouthSelection(capabilities: capabilities)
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

    /// Preview every populated Talking cell in a stable cycle. The live timeline
    /// remains voice-aware, while the style preview doubles as a complete visual
    /// inspection of the pack, including the five closed-mouth first-column cells.
    private static func previewTalkingSelection(
        step: Int,
        seed: UInt64,
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        let tiles = capabilities.talkingTiles.isEmpty ? [1] : capabilities.talkingTiles
        let offset = Int(
            SpeakerAvatarStableHash.combine(seed, 0x50524556494557) % UInt64(tiles.count)
        )
        return SpeakerAvatarTileSelection(
            pack: .talking,
            tile: tiles[(max(0, step) + offset) % tiles.count]
        )
    }

    private static func idleClosedMouthSelection(
        capabilities: SpeakerAvatarPackCapabilities
    ) -> SpeakerAvatarTileSelection {
        // Talking tile 1 is the pack representative and neutral closed-mouth
        // state. If a partial pack omits it, keep the first available
        // closed-mouth tile stable for the entire silent range.
        let closedMouthTiles = capabilities.talkingTiles.filter { ($0 - 1).isMultiple(of: 5) }
        let tile = closedMouthTiles.contains(1)
            ? 1
            : closedMouthTiles.first ?? capabilities.talkingTiles.first ?? 1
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
        let state: Int
        if let mouth = envelope?.responsiveMouthIntensity(
            atFrameOffset: max(0, projectFrame - segmentStartFrame),
            fps: fps
        ) {
            // For analyzed speech, the column directly represents volume.
            // Gesture and gaze may change the row, but cannot dilute the mouth
            // intensity selected from the stored envelope.
            state = mouth
        } else {
            let mouth = 1 + Int(
                SpeakerAvatarStableHash.combine(
                    seed ^ 0x4D4F555448,
                    UInt64(max(0, step))
                ) % 4
            )
            var fallbackState = 1 + ((mouth - 1 + gaze) % 4)
            // Preserve the deterministic legacy cadence for projects without
            // stored energy analysis.
            if fallbackState.isMultiple(of: 2) != step.isMultiple(of: 2) {
                fallbackState = fallbackState == 4 ? 3 : fallbackState + 1
            }
            state = fallbackState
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
