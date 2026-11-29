import CryptoKit
import Foundation

// AIASST1128: an identical request is answered from the cache and never
// re-sent. The key covers everything that can change the answer (feature,
// schema, model route, language, payload); the payload is hashed, so the
// cache holds no subtitle text in its keys. Values are the validated result
// bytes. Persistence (app storage, outside the .finalier package) belongs to
// the app adapter; this type is the bounded in-memory policy.

public enum AIAssistCacheKey {
    public static func make(
        feature: AIAssistFeature,
        schemaVersion: Int,
        route: String,
        language: String?,
        payload: [String]
    ) -> String {
        var hasher = SHA256()
        // Length-prefixed fields: ["ab","c"] and ["a","bc"] never collide.
        let fields = [feature.rawValue, String(schemaVersion), route, language ?? ""] + payload
        for field in fields {
            let bytes = Data(field.utf8)
            hasher.update(data: Data(String(bytes.count).utf8))
            hasher.update(data: Data([0x1F]))
            hasher.update(data: bytes)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Whitespace/Unicode-normalized text fingerprint, so a cue whose text did
    /// not really change is not re-checked.
    public static func cueFingerprint(_ text: String) -> String {
        let normalized = text.precomposedStringWithCanonicalMapping
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

public struct AIAssistResponseCache: Equatable, Sendable {
    private struct Entry: Equatable, Sendable {
        let value: Data
        let storedAt: Date
        var lastUsed: Date
    }

    public let capacity: Int
    public let timeToLive: TimeInterval
    private var entries: [String: Entry] = [:]

    public init(capacity: Int = 512, timeToLive: TimeInterval = 30 * 86_400) {
        self.capacity = max(1, capacity)
        self.timeToLive = timeToLive
    }

    public var count: Int { entries.count }

    public mutating func value(for key: String, now: Date) -> Data? {
        guard var entry = entries[key] else { return nil }
        if now.timeIntervalSince(entry.storedAt) >= timeToLive {
            entries[key] = nil
            return nil
        }
        entry.lastUsed = now
        entries[key] = entry
        return entry.value
    }

    public mutating func store(_ value: Data, for key: String, now: Date) {
        entries[key] = Entry(value: value, storedAt: now, lastUsed: now)
        while entries.count > capacity,
              let oldest = entries.min(by: { ($0.value.lastUsed, $0.key) < ($1.value.lastUsed, $1.key) }) {
            entries[oldest.key] = nil
        }
    }

    public mutating func removeAll() {
        entries.removeAll()
    }
}
