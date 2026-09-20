import AVFoundation
import Foundation

/// Owns the mutable runtime lifecycle for one audio-enhancement feature
/// session. `ContentViewModel` routes intents and publishes presentation only;
/// it no longer owns the task, cancellation token, derivative source identity,
/// or engine state machine.
@MainActor
final class AudioEnhancementSessionOwner {
    let featureCoordinator: AudioEnhancementFeatureCoordinator
    let runCoordinator: AudioEnhancementRunCoordinator

    var runToken: AudioEnhancementRunToken?
    var task: Task<Void, Never>?
    var previewTask: Task<Void, Never>?
    var vadStartTask: Task<Void, Never>?
    var sourceIdentity: AudioEnhancementAssetStore.SourceIdentity?
    var sourceMediaURL: URL?
    var originalAsset: AVAsset?
    var photoLibrarySourceAudioURL: URL?

    init(
        featureCoordinator: AudioEnhancementFeatureCoordinator? = nil,
        runCoordinator: AudioEnhancementRunCoordinator? = nil
    ) {
        self.featureCoordinator = featureCoordinator ?? AudioEnhancementFeatureCoordinator(preferences: .standard)
        self.runCoordinator = runCoordinator ?? AudioEnhancementRunCoordinator()
    }

    func cancelRuntime() {
        previewTask?.cancel()
        previewTask = nil
        vadStartTask?.cancel()
        vadStartTask = nil
        runToken?.cancel()
        task?.cancel()
        runToken = nil
        task = nil
    }
}
