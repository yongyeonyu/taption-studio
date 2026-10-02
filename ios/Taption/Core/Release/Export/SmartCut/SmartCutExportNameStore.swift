import Foundation

/// Owns export-name reservations only. A consumed ordinal is never reused,
/// including cancellation, failed delivery or app restart. Original media and
/// external destination files are outside this store's ownership.
actor SmartCutExportNameStore {
    static let shared = SmartCutExportNameStore(
        storeURL: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartCutExport", isDirectory: true)
            .appendingPathComponent("output-names.json")
    )

    private let storeURL: URL

    init(storeURL: URL) { self.storeURL = storeURL }

    func reserveOutputURL(baseName: String, directory: URL) throws -> URL {
        let manager = FileManager.default
        var reservations = manager.fileExists(atPath: storeURL.path)
            ? try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: storeURL)) : [:]
        let key = SmartCutTimelineRequestBuilder.outputFilename(baseName: baseName)
            .precomposedStringWithCanonicalMapping.lowercased()
        let previous = reservations[key] ?? 0
        guard previous >= 0, previous < Int.max else {
            throw SmartCutVideoExportError.writerFailed("invalid output-name reservation")
        }
        let existing = manager.fileExists(atPath: directory.path)
            ? try manager.contentsOfDirectory(atPath: directory.path)
                .map { $0.precomposedStringWithCanonicalMapping.lowercased() } : []
        let occupied = Set(existing)
        var sequence = previous + 1
        var filename = SmartCutTimelineRequestBuilder.outputFilename(baseName: baseName, sequence: sequence)
        while occupied.contains(filename.lowercased()) {
            guard sequence < Int.max else {
                throw SmartCutVideoExportError.writerFailed("output-name reservation exhausted")
            }
            sequence += 1
            filename = SmartCutTimelineRequestBuilder.outputFilename(baseName: baseName, sequence: sequence)
        }
        reservations[key] = sequence
        try manager.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(reservations).write(to: storeURL, options: .atomic)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(filename)
    }
}
