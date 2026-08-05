import Foundation

enum AISSProjectFinalTrackSaveError: Error, Equatable, LocalizedError {
    case missingEditableFinalTrack
    case backupFailed(String)
    case writeFailedRestored(trackFilename: String, backupFilename: String)
    case writeFailedAndRestoreFailed(trackFilename: String, backupFilename: String)

    var errorDescription: String? {
        switch self {
        case .missingEditableFinalTrack:
            return "Project final.srt path is not available."
        case .backupFailed:
            return AppUIStrings.projectSubtitleBackupFailedMessage
        case .writeFailedRestored:
            return AppUIStrings.projectSubtitleBackupRestoredMessage
        case .writeFailedAndRestoreFailed:
            return AppUIStrings.projectSubtitleSaveFailedExportMessage
        }
    }

    /// The short cause the `{reason}` status templates interpolate.
    /// `errorDescription` is a COMPLETE user sentence, so substituting it into
    /// those templates printed the whole message twice with a doubled period
    /// ("Project backup failed: Project backup failed. Export the current
    /// subtitles as a new SRT.. Export the current subtitles as a new SRT.")
    /// and still never told the owner which track failed. Carry the affected
    /// filename instead — the fact the templates were added to surface.
    var statusReason: String {
        switch self {
        case .missingEditableFinalTrack:
            let sentence = errorDescription ?? ""
            return sentence.hasSuffix(".") ? String(sentence.dropLast()) : sentence
        case .backupFailed(let trackFilename):
            return trackFilename
        case .writeFailedRestored(let trackFilename, _):
            return trackFilename
        case .writeFailedAndRestoreFailed(let trackFilename, _):
            return trackFilename
        }
    }
}

nonisolated enum AISSProjectFinalTrackSaveRecoveryAction: Equatable, Sendable {
    case reportRestoredBackup
    case fallbackToSRTExport
}

nonisolated struct AISSProjectFinalTrackSaveResult: Equatable, Sendable {
    let trackURL: URL
    let backupURL: URL
    let subtitleCount: Int
    let referenceTrackCount: Int
    let content: String
}

enum AISSProjectFinalTrackSaver {
    static let backupDirectoryName = "자막백업"

    static func recoveryAction(
        for error: AISSProjectFinalTrackSaveError
    ) -> AISSProjectFinalTrackSaveRecoveryAction {
        switch error {
        case .writeFailedRestored:
            return .reportRestoredBackup
        case .missingEditableFinalTrack, .backupFailed, .writeFailedAndRestoreFailed:
            return .fallbackToSRTExport
        }
    }

    static func projectFolderURL(projectURL: URL?, trackURL: URL) -> URL {
        if let projectURL {
            if projectURL.pathExtension.lowercased() == "aissproj" {
                return projectURL.deletingLastPathComponent()
            }
            if projectURL.hasDirectoryPath {
                return projectURL
            }
            return projectURL.deletingLastPathComponent()
        }

        let subtitlesDirectory = trackURL.deletingLastPathComponent()
        let assetsDirectory = subtitlesDirectory.deletingLastPathComponent()
        if subtitlesDirectory.lastPathComponent.lowercased() == "subtitles",
           assetsDirectory.lastPathComponent.lowercased().hasSuffix(".assets") {
            return assetsDirectory.deletingLastPathComponent()
        }
        return subtitlesDirectory
    }

    static func backupURL(
        projectURL: URL?,
        trackURL: URL,
        date: Date,
        timeZone: TimeZone = .current,
        fileExists: (String) -> Bool = FileManager.default.fileExists(atPath:)
    ) -> URL {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        let timestamp = String(
            format: "%04d%02d%02d_%02d%02d%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0,
            components.hour ?? 0,
            components.minute ?? 0,
            components.second ?? 0
        )
        let directoryURL = projectFolderURL(
            projectURL: projectURL,
            trackURL: trackURL
        ).appendingPathComponent(backupDirectoryName, isDirectory: true)
        let stem = trackURL.deletingPathExtension().lastPathComponent
        let pathExtension = trackURL.pathExtension.isEmpty ? "srt" : trackURL.pathExtension
        let baseName = "\(stem)_\(timestamp)"
        var candidate = directoryURL.appendingPathComponent(
            "\(baseName).\(pathExtension)"
        )
        var collisionIndex = 1
        while fileExists(candidate.path) {
            candidate = directoryURL.appendingPathComponent(
                "\(baseName)_\(String(format: "%03d", collisionIndex)).\(pathExtension)"
            )
            collisionIndex += 1
        }
        return candidate
    }

    static func createBackup(
        projectURL: URL?,
        trackURL: URL,
        date: Date,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: trackURL.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let backupURL = backupURL(
            projectURL: projectURL,
            trackURL: trackURL,
            date: date,
            fileExists: fileManager.fileExists(atPath:)
        )
        try fileManager.createDirectory(
            at: backupURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try fileManager.copyItem(at: trackURL, to: backupURL)
        return backupURL
    }

    static func restoreBackup(
        from backupURL: URL,
        to trackURL: URL
    ) throws {
        try Data(contentsOf: backupURL).write(to: trackURL, options: .atomic)
    }

    static func saveFinalTrack(
        subtitles: [SubtitleSegment],
        to trackURL: URL?,
        projectURL: URL? = nil,
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        preserving referenceTracks: [AISSProjectReferenceTrackSnapshot],
        backupDate: Date = Date(),
        createBackup: (URL?, URL, Date) throws -> URL = { projectURL, trackURL, date in
            try AISSProjectFinalTrackSaver.createBackup(
                projectURL: projectURL,
                trackURL: trackURL,
                date: date
            )
        },
        writeText: (String, URL) throws -> Void = { content, url in
            try content.write(to: url, atomically: true, encoding: .utf8)
        },
        restoreBackup: (URL, URL) throws -> Void = { backupURL, trackURL in
            try AISSProjectFinalTrackSaver.restoreBackup(
                from: backupURL,
                to: trackURL
            )
        }
    ) throws -> AISSProjectFinalTrackSaveResult {
        guard let trackURL else {
            throw AISSProjectFinalTrackSaveError.missingEditableFinalTrack
        }

        let content = SRTExport.contents(
            for: subtitles,
            speakerColorMode: speakerColorMode,
            styleSettings: styleSettings
        )
        let backupURL: URL
        do {
            backupURL = try createBackup(projectURL, trackURL, backupDate)
        } catch {
            throw AISSProjectFinalTrackSaveError.backupFailed(trackURL.lastPathComponent)
        }
        do {
            try writeText(content, trackURL)
        } catch {
            do {
                try restoreBackup(backupURL, trackURL)
            } catch {
                throw AISSProjectFinalTrackSaveError.writeFailedAndRestoreFailed(
                    trackFilename: trackURL.lastPathComponent,
                    backupFilename: backupURL.lastPathComponent
                )
            }
            throw AISSProjectFinalTrackSaveError.writeFailedRestored(
                trackFilename: trackURL.lastPathComponent,
                backupFilename: backupURL.lastPathComponent
            )
        }

        return AISSProjectFinalTrackSaveResult(
            trackURL: trackURL,
            backupURL: backupURL,
            subtitleCount: subtitles.filter { !$0.isGap }.count,
            referenceTrackCount: referenceTracks.count,
            content: content
        )
    }
}
