import Foundation

nonisolated enum SubtitleTranslationSRTExportError: Error, Equatable, Sendable {
    case noCompletedTracks
    case incompleteTrack(String)
    case incompatibleStyle
    case emptyFilename
    case filenameCollision(String)
    case invalidUTF8(String)
    case validationFailed(String)
    case destinationExists
}

nonisolated struct SubtitleTranslationSRTDocumentPlan: Equatable, Sendable {
    let targetLanguageTag: String
    let filename: String
    let content: String
}

nonisolated enum SubtitleTranslationSRTExporter {
    static func plans(
        tracks: [SubtitleTranslationTrack],
        baseStem: String,
        localizedLanguageName: (String) -> String?
    ) throws -> [SubtitleTranslationSRTDocumentPlan] {
        guard !tracks.isEmpty else {
            throw SubtitleTranslationSRTExportError.noCompletedTracks
        }
        let sanitizedStem = sanitizeFilenameComponent(baseStem)
        guard !sanitizedStem.isEmpty else {
            throw SubtitleTranslationSRTExportError.emptyFilename
        }

        var filenames = Set<String>()
        var result: [SubtitleTranslationSRTDocumentPlan] = []
        result.reserveCapacity(tracks.count)
        for track in tracks {
            guard !track.isStale,
                  let segments = track.presentationSegments(),
                  segments.count == track.cues.count else {
                throw SubtitleTranslationSRTExportError.incompleteTrack(
                    track.targetLanguageTag
                )
            }
            let localizedName = sanitizeFilenameComponent(
                localizedLanguageName(track.targetLanguageTag)
                    ?? track.targetLanguageTag
            )
            guard !localizedName.isEmpty else {
                throw SubtitleTranslationSRTExportError.emptyFilename
            }
            let filename = "\(sanitizedStem)_\(localizedName).srt"
            let collisionKey = filename.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            guard filenames.insert(collisionKey).inserted else {
                throw SubtitleTranslationSRTExportError.filenameCollision(filename)
            }
            let content = SRTExport.contents(for: segments)
            guard String(data: Data(content.utf8), encoding: .utf8) == content else {
                throw SubtitleTranslationSRTExportError.invalidUTF8(filename)
            }
            let parsed = SRTParser.parse(content)
            guard parsed.count == segments.count,
                  zip(parsed, segments).allSatisfy({ parsed, source in
                      parsed.index == source.index
                          && abs(parsed.start - source.start) <= 0.000_51
                          && abs(parsed.end - source.end) <= 0.000_51
                          && parsed.text == source.text
                  }) else {
                throw SubtitleTranslationSRTExportError.validationFailed(filename)
            }
            result.append(
                SubtitleTranslationSRTDocumentPlan(
                    targetLanguageTag: track.targetLanguageTag,
                    filename: filename,
                    content: content
                )
            )
        }
        return result
    }

    /// Publishes a complete set as one new directory rename. Existing output is
    /// never overwritten and a failed member never appears as a complete set.
    static func writeAtomically(
        _ plans: [SubtitleTranslationSRTDocumentPlan],
        to directoryURL: URL,
        fileManager: FileManager = .default
    ) throws {
        guard !plans.isEmpty else {
            throw SubtitleTranslationSRTExportError.noCompletedTracks
        }
        guard !fileManager.fileExists(atPath: directoryURL.path) else {
            throw SubtitleTranslationSRTExportError.destinationExists
        }
        var filenames = Set<String>()
        for plan in plans {
            guard !plan.filename.isEmpty,
                  plan.filename == URL(fileURLWithPath: plan.filename).lastPathComponent,
                  !plan.filename.hasPrefix(".") else {
                throw SubtitleTranslationSRTExportError.validationFailed(
                    plan.filename
                )
            }
            let collisionKey = plan.filename.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            guard filenames.insert(collisionKey).inserted,
                  String(data: Data(plan.content.utf8), encoding: .utf8)
                    == plan.content else {
                throw SubtitleTranslationSRTExportError.validationFailed(
                    plan.filename
                )
            }
        }
        let parent = directoryURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: parent,
            withIntermediateDirectories: true
        )
        let staging = parent.appendingPathComponent(
            ".\(directoryURL.lastPathComponent).\(UUID().uuidString).staging",
            isDirectory: true
        )
        try fileManager.createDirectory(
            at: staging,
            withIntermediateDirectories: false
        )
        do {
            for plan in plans {
                let url = staging.appendingPathComponent(plan.filename)
                try Data(plan.content.utf8).write(to: url, options: [.atomic])
                guard let roundTrip = try? String(contentsOf: url, encoding: .utf8),
                      roundTrip == plan.content else {
                    throw SubtitleTranslationSRTExportError.invalidUTF8(
                        plan.filename
                    )
                }
            }
            try fileManager.moveItem(at: staging, to: directoryURL)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    static func writeIndividualFilesAtomically(
        _ plans: [SubtitleTranslationSRTDocumentPlan],
        to directoryURL: URL,
        fileManager: FileManager = .default
    ) throws -> [URL] {
        try writeAtomically(plans, to: directoryURL, fileManager: fileManager)
        return plans.map {
            directoryURL.appendingPathComponent($0.filename, isDirectory: false)
        }
    }

    static func sanitizeFilenameComponent(_ value: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return value.components(separatedBy: illegal)
            .joined(separator: "_")
    }
}
