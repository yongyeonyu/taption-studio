import Foundation

extension ContentViewModel {
    func saveProjectSpeakerAvatarPacks(projectURL: URL) throws {
        try SpeakerAvatarProjectAssetStore.save(
            configuration: subtitleStyleSettings
                .speakerAvatarProjectConfiguration,
            projectURL: projectURL
        )
    }

    func restoreProjectSpeakerAvatarPacks(projectURL: URL?) -> Int {
        do {
            try SpeakerAvatarCatalog.sharedStore
                .removeDeprecatedSingleImageResources()
        } catch {
            logAutomation(
                "speaker_avatar_legacy_resource_cleanup_failed",
                fields: [
                    "reason": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
        }
        let configuration = subtitleStyleSettings
            .speakerAvatarProjectConfiguration
        let result = projectURL.map {
            SpeakerAvatarProjectAssetStore.restore(
                configuration: configuration,
                projectURL: $0
            )
        } ?? SpeakerAvatarPackAvailability.repairingMissingPacks(
            in: configuration
        )
        subtitleStyleSettings.speakerAvatarProjectConfiguration =
            result.configuration
        if !result.missingCharacters.isEmpty {
            logAutomation(
                "speaker_avatar_pack_missing",
                fields: [
                    "missing_count": .int(result.missingCharacters.count),
                    "fallback_character": .string(
                        SpeakerAvatarBuiltInPacks.defaultCharacter.characterID
                    ),
                    "status": .string("fallback")
                ]
            )
        }
        return result.missingCharacters.count
    }
}
