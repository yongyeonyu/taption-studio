import Foundation

enum AutomationLogValue: Equatable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
}

extension AutomationLogValue: Encodable {
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        }
    }
}

struct AutomationLogRecord: Encodable, Sendable {
    let event: String
    let timestamp: String
    let fields: [String: AutomationLogValue]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)
        try container.encode(event, forKey: DynamicCodingKey("event"))
        try container.encode(timestamp, forKey: DynamicCodingKey("timestamp"))
        for key in fields.keys.sorted() {
            try container.encode(fields[key], forKey: DynamicCodingKey(key))
        }
    }
}

final class AutomationLogger: @unchecked Sendable {
    static let shared = AutomationLogger(outputURL: AutomationLogger.defaultOutputURL())

    private let outputURL: URL
    private let clock: () -> Date
    private let lock = NSLock()
    private let encoder: JSONEncoder

    init(outputURL: URL, clock: @escaping () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]
    }

    var logURL: URL {
        outputURL
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        let record = AutomationLogRecord(
            event: event,
            timestamp: Self.timestampString(from: clock()),
            fields: fields
        )
        append(record)
    }

    func reset() throws {
        lock.lock()
        defer { lock.unlock() }
        try prepareDirectory()
        try Data().write(to: outputURL, options: .atomic)
    }

    static func defaultOutputURL() -> URL {
        if let override = ProcessInfo.processInfo.environment["AISS_AUTOMATION_LOG_PATH"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: override)
        }

        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return root
            .appendingPathComponent("Reports", isDirectory: true)
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("latest.jsonl", isDirectory: false)
    }

    static func pathTail(_ url: URL) -> String {
        url.lastPathComponent
    }

    private func append(_ record: AutomationLogRecord) {
        lock.lock()
        defer { lock.unlock() }

        do {
            try prepareDirectory()
            var data = try encoder.encode(record)
            data.append(0x0A)

            if FileManager.default.fileExists(atPath: outputURL.path) {
                let handle = try FileHandle(forWritingTo: outputURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: outputURL, options: .atomic)
            }
        } catch {
            #if DEBUG
            print("AutomationLogger failed: \(error.localizedDescription)")
            #endif
        }
    }

    private func prepareDirectory() throws {
        let directory = outputURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }

    private static func timestampString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(_ stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        self.stringValue = "\(intValue)"
        self.intValue = intValue
    }
}
