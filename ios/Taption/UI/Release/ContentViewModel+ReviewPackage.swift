import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit

/// Narrow app bridge for the Review Package (`REVPKG1104`): constructs the
/// feature coordinator's dependencies from existing model seams and routes the
/// menu intent. State, export, import and persistence live in
/// `UI/Release/Features/ReviewPackage/ReviewPackageCoordinator.swift` and
/// `Core/Common/Review/`.
extension ContentViewModel {
    /// Presents the popup for the loaded `.finalier` project, or its empty state
    /// when no saved project is open or the Help practice session is active.
    func presentReviewPackage() {
        reviewPackage.dependencies = ReviewPackageCoordinator.Dependencies(
            saveBeforeExport: { [weak self] _ in
                guard let self,
                      !self.isHelpPracticeSession,
                      await self.saveCurrentProjectAsFCPXMLForSaveAction(reason: "review_package_export")
                else { return nil }
                return self.loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
            },
            snapshot: { [weak self] in self?.reviewPackageSnapshot() },
            mediaFiles: { packageURL in await Self.reviewPackageMediaFiles(packageURL: packageURL) },
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            }
        )
        let packageURL = isHelpPracticeSession
            ? nil
            : loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
        let projectID = packageURL.flatMap { url -> UUID? in
            (try? FinalierPackage(url: url).readManifest())?.projectID
        }
        reviewPackage.present(
            packageURL: packageURL,
            projectID: projectID,
            emptyMessage: isHelpPracticeSession ? AppUIStrings.reviewPackageHelpPracticeMessage : nil
        )
        logAutomation("review_package_presented", fields: [
            "has_project": .bool(packageURL != nil && projectID != nil)
        ])
    }

    /// The in-memory, FPS-corrected, projected subtitles the exports already use,
    /// with the editor's live findings. Nil without a project frame rate.
    func reviewPackageSnapshot() -> ReviewPackageCoordinator.Snapshot? {
        guard let packageURL = loadedAISSProjectURL else { return nil }
        let fps = quantizationCorrectionFPS ?? videoState.normalizedFPS
        guard fps.isFinite, fps > 0 else { return nil }
        return ReviewPackageCoordinator.Snapshot(
            projectName: packageURL.deletingPathExtension().lastPathComponent,
            fps: fps,
            segments: correctedSubtitlesForCurrentFPS(),
            findings: subtitleLintFindings
        )
    }

    /// Media the saved timeline still references (deleted clips excluded) and
    /// that resolves to a readable file. Read from the package head, never from
    /// the live player.
    nonisolated static func reviewPackageMediaFiles(packageURL: URL) async -> [ReviewPackageMediaFile] {
        await Task.detached(priority: .userInitiated) {
            guard let opened = try? FinalierProjectStore.open(url: packageURL, materializesWorkingSet: false) else { return [] }
            let referenced = FinalierMediaInventory.referencedMediaIDs(
                clips: opened.decoded.timeline.clips.filter { !$0.isDeleted }
            )
            let fileManager = FileManager.default
            return opened.decoded.mediaCatalog.records.compactMap { record -> ReviewPackageMediaFile? in
                let key = record.mediaID.uuidString.lowercased()
                guard referenced.contains(key), !opened.unresolvedMediaIDs.contains(key),
                      let url = opened.mediaURLByID[key], fileManager.fileExists(atPath: url.path)
                else { return nil }
                let size = ((try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
                return ReviewPackageMediaFile(fileName: record.fileName, url: url, byteSize: size ?? record.byteSize)
            }
        }.value
    }
}
