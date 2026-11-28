import AVFoundation
import Foundation
import FinalierProjectFormatKit
import TaptionCoreEngine
import FinalierPackageIO

/// Visible state of the Relink / Consolidate flow for the open `.finalier`
/// project. Published on the main actor before any file work starts and after
/// every outcome; the view only renders it.
nonisolated struct FinalierMediaRelinkRequest: Equatable, Sendable {
    let packageURL: URL
    var items: [FinalierUnresolvedMedia]
    var isWorking = false
    var workingMessage: String?
    /// Last outcome or rejection, already localized-source English (the view
    /// passes it through the catalog).
    var message: String?
    var messageReplacements: [String: String] = [:]
}

extension ContentViewModel {
    /// Called by the open path with the records the open could not resolve.
    /// Publishes the request synchronously; nothing is touched on disk.
    func presentFinalierMediaRelink(_ unresolved: [FinalierUnresolvedMedia], packageURL: URL) {
        guard !unresolved.isEmpty else {
            finalierMediaRelinkRequest = nil
            return
        }
        finalierMediaRelinkRequest = FinalierMediaRelinkRequest(packageURL: packageURL, items: unresolved)
    }

    func dismissFinalierMediaRelink() {
        guard finalierMediaRelinkRequest?.isWorking != true else { return }
        finalierMediaRelinkRequest = nil
    }

