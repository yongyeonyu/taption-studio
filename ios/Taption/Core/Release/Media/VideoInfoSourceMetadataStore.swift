import AVFoundation
import Combine
import Foundation

/// One distinct source video used by the timeline, as the 영상 정보 popup
/// identifies it.
///
/// `asset` is the runtime asset the editor already resolved for the source.
/// It is required, not an optimisation: a Photos-backed clip carries a
/// `ph://` `sourceURL` that `AVURLAsset` cannot open at all, so a URL-only
/// loader reads an empty asset and the popup prints "Information not
/// available" for a file whose metadata the app is already holding.
nonisolated struct VideoInfoUsedSourceReference: Equatable {
    let key: String
    let url: URL?
    let asset: AVAsset?

    init(key: String, url: URL?, asset: AVAsset? = nil) {
        self.key = key
        self.url = url
        self.asset = asset
    }
}

/// Per-source extended metadata state for the 영상 정보 popup.
/// `loading` is a real state on purpose: the row shows "Checking…" instead of
/// "Information not available" while the read is still in flight. `unavailable`
/// is equally deliberate — an unreadable source must name its reason in the log
/// instead of masquerading as a file that declares nothing.
nonisolated enum VideoInfoSourceMetadataEntry: Equatable, Sendable {
    case loading
    case loaded(VideoFileExtendedMetadata)
    case unavailable(reason: String)
}

/// Loads container/codec/bit-rate/audio metadata for the sources a timeline
/// uses, for both the single-source and the multi-source 영상 정보 popup.
///
/// Owner (build 39, device, 영상 정보 on a reopened project): resolution and fps
/// were the only filled rows — 비디오 코덱 read "알 수 없음" and every technical
/// and audio row read "정보 없음". `videoState.details` is filled only by the
/// media-open staged sweep (`startMetadataLoad`), which project open never runs:
/// the build-39 session log carries zero `media_metadata_load_stage` rows and a
/// `video_info_opened` row whose fields are all empty. The popup therefore reads
/// its own source metadata whenever the presentation carries none, off the main
/// actor, and fills the rows when it arrives.
@MainActor
final class VideoInfoSourceMetadataStore: ObservableObject {
    @Published private(set) var entries: [String: VideoInfoSourceMetadataEntry] = [:]
    private var loadTasks: [String: Task<Void, Never>] = [:]
    private var requestedReferences: [VideoInfoUsedSourceReference] = []
    private var didLogLoadDiagnostic = false
    private var reconciliationSnapshot: (([String: VideoInfoSourceMetadataEntry]) -> VideoInfoDiagnosticSnapshot)?
    private let log: (String, [String: AutomationLogValue]) -> Void

    /// Number of per-source counts the diagnostic row spells out before it
    /// stops, so a timeline with many sources cannot grow an unbounded field.
    static let diagnosticSourceDetailLimit = 8

    init(
        log: @escaping (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        }
    ) {
        self.log = log
    }

    /// Starts one load per not-yet-requested source. Idempotent: re-invoking it
    /// for the same references (SwiftUI re-render, clip list change) never
    /// restarts a load or drops a finished one.
    func load(
        _ references: [VideoInfoUsedSourceReference],
        reconciliationSnapshot: (([String: VideoInfoSourceMetadataEntry]) -> VideoInfoDiagnosticSnapshot)? = nil
    ) {
        if reconciliationSnapshot != nil {
            self.reconciliationSnapshot = reconciliationSnapshot
        }
        for reference in references {
            guard entries[reference.key] == nil else { continue }
            guard let asset = Self.metadataAsset(for: reference) else {
                entries[reference.key] = .unavailable(reason: Self.unreadableReason(for: reference))
                continue
            }
            entries[reference.key] = .loading
            let key = reference.key
            let url = reference.url
            loadTasks[key] = Task { [weak self] in
                // Stage 1 first, exactly like the media-open sweep: codec,
                // container and the pixel/colour fields publish immediately and
                // the rows the supplement owns say "Checking…" meanwhile.
                let core = await Self.coreMetadata(for: asset, url: url)
                guard !Task.isCancelled else { return }
                self?.entries[key] = .loaded(core.metadata.details)
                let details = await Self.extendedMetadata(
                    for: asset,
                    url: url,
                    fps: core.metadata.fps,
                    hasVideoTrack: core.hasVideoTrack
                )
                guard !Task.isCancelled else { return }
                self?.entries[key] = .loaded(details)
                self?.loadTasks[key] = nil
                self?.logLoadDiagnosticIfSettled()
            }
        }
        for reference in references where !requestedReferences.contains(where: { $0.key == reference.key }) {
            requestedReferences.append(reference)
        }
        logLoadDiagnosticIfSettled()
    }

    func cancelPendingLoads() {
        let cancelledKeys = Set(loadTasks.keys)
        for task in loadTasks.values {
            task.cancel()
        }
        for key in cancelledKeys {
            entries[key] = nil
        }
        loadTasks.removeAll()
        requestedReferences.removeAll()
        didLogLoadDiagnostic = false
        reconciliationSnapshot = nil
    }

