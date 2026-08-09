import Foundation

public enum SpeakerAvatarPackKind: String, CaseIterable, Codable, Sendable {
    case talking
    case expression
}

public struct SpeakerAvatarTileSelection: Equatable, Codable, Sendable {
    public static let validTileRange = 1...25

    public let pack: SpeakerAvatarPackKind
    public let tile: Int

    public init(pack: SpeakerAvatarPackKind, tile: Int) {
        self.pack = pack
        self.tile = min(
            Self.validTileRange.upperBound,
            max(Self.validTileRange.lowerBound, tile)
        )
    }
}

public struct SpeakerAvatarPackCapabilities: Equatable, Sendable {
    public static let complete = SpeakerAvatarPackCapabilities(
        talkingTiles: Array(SpeakerAvatarTileSelection.validTileRange),
        expressionTiles: Array(SpeakerAvatarTileSelection.validTileRange)
    )
    public static let representativeOnly = SpeakerAvatarPackCapabilities(
        talkingTiles: [1],
        expressionTiles: []
    )

    public let talkingTiles: [Int]
    public let expressionTiles: [Int]

    public init(talkingTiles: [Int], expressionTiles: [Int]) {
        self.talkingTiles = Self.normalized(talkingTiles)
        self.expressionTiles = Self.normalized(expressionTiles)
    }

    public var supportsAutomaticTalking: Bool {
        talkingTiles.count > 1
    }

    public var hasExpressions: Bool {
        !expressionTiles.isEmpty
    }

    public func tiles(for kind: SpeakerAvatarPackKind) -> [Int] {
        kind == .talking ? talkingTiles : expressionTiles
    }

    public func contains(_ selection: SpeakerAvatarTileSelection) -> Bool {
        tiles(for: selection.pack).contains(selection.tile)
    }

    private static func normalized(_ tiles: [Int]) -> [Int] {
        Array(
            Set(tiles.filter(SpeakerAvatarTileSelection.validTileRange.contains))
        ).sorted()
    }
}

public enum SpeakerAvatarPlaybackMode: String, CaseIterable, Codable, Sendable {
    case representative
    case automatic
    case manual
}

public struct SpeakerAvatarCharacterReference: Equatable, Codable, Hashable, Sendable {
    public static let tokenPrefix = "avatar-character:"

    public let characterID: String
    public let versionID: String
    public let isImported: Bool

    public init(characterID: String, versionID: String, isImported: Bool = false) {
        self.characterID = Self.normalizedIdentifier(characterID)
        self.versionID = Self.normalizedIdentifier(versionID)
        self.isImported = isImported
    }

    private enum CodingKeys: String, CodingKey {
        case characterID
        case versionID
        case isImported
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            characterID: try container.decode(String.self, forKey: .characterID),
            versionID: try container.decode(String.self, forKey: .versionID),
            isImported: try container.decodeIfPresent(Bool.self, forKey: .isImported) ?? false
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(characterID, forKey: .characterID)
        try container.encode(versionID, forKey: .versionID)
        try container.encode(isImported, forKey: .isImported)
    }

    public var storageToken: String {
        Self.tokenPrefix
            + (isImported ? "imported:" : "built-in:")
            + characterID
            + ":"
            + versionID
    }

    public static func parse(storageToken: String) -> SpeakerAvatarCharacterReference? {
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
        let allowed = CharacterSet.alphanumerics.union(
            CharacterSet(charactersIn: "-_.")
        )
        let scalars = value.lowercased().unicodeScalars.filter { allowed.contains($0) }
        let result = String(scalars)
        return result.isEmpty ? "unknown" : String(result.prefix(96))
    }
}

public enum SpeakerAvatarFrameToken {
    public static let prefix = "avatar-frame:"

    public struct Value: Equatable, Sendable {
        public let character: SpeakerAvatarCharacterReference
        public let selection: SpeakerAvatarTileSelection

        public init(
            character: SpeakerAvatarCharacterReference,
            selection: SpeakerAvatarTileSelection
        ) {
            self.character = character
            self.selection = selection
        }
    }

    public static func make(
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

    public static func parse(_ token: String) -> Value? {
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

public enum SpeakerAvatarTransitionToken {
    public static let prefix = "avatar-transition:"

    public struct Value: Equatable, Sendable {
        public let character: SpeakerAvatarCharacterReference
        public let outgoing: SpeakerAvatarTileSelection
        public let incoming: SpeakerAvatarTileSelection
        public let progressStep: Int

        public init(
            character: SpeakerAvatarCharacterReference,
            outgoing: SpeakerAvatarTileSelection,
            incoming: SpeakerAvatarTileSelection,
            progressStep: Int
        ) {
            self.character = character
            self.outgoing = outgoing
            self.incoming = incoming
            self.progressStep = progressStep
        }
    }

    public static func make(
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

    public static func parse(_ token: String) -> Value? {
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

public enum SpeakerAvatarStableHash {
    public static func text(_ value: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }

    public static func combine(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        mix(lhs ^ (rhs &+ 0x9E3779B97F4A7C15))
    }

    public static func mix(_ value: UInt64) -> UInt64 {
        var mixed = value
        mixed ^= mixed >> 30
        mixed &*= 0xBF58476D1CE4E5B9
        mixed ^= mixed >> 27
        mixed &*= 0x94D049BB133111EB
        mixed ^= mixed >> 31
        return mixed
    }
}
