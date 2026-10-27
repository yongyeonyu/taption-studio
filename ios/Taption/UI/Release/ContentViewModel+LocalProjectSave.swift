import Foundation

extension ContentViewModel {
    var canSaveLocalProjectSnapshot: Bool {
        // The stored list, not the drawn one: this asks whether the project has
        // anything worth saving, and a subtitle hidden with its clip is still
        // saved and still comes back with it.
        !correctedStoredSubtitlesForCurrentFPS().isEmpty
            || selectedVideoURL != nil
            || selectedPhotoLibraryVideoIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            || videoState.totalFrames > 0
    }

    var localProjectNameCandidate: String {
        // The captured primary media title (the VIDEO's name) is preferred so a
        // saved project is named after its video — including Photos-album videos,
        // whose `selectedVideoURL` is a `ph://` identifier URL that would
        // otherwise yield encoded gibberish (owner: album videos must save by
        // video name too). `selectedVideoURL` is only used as a name when it is a
        // real file URL, never a `ph://` source, and `videoState.sourceName` (the
        // "N clips" multiclip label) stays the last resort before "Untitled".
        let primaryMedia = primaryMediaDisplayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedVideoName = selectedVideoURL?.isFileURL == true
            ? (selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "")
            : ""
        let candidates = [
            loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
            primaryMedia,
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedVideoName,
            videoState.sourceName.isEmpty
                ? ""
                : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
            "Untitled Project"
        ]
        return candidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Untitled Project"
    }
}