    /// One bounded row per popup, emitted once every requested source has
    /// settled. A popup supplies `reconciliationSnapshot`, which promotes the
    /// row to `video_info_metadata_reconciled` and attaches the exact values it
    /// renders. Standalone store callers retain the lower-level load event.
    private func logLoadDiagnosticIfSettled() {
        guard !didLogLoadDiagnostic, !requestedReferences.isEmpty else { return }
        var perSourceResolvedFieldCounts: [Int] = []
        var loadedSourceCount = 0
        var unavailableSourceCount = 0
        var firstUnavailableReason: String?
        for reference in requestedReferences {
            switch entries[reference.key] {
            case .none, .loading:
                return
            case .loaded(let details):
                loadedSourceCount += 1
                perSourceResolvedFieldCounts.append(details.resolvedFieldCount)
            case .unavailable(let reason):
                unavailableSourceCount += 1
                perSourceResolvedFieldCounts.append(0)
                if firstUnavailableReason == nil {
                    firstUnavailableReason = reason
                }
            }
        }
        didLogLoadDiagnostic = true
        let status: String
        if unavailableSourceCount == 0 {
            status = "ok"
        } else if loadedSourceCount == 0 {
            status = "unavailable"
        } else {
            status = "partial"
        }
        var fields: [String: AutomationLogValue] = [
            "source_count": .int(requestedReferences.count),
            "loaded_source_count": .int(loadedSourceCount),
            "unavailable_source_count": .int(unavailableSourceCount),
            "resolved_field_count": .int(perSourceResolvedFieldCounts.reduce(0, +)),
            "per_source_resolved_field_counts": .string(
                Self.boundedCountList(perSourceResolvedFieldCounts)
            ),
            "runtime_asset_source_count": .int(requestedReferences.filter { $0.asset != nil }.count),
            "non_file_url_source_count": .int(
                requestedReferences.filter { $0.url.map { !$0.isFileURL } ?? true }.count
            ),
            "reason": .string(firstUnavailableReason ?? "ok"),
            "status": .string(status)
        ]
        let event: String
        if let snapshot = reconciliationSnapshot?(entries) {
            fields["metadata_status"] = .string(status == "ok" ? "resolved" : status)
            fields["displayed_row_count"] = .int(snapshot.displayedRows.count)
            fields["displayed_rows"] = .string(snapshot.encodedDisplayedRows)
            event = "video_info_metadata_reconciled"
        } else {
            event = "video_info_source_metadata_loaded"
        }
        log(event, fields)
    }

    private static func boundedCountList(_ counts: [Int]) -> String {
        let shown = counts.prefix(diagnosticSourceDetailLimit).map(String.init).joined(separator: ",")
        guard counts.count > diagnosticSourceDetailLimit else { return shown }
        return "\(shown),+\(counts.count - diagnosticSourceDetailLimit)"
    }

    /// The runtime asset when the editor already resolved one, otherwise the
    /// file the source names. A non-file URL without a runtime asset is
    /// unreadable and says so instead of producing an empty read.
    private static func metadataAsset(for reference: VideoInfoUsedSourceReference) -> AVAsset? {
        if let asset = reference.asset {
            return asset
        }
        guard let url = reference.url, url.isFileURL else { return nil }
        return CameraProxyVideoAsset.make(url: url)
    }

    private static func unreadableReason(for reference: VideoInfoUsedSourceReference) -> String {
        guard let url = reference.url else { return "no_source_url" }
        guard url.isFileURL else { return "non_file_source_url_without_runtime_asset" }
        return "unreadable_source"
    }

    /// `nonisolated` so the AVFoundation sweep runs off the main actor, exactly
    /// like the staged media-open load.
    private nonisolated static func coreMetadata(
        for asset: AVAsset,
        url: URL?
    ) async -> VideoFileCoreMetadataLoadResult {
        let scope = SecurityScopedSourceAccess(url: url)
        defer { scope.release() }
        return await VideoFileMetadata.loadCore(from: asset)
    }

    private nonisolated static func extendedMetadata(
        for asset: AVAsset,
        url: URL?,
        fps: Double,
        hasVideoTrack: Bool
    ) async -> VideoFileExtendedMetadata {
        let scope = SecurityScopedSourceAccess(url: url)
        defer { scope.release() }
        let supplement = await VideoFileMetadata.loadSupplement(
            from: asset,
            fps: fps,
            hasVideoTrack: hasVideoTrack
        )
        return supplement.details
    }
}

/// Security-scoped lease for a file the user picked from Files. Photos runtime
/// assets and non-file references need none, so the lease is a no-op for them.
private nonisolated struct SecurityScopedSourceAccess {
    private let url: URL?
    private let didAccess: Bool

    init(url: URL?) {
        guard let url, url.isFileURL else {
            self.url = nil
            self.didAccess = false
            return
        }
        self.url = url
        self.didAccess = url.startAccessingSecurityScopedResource()
    }

    func release() {
        guard didAccess, let url else { return }
        url.stopAccessingSecurityScopedResource()
    }
}

extension VideoInfoSourceMetadataStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \VideoInfoSourceMetadataStore.entries,
            \VideoInfoSourceMetadataStore._entries
        ]
    }
}
