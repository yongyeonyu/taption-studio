import Foundation

nonisolated enum SpeakerAvatarProjectAssetStore {
    static let directoryName = "AvatarCharacters"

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
            try SpeakerAvatarAtomicDirectoryInstall.install(
                temporary: temporary,
                destination: destination,
                fileManager: fileManager
            )
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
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
}
