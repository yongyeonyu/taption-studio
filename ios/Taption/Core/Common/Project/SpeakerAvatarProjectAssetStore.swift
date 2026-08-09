import Foundation

nonisolated enum SpeakerAvatarProjectAssetStore {
    static let directoryName = "AvatarCharacters"

    struct StagedFile: Equatable, Sendable {
        let sourceURL: URL
        let relativePath: String
    }

    struct StagedSave: Equatable, Sendable {
        let temporaryDirectoryURL: URL
        let destinationDirectoryURL: URL
        let files: [StagedFile]
    }

    static func directoryURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static func save(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) throws {
        let staged = try stage(
            configuration: configuration,
            projectURL: projectURL,
            packStore: packStore,
            fileManager: fileManager
        )
        try commit(staged, fileManager: fileManager)
    }

    /// Builds the complete project-owned avatar directory without touching the
    /// live destination. The FCPXML writer commits this staged directory only
    /// after every canonical file and manifest entry has been prepared.
    static func stage(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) throws -> StagedSave {
        let importedCharacters = uniqueImportedCharacters(in: configuration)
        let destination = directoryURL(projectURL: projectURL)
        let assetsDirectory = destination.deletingLastPathComponent()
        let temporary = assetsDirectory.appendingPathComponent(
            ".\(directoryName)-\(UUID().uuidString)",
            isDirectory: true
        )
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
        do {
            for character in importedCharacters {
                try packStore.copyPack(for: character, to: temporary)
            }
            return StagedSave(
                temporaryDirectoryURL: temporary,
                destinationDirectoryURL: destination,
                files: try stagedFiles(in: temporary, fileManager: fileManager)
            )
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    static func commit(
        _ staged: StagedSave,
        fileManager: FileManager = .default
    ) throws {
        do {
            try SpeakerAvatarAtomicDirectoryInstall.install(
                temporary: staged.temporaryDirectoryURL,
                destination: staged.destinationDirectoryURL,
                fileManager: fileManager
            )
        } catch {
            discard(staged, fileManager: fileManager)
            throw error
        }
    }

    static func discard(
        _ staged: StagedSave,
        fileManager: FileManager = .default
    ) {
        try? fileManager.removeItem(at: staged.temporaryDirectoryURL)
    }

    static func restore(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) -> SpeakerAvatarPackAvailabilityResult {
        let root = directoryURL(projectURL: projectURL)
        for character in uniqueImportedCharacters(in: configuration)
            where !packStore.hasPack(for: character) {
            let packagedDirectory = root
                .appendingPathComponent(character.characterID, isDirectory: true)
                .appendingPathComponent(character.versionID, isDirectory: true)
            guard fileManager.fileExists(atPath: packagedDirectory.path) else { continue }
            _ = try? packStore.installPackFromProject(packagedDirectory)
        }
        return SpeakerAvatarPackAvailability.repairingMissingPacks(
            in: configuration,
            store: packStore
        )
    }

    private static func uniqueImportedCharacters(
        in configuration: SpeakerAvatarProjectConfiguration
    ) -> [SpeakerAvatarCharacterReference] {
        var seen = Set<SpeakerAvatarCharacterReference>()
        return configuration.normalized.speakerBehaviors.compactMap { behavior in
            guard let character = behavior.character,
                  character.isImported,
                  seen.insert(character).inserted else { return nil }
            return character
        }
    }

    private static func stagedFiles(
        in directory: URL,
        fileManager: FileManager
    ) throws -> [StagedFile] {
        let root = directory.standardizedFileURL.path
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }

        var files: [StagedFile] = []
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let path = fileURL.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else {
                throw SpeakerAvatarPackValidationError.failedToWritePack
            }
            let suffix = String(path.dropFirst(root.count + 1))
            files.append(
                StagedFile(
                    sourceURL: fileURL,
                    relativePath: directoryName + "/" + suffix
                )
            )
        }
        return files.sorted { $0.relativePath < $1.relativePath }
    }
}
