import Foundation

/// Narrow app bridge for the Media Manager (`MEDMGR1104`): constructs the
/// feature coordinator's dependencies from existing model seams and routes the
/// Project menu intent. State, cancellation and every store call live in
/// `UI/Release/Features/FinalierMedia/FinalierMediaManagerCoordinator.swift`.
extension ContentViewModel {
    /// Presents the popup for the loaded `.finalier` project, or its empty state
    /// when no saved project is open.
    func presentFinalierMediaManager(copyMedia: Bool = false) {
        finalierMediaManager.dependencies = FinalierMediaManagerCoordinator.Dependencies(
            probe: { url in await Self.probeFinalierMedia(at: url) },
            projectChanged: { [weak self] packageURL in
                self?.reopenFinalierProjectAfterMediaChange(packageURL)
            },
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            },
            saveBeforeChange: { [weak self] _ in
                guard let self,
                      await self.saveCurrentProjectAsFCPXMLForSaveAction(reason: "media_manager_change")
                else { return nil }
                return self.loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
            }
        )
        let packageURL = loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
        finalierMediaManager.present(packageURL: packageURL, copyMedia: copyMedia)
        logAutomation("finalier_media_manager_presented", fields: [
            "has_project": .bool(packageURL != nil)
        ])
    }
}
