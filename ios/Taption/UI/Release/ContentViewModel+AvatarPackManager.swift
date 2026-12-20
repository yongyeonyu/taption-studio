import Foundation
import TaptionAvatarPolicy

/// Narrow app bridge for the Avatar Packs popup (`AVTPCK1104`): constructs the
/// feature coordinator's dependencies from existing model seams and routes the
/// menu intent. State, image work, library operations and the `.taptionavatar`
/// codec live in `UI/Release/Features/AvatarPack/` and
/// `Core/Common/Utilities/SpeakerAvatarPackLibrary.swift`.
extension ContentViewModel {
    /// UI-test seam: a square sheet imported in place of the file picker.
    private static var automationAvatarSheetURL: URL? {
#if DEBUG
        guard let path = ProcessInfo.processInfo.environment["TAPTION_AVATAR_IMPORT_SHEET_PATH"],
              !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
#else
        return nil
#endif
    }

    func presentAvatarPackManager(importPack: Bool = false) {
        avatarPackManager.dependencies = AvatarPackManagerCoordinator.Dependencies(
            projectCharacters: { [weak self] in
                guard let self else { return [] }
                return Set(
                    self.subtitleStyleSettings.speakerAvatarProjectConfiguration.normalized
                        .speakerBehaviors.compactMap { behavior in
                            guard let character = behavior.character, character.isImported else { return nil }
                            return character
                        }
                )
            },
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            },
            automationSheetURL: Self.automationAvatarSheetURL
        )
        avatarPackManager.present(importPack: importPack)
        logAutomation("avatar_pack_manager_presented", fields: [
            "has_project": .bool(loadedAISSProjectURL != nil)
        ])
    }
}
