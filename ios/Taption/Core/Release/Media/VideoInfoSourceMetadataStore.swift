import AVFoundation
import Combine
import Foundation

/// One distinct source video used by the timeline, as the 영상 정보 popup
/// identifies it.
nonisolated struct VideoInfoUsedSourceReference: Equatable, Sendable {
    let key: String
    let url: URL?
}

/// Per-source extended metadata state for the multi-source popup.
/// `loading` is a real state on purpose: the row shows "Checking…" instead of
/// "Information not available" while the read is still in flight.
nonisolated enum VideoInfoSourceMetadataEntry: Equatable, Sendable {
    case loading
    case loaded(VideoFileExtendedMetadata)
}

/// Loads container/codec/bit-rate/audio metadata for the sources a
/// multi-source timeline uses.
///
/// Owner (build 38, 영상 정보): with two or more distinct sources the popup
/// switched to per-used-video sections, and those sections carried only the
/// facts the project clip model stores (duration, resolution, fps) — codec,
/// container, file size and audio disappeared. The project model has no codec
/// field, so the popup reads them from the files themselves, off the main
/// actor, and fills the rows when they arrive.
@MainActor
final class VideoInfoSourceMetadataStore: ObservableObject {
    @Published private(set) var entries: [String: VideoInfoSourceMetadataEntry] = [:]
    private var loadTasks: [String: Task<Void, Never>] = [:]

    /// Starts one load per not-yet-requested source. Idempotent: re-invoking it
    /// for the same references (SwiftUI re-render, clip list change) never
    /// restarts a load or drops a finished one.
    func load(_ references: [VideoInfoUsedSourceReference]) {
        for reference in references {
            guard entries[reference.key] == nil, let url = reference.url else { continue }
            entries[reference.key] = .loading
            let key = reference.key
            loadTasks[key] = Task { [weak self] in
                let details = await Self.extendedMetadata(for: url)
                guard !Task.isCancelled else { return }
                self?.entries[key] = .loaded(details)
                self?.loadTasks[key] = nil
            }
        }
    }

    func cancelPendingLoads() {
        for task in loadTasks.values {
            task.cancel()
        }
        loadTasks.removeAll()
    }

    /// `nonisolated` so the AVFoundation sweep runs off the main actor, exactly
    /// like the staged media-open load.
    private nonisolated static func extendedMetadata(for url: URL) async -> VideoFileExtendedMetadata {
        let didAccessSecurityScope = url.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let asset = AVURLAsset(url: url)
        let core = await VideoFileMetadata.loadCore(from: asset)
        let supplement = await VideoFileMetadata.loadSupplement(
            from: asset,
            fps: core.metadata.fps,
            hasVideoTrack: core.hasVideoTrack
        )
        return supplement.details
    }
}