    /// Reconnects one record to `replacement`. The replacement is accepted only
    /// when its duration frames and rational FPS equal the record's; the result
    /// is one new generation touching `media.json` only, then the project is
    /// reopened from that generation so the editor sees the file.
    func relinkFinalierMedia(mediaID: UUID, to replacement: URL) async {
        guard var request = finalierMediaRelinkRequest, !request.isWorking else { return }
        request.isWorking = true
        request.workingMessage = AppUIStrings.finalierMediaRelinkWorkingMessage
        request.message = nil
        request.messageReplacements = [:]
        finalierMediaRelinkRequest = request
        let packageURL = request.packageURL
        let didAccess = replacement.startAccessingSecurityScopedResource()
        defer { if didAccess { replacement.stopAccessingSecurityScopedResource() } }
        let probe = await Self.probeFinalierMedia(at: replacement)
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                try FinalierProjectStore.relinkMedia(
                    packageURL: packageURL, mediaID: mediaID, to: replacement, probe: probe
                )
            }
        }.value
        guard var current = finalierMediaRelinkRequest, current.packageURL == packageURL else { return }
        current.isWorking = false
        current.workingMessage = nil
        switch result {
        case .success(let relinked):
            current.items.removeAll { $0.mediaID == mediaID }
            if let warning = relinked.warnings.first {
                current.message = warning == .dimensionsDiffer
                    ? AppUIStrings.finalierMediaRelinkWarningDimensionsMessage
                    : AppUIStrings.finalierMediaRelinkWarningContentMessage
            } else {
                current.message = AppUIStrings.finalierMediaRelinkDoneMessage
            }
            logAutomation("finalier_media_relinked", fields: [
                "media_id": .string(mediaID.uuidString.lowercased()),
                "generation": .int(relinked.outcome.generation.sequence),
                "warnings": .int(relinked.warnings.count)
            ])
            finalierMediaRelinkRequest = current.items.isEmpty && current.message == AppUIStrings.finalierMediaRelinkDoneMessage
                ? nil : current
            reopenFinalierProjectAfterMediaChange(packageURL)
        case .failure(let error):
            (current.message, current.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
            finalierMediaRelinkRequest = current
            logAutomation("finalier_media_relink_rejected", fields: [
                "media_id": .string(mediaID.uuidString.lowercased()),
                "reason": .string(String(describing: error))
            ])
        }
    }

    /// Copies every resolvable external original into the package and publishes
    /// one generation flipping them to managed. Originals are untouched.
    func consolidateFinalierMedia() async {
        guard var request = finalierMediaRelinkRequest, !request.isWorking else { return }
        request.isWorking = true
        request.workingMessage = AppUIStrings.finalierMediaConsolidateWorkingMessage
        request.messageReplacements = ["{current}": "0", "{total}": "?"]
        request.message = nil
        finalierMediaRelinkRequest = request
        let packageURL = request.packageURL
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                try FinalierProjectStore.consolidateMedia(packageURL: packageURL, progress: { completed, total in
                    Task { @MainActor in
                        guard var live = self.finalierMediaRelinkRequest, live.isWorking else { return }
                        live.messageReplacements = ["{current}": String(completed), "{total}": String(total)]
                        self.finalierMediaRelinkRequest = live
                    }
                })
            }
        }.value
        guard var current = finalierMediaRelinkRequest, current.packageURL == packageURL else { return }
        current.isWorking = false
        current.workingMessage = nil
        current.messageReplacements = [:]
        switch result {
        case .success(let outcome):
            current.message = AppUIStrings.finalierMediaConsolidateDoneMessage
            finalierMediaRelinkRequest = current.items.isEmpty ? nil : current
            logAutomation("finalier_media_consolidated", fields: [
                "generation": .int(outcome.generation.sequence)
            ])
            reopenFinalierProjectAfterMediaChange(packageURL)
        case .failure(let error):
            (current.message, current.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
            finalierMediaRelinkRequest = current
            logAutomation("finalier_media_consolidate_failed", fields: [
                "reason": .string(String(describing: error))
            ])
        }
    }

    /// The new generation changed only `media.json`; reopening it is the one
    /// path that re-resolves media URLs for the editor. Only the currently loaded
    /// package is reopened; the relink sheet state is preserved across the reopen.
    /// Also the Media Manager's reopen hook (`ContentViewModel+FinalierMediaManager`).
    func reopenFinalierProjectAfterMediaChange(_ packageURL: URL) {
        guard let loaded = loadedAISSProjectURL,
              loaded.standardizedFileURL.path == packageURL.standardizedFileURL.path
        else { return }
        let preserved = finalierMediaRelinkRequest
        loadFinalierProject(from: packageURL)
        if let preserved, let fresh = finalierMediaRelinkRequest {
            // The reopen recomputed the unresolved list; keep the outcome message.
            finalierMediaRelinkRequest = FinalierMediaRelinkRequest(
                packageURL: fresh.packageURL, items: fresh.items,
                message: preserved.message, messageReplacements: preserved.messageReplacements
            )
        } else if let preserved, preserved.message != nil, finalierMediaRelinkRequest == nil {
            statusMessage = preserved.message ?? statusMessage
        }
    }

    /// Duration frames and rational FPS of a candidate file, read the way the
    /// import path records them; `.noVideoTrack` for a readable audio-only file
    /// (`MEDFIX1128`); nil when the file cannot be read.
    nonisolated static func probeFinalierMedia(at url: URL) async -> FinalierMediaProbe? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.isNumeric,
              let videoTracks = try? await asset.loadTracks(withMediaType: .video)
        else { return nil }
        guard let track = videoTracks.first else {
            let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
            return audioTracks.isEmpty ? nil : .noVideoTrack
        }
        guard let (nominalFrameRate, naturalSize) = try? await track.load(.nominalFrameRate, .naturalSize),
              nominalFrameRate > 0
        else { return nil }
        let fps = FrameTimeQuantizer.normalizeFPS(Double(nominalFrameRate))
        let rate = FrameTimeQuantizer.rate(for: fps)
        let seconds = CMTimeGetSeconds(duration)
        return FinalierMediaProbe(
            durationFrames: FrameTimeQuantizer.frame(for: seconds, fps: fps, mode: .nearest),
            fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator),
            width: Int(naturalSize.width.rounded()),
            height: Int(naturalSize.height.rounded())
        )
    }
}
