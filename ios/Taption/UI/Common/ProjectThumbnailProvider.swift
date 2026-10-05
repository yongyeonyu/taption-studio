import AVFoundation
import SwiftUI
import UIKit

nonisolated enum ProjectThumbnailStripPolicy {
    static let defaultCount = 10

    /// Samples the midpoint of each equal-duration bin. This keeps the ten
    /// images evenly distributed while avoiding the commonly blank first and
    /// final decoded frames.
    static func sampleFractions(count: Int = defaultCount) -> [Double] {
        guard count > 0 else { return [] }
        let denominator = Double(count)
        return (0..<count).map { (Double($0) + 0.5) / denominator }
    }
}

nonisolated enum ProjectThumbnailPosterFramePolicy {
    /// A recent project with no saved edit position previews the actual first
    /// video frame. The old 0.1-second fallback skipped the opening image and
    /// made otherwise-valid recent projects look unrelated to their source.
    static func requestedSeconds(frame: Int?, nominalFPS: Double?) -> Double {
        guard let frame, frame > 0,
              let nominalFPS,
              nominalFPS.isFinite,
              nominalFPS > 0 else {
            return 0
        }
        return FrameTimeQuantizer.time(for: frame, fps: nominalFPS)
    }
}

/// Lazy, bounded, cached poster-frame provider for the project browser cards.
///
/// A single poster frame is decoded per linked video path via
/// `AVAssetImageGenerator` (bounded `maximumSize`, tolerant seek near t=0) and
/// cached in an `NSCache` keyed by the video path. Generation is coalesced so
/// concurrent cards asking for the same path share one decode. Nothing is
/// decoded synchronously during a SwiftUI body evaluation — cards only ever
/// read the cache synchronously and kick off an async `.task` on appear.
@MainActor
final class ProjectThumbnailProvider {
    static let shared = ProjectThumbnailProvider()

    /// Bounded poster size. Small enough to decode cheaply, large enough to look
    /// crisp in the ~46x30 card slot on a 3x display. `nonisolated` so the
    /// off-actor `generatePoster` may read it without a main-actor hop.
    nonisolated static let posterSize = CGSize(width: 144, height: 81)

    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]
    private var posterFileGenerations: [String: UInt64] = [:]
    private final class ThumbnailStripBox: NSObject {
        let images: [UIImage?]

        init(images: [UIImage?]) {
            self.images = images
        }
    }
    private let stripCache = NSCache<NSString, ThumbnailStripBox>()
    private var stripInFlight: [String: Task<[UIImage?], Never>] = [:]

    private init() {
        cache.countLimit = 64
        stripCache.countLimit = 24
        applyLiveCostLimits()
    }

    /// Synchronous cache peek — safe to call from a view body / `.task` prologue.
    func cachedThumbnail(forVideoPath path: String, frame: Int?) -> UIImage? {
        applyLiveCostLimits()
        return cache.object(
            forKey: Self.cacheKey(path: path, frame: frame) as NSString
        )
    }

    /// Returns the cached poster frame, generating (and caching) it off the main
    /// actor on first request. Returns `nil` when the media is absent/unreadable
    /// or generation fails — callers then fall back to the document icon.
    func thumbnail(forVideoPath path: String, frame: Int?) async -> UIImage? {
        applyLiveCostLimits()
        let cacheKey = Self.cacheKey(path: path, frame: frame)
        if let cached = cache.object(forKey: cacheKey as NSString) {
            return cached
        }
        if let existing = inFlight[cacheKey] {
            return await existing.value
        }
        let task = Task<UIImage?, Never> {
            await Self.generatePoster(forVideoPath: path, frame: frame)
        }
        inFlight[cacheKey] = task
        let image = await task.value
        inFlight[cacheKey] = nil
        if let image {
            storePoster(image, forKey: cacheKey)
        }
        return image
    }

    /// Synchronous cache peek for a committed poster JPEG file.
    func cachedThumbnail(forPosterImagePath path: String) -> UIImage? {
        applyLiveCostLimits()
        return cache.object(
            forKey: Self.posterFileCacheKey(path: path) as NSString
        )
    }

    /// Loads a committed edit-point poster JPEG (`HomeProjectPosterStore`)
    /// off the main actor. The cache key includes the file's mtime so an
    /// exit-time re-commit at the same frame is never served stale.
    func thumbnail(forPosterImagePath path: String) async -> UIImage? {
        applyLiveCostLimits()
        let cacheKey = Self.posterFileCacheKey(path: path)
        if let cached = cache.object(forKey: cacheKey as NSString) {
            return cached
        }
        if let existing = inFlight[cacheKey] {
            return await existing.value
        }
        let task = Task<UIImage?, Never> {
            await Self.loadPosterImageFile(path: path)
        }
        let generation = posterFileGenerations[cacheKey, default: 0]
        inFlight[cacheKey] = task
        let image = await task.value
        guard posterFileGenerations[cacheKey, default: 0] == generation else {
            return nil
        }
        inFlight[cacheKey] = nil
        if let image {
            storePoster(image, forKey: cacheKey)
        }
        return image
    }

    func invalidatePosterImage(at path: String) {
        guard !path.isEmpty else { return }
        let cacheKey = Self.posterFileCacheKey(path: path)
        posterFileGenerations[cacheKey, default: 0] &+= 1
        inFlight.removeValue(forKey: cacheKey)?.cancel()
        cache.removeObject(forKey: cacheKey as NSString)
    }

    func cachedThumbnail(forPhotoLibraryIdentifier identifier: String, frame: Int?) -> UIImage? {
        applyLiveCostLimits()
        return cache.object(
            forKey: Self.photoCacheKey(
                identifier: identifier,
                frame: frame
            ) as NSString
        )
    }

    func thumbnail(forPhotoLibraryIdentifier identifier: String, frame: Int?) async -> UIImage? {
        applyLiveCostLimits()
        let cacheKey = Self.photoCacheKey(identifier: identifier, frame: frame)
        if let cached = cache.object(forKey: cacheKey as NSString) {
            return cached
        }
        if let existing = inFlight[cacheKey] {
            return await existing.value
        }
        let task = Task<UIImage?, Never> {
            guard let playbackAsset = try? await PhotoLibraryVideoPlaybackPipeline.load(
                localIdentifier: identifier
            ) else {
                return nil
            }
            return await Self.generatePoster(for: playbackAsset.asset, frame: frame)
        }
        inFlight[cacheKey] = task
        let image = await task.value
        inFlight[cacheKey] = nil
        if let image {
            storePoster(image, forKey: cacheKey)
        }
        return image
    }

    func cachedThumbnailStrip(forVideoPath path: String) -> [UIImage?]? {
        applyLiveCostLimits()
        return stripCache.object(
            forKey: Self.stripCacheKey(path: path) as NSString
        )?.images
    }

    func thumbnailStrip(forVideoPath path: String) async -> [UIImage?] {
        applyLiveCostLimits()
        let cacheKey = Self.stripCacheKey(path: path)
        if let cached = stripCache.object(forKey: cacheKey as NSString) {
            return cached.images
        }
        if let existing = stripInFlight[cacheKey] {
            return await existing.value
        }
        let task = Task<[UIImage?], Never> {
            await Self.generateThumbnailStrip(forVideoPath: path)
        }
        stripInFlight[cacheKey] = task
        let images = await task.value
        stripInFlight[cacheKey] = nil
        storeStrip(images, forKey: cacheKey)
        return images
    }

    func cachedThumbnailStrip(forPhotoLibraryIdentifier identifier: String) -> [UIImage?]? {
        applyLiveCostLimits()
        return stripCache.object(
            forKey: Self.photoStripCacheKey(identifier: identifier) as NSString
        )?.images
    }

    func thumbnailStrip(forPhotoLibraryIdentifier identifier: String) async -> [UIImage?] {
        applyLiveCostLimits()
        let cacheKey = Self.photoStripCacheKey(identifier: identifier)
        if let cached = stripCache.object(forKey: cacheKey as NSString) {
            return cached.images
        }
        if let existing = stripInFlight[cacheKey] {
            return await existing.value
        }
        let task = Task<[UIImage?], Never> {
            guard let playbackAsset = try? await PhotoLibraryVideoPlaybackPipeline.load(
                localIdentifier: identifier
            ) else {
                return Array(
                    repeating: nil,
                    count: ProjectThumbnailStripPolicy.defaultCount
                )
            }
            return await Self.generateThumbnailStrip(for: playbackAsset.asset)
        }
        stripInFlight[cacheKey] = task
        let images = await task.value
        stripInFlight[cacheKey] = nil
        storeStrip(images, forKey: cacheKey)
        return images
    }

    private func applyLiveCostLimits() {
        let posterLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewPosters
        )
        let stripLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewStrips
        )
        cache.totalCostLimit = max(1, posterLimit)
        stripCache.totalCostLimit = max(1, stripLimit)
        if posterLimit == 0 {
            cache.removeAllObjects()
        }
        if stripLimit == 0 {
            stripCache.removeAllObjects()
        }
    }

    /// Called by the app-wide cache registry whenever the live byte cap drops.
    /// The currently displayed UIImage remains retained by its view; this only
    /// constrains inactive browser entries.
    func applyAdaptiveCacheBudget(_ level: AdaptiveCacheSheddingLevel) {
        switch level {
        case .none:
            cache.countLimit = 64
            stripCache.countLimit = 24
        case .trimHalf:
            cache.countLimit = 32
            stripCache.countLimit = 12
        case .purgeAll:
            cache.removeAllObjects()
            stripCache.removeAllObjects()
        }
        applyLiveCostLimits()
    }

    private func storePoster(_ image: UIImage, forKey key: String) {
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewPosters
        )
        let cost = Self.imageByteCount(image)
        guard byteLimit > 0, cost <= byteLimit else { return }
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    private func storeStrip(_ images: [UIImage?], forKey key: String) {
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewStrips
        )
        let cost = images.reduce(0) { partial, image in
            partial + (image.map(Self.imageByteCount) ?? 0)
        }
        guard byteLimit > 0, cost <= byteLimit else { return }
        stripCache.setObject(
            ThumbnailStripBox(images: images),
            forKey: key as NSString,
            cost: cost
        )
    }

    private static func imageByteCount(_ image: UIImage) -> Int {
        if let cgImage = image.cgImage {
            return cgImage.bytesPerRow * cgImage.height
        }
        let scale = max(1, image.scale)
        return max(
            1,
            Int((image.size.width * scale).rounded(.up))
                * Int((image.size.height * scale).rounded(.up))
                * 4
        )
    }

    nonisolated private static func cacheKey(path: String, frame: Int?) -> String {
        "file|\(path)|frame=\(max(0, frame ?? 0))"
    }

    nonisolated private static func posterFileCacheKey(path: String) -> String {
        let mtime = (try? FileManager.default.attributesOfItem(atPath: path))?[
            .modificationDate
        ] as? Date
        let mtimeMS = Int64(((mtime?.timeIntervalSince1970) ?? 0) * 1000)
        return "posterfile|\(path)|mtime=\(mtimeMS)"
    }

    /// Reads a committed poster JPEG from disk. `nonisolated` so the file read
    /// and decode run off the main actor. Fail-closed: any problem returns
    /// `nil` and the caller falls through to the live-media decode chain.
    nonisolated private static func loadPosterImageFile(path: String) async -> UIImage? {
        guard !path.isEmpty,
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let image = UIImage(data: data) else {
            return nil
        }
        return image
    }

    nonisolated private static func photoCacheKey(identifier: String, frame: Int?) -> String {
        "photos|\(identifier)|frame=\(max(0, frame ?? 0))"
    }

    nonisolated private static func stripCacheKey(path: String) -> String {
        "strip|file|\(path)"
    }

    nonisolated private static func photoStripCacheKey(identifier: String) -> String {
        "strip|photos|\(identifier)"
    }

    /// Decodes a single poster frame. `nonisolated` so the AVFoundation work runs
    /// off the main actor. Returns `nil` on any failure (missing file, no video
    /// track, decode error).
    nonisolated private static func generatePoster(
        forVideoPath path: String,
        frame: Int?
    ) async -> UIImage? {
        guard !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        let asset = AVURLAsset(url: url)
        return await generatePoster(for: asset, frame: frame)
    }

    nonisolated private static func generatePoster(
        for asset: AVAsset,
        frame: Int?
    ) async -> UIImage? {
        let nominalFPS: Double?
        if let tracks = try? await asset.loadTracks(withMediaType: .video),
           let track = tracks.first,
           let nominalFrameRate = try? await track.load(.nominalFrameRate) {
            nominalFPS = Double(nominalFrameRate)
        } else {
            nominalFPS = nil
        }
        let requestedSeconds = ProjectThumbnailPosterFramePolicy.requestedSeconds(
            frame: frame,
            nominalFPS: nominalFPS
        )
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = posterSize
        // A missing saved position means "first screen", so request time zero
        // exactly. Persisted edit points keep the tolerant decode used by the
        // existing low-cost Home-card path.
        let tolerance = frame == nil || frame == 0
            ? CMTime.zero
            : FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let duration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? requestedSeconds
        let latestUsableTime = max(0, duration - 0.1)
        let time = FrameTimeQuantizer.cmTime(
            seconds: min(max(0, requestedSeconds), latestUsableTime),
            preferredTimescale: 600
        )
        do {
            let cgImage = try await generator.image(at: time).image
            return UIImage(cgImage: cgImage)
        } catch {
            return nil
        }
    }

    nonisolated private static func generateThumbnailStrip(
        forVideoPath path: String
    ) async -> [UIImage?] {
        guard !path.isEmpty else {
            return Array(repeating: nil, count: ProjectThumbnailStripPolicy.defaultCount)
        }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return Array(repeating: nil, count: ProjectThumbnailStripPolicy.defaultCount)
        }
        return await generateThumbnailStrip(for: AVURLAsset(url: url))
    }

    nonisolated private static func generateThumbnailStrip(
        for asset: AVAsset
    ) async -> [UIImage?] {
        let fractions = ProjectThumbnailStripPolicy.sampleFractions()
        guard let durationTime = try? await asset.load(.duration) else {
            return Array(repeating: nil, count: fractions.count)
        }
        let duration = FrameTimeQuantizer.seconds(from: durationTime)
        guard duration.isFinite, duration > 0 else {
            return Array(repeating: nil, count: fractions.count)
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = posterSize
        let binDuration = duration / Double(max(1, fractions.count))
        let toleranceSeconds = min(1, max(0.05, binDuration * 0.45))
        let tolerance = FrameTimeQuantizer.cmTime(
            seconds: toleranceSeconds,
            preferredTimescale: 600
        )
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var images: [UIImage?] = []
        images.reserveCapacity(fractions.count)
        for fraction in fractions {
            guard !Task.isCancelled else {
                images.append(contentsOf: repeatElement(nil, count: fractions.count - images.count))
                break
            }
            let requestedSeconds = min(
                max(0, duration * fraction),
                max(0, duration - (1.0 / 600.0))
            )
            let requestedTime = FrameTimeQuantizer.cmTime(
                seconds: requestedSeconds,
                preferredTimescale: 600
            )
            if let result = try? await generator.image(at: requestedTime) {
                images.append(UIImage(cgImage: result.image))
            } else {
                images.append(nil)
            }
        }
        return images
    }
}

/// Best-effort resolver for a project's linked video file path, read from the
/// project's `<name>.assets/taption-project.json` sidecar (the app-only project
/// state). Only local, currently-readable `file://` sources are returned;
/// Photos (`ph://`) sources and missing files resolve to `nil` (card shows the
/// document icon). Results are cached by project path + modification time so the
/// SwiftUI `projectBrowserEntries` computed var never re-reads disk on every
/// body evaluation.
nonisolated struct ProjectBrowserMediaDescriptor: Equatable, Sendable {
    let videoPath: String?
    let photoLibraryIdentifier: String?
    let posterFrame: Int?
}

nonisolated enum ProjectBrowserVideoPathResolver {
    /// Sentinel stored for a negative (no usable video) resolution so repeated
    /// lookups stay off disk.
    private final class DescriptorBox: NSObject {
        let value: ProjectBrowserMediaDescriptor

        init(_ value: ProjectBrowserMediaDescriptor) {
            self.value = value
        }
    }

    private static let cache = NSCache<NSString, DescriptorBox>()

    static func applyAdaptiveCacheBudget(_ level: AdaptiveCacheSheddingLevel) {
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewDescriptors
        )
        cache.totalCostLimit = max(1, byteLimit)
        switch level {
        case .none:
            cache.countLimit = 256
        case .trimHalf:
            cache.countLimit = 64
        case .purgeAll:
            cache.removeAllObjects()
        }
        if byteLimit == 0 {
            cache.removeAllObjects()
        }
    }

    private struct SidecarClipsProbe: Decodable {
        struct Clip: Decodable {
            let sourceURL: String?
        }
        struct EditEnvironment: Decodable {
            struct Editor: Decodable {
                let lastPlayheadFrame: Int?
                enum CodingKeys: String, CodingKey {
                    case lastPlayheadFrame = "last_playhead_frame"
                }
            }
            struct Media: Decodable {
                let photoLibraryIdentifier: String?
                enum CodingKeys: String, CodingKey {
                    case photoLibraryIdentifier = "photo_library_identifier"
                }
            }
            let editor: Editor?
            let media: Media?
        }
        let clips: [Clip]
        let editEnvironment: EditEnvironment?
        enum CodingKeys: String, CodingKey {
            case clips = "project_graph_clips"
            case editEnvironment = "edit_environment"
        }
    }

    static func resolveMediaDescriptor(
        forProjectAt projectPath: String,
        modifiedAt: Date
    ) -> ProjectBrowserMediaDescriptor {
        applyAdaptiveCacheBudget(
            AdaptiveResourceGovernor.shared.currentBudget.cacheSheddingLevel
        )
        let keyString = "\(projectPath)|\(Int64(modifiedAt.timeIntervalSince1970 * 1000))"
        let key = keyString as NSString
        if let cached = cache.object(forKey: key) {
            return cached.value
        }
        let resolved = readMediaDescriptor(forProjectAt: projectPath)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .previewDescriptors
        )
        let cost = descriptorByteCost(resolved, cacheKey: keyString)
        if byteLimit > 0, cost <= byteLimit {
            cache.setObject(DescriptorBox(resolved), forKey: key, cost: cost)
        }
        return resolved
    }

    private static func descriptorByteCost(
        _ descriptor: ProjectBrowserMediaDescriptor,
        cacheKey: String
    ) -> Int {
        192 + cacheKey.utf8.count
            + (descriptor.videoPath?.utf8.count ?? 0)
            + (descriptor.photoLibraryIdentifier?.utf8.count ?? 0)
    }

    private static func readMediaDescriptor(
        forProjectAt projectPath: String
    ) -> ProjectBrowserMediaDescriptor {
        let projectURL = URL(fileURLWithPath: projectPath)
        let sidecarURL = TaptionFCPXMLProjectWriter.sidecarURL(
            for: projectURL
        )
        var posterFrame: Int?
        var persistedPhotoIdentifier: String?
        if let data = try? Data(contentsOf: sidecarURL),
           let probe = try? JSONDecoder().decode(SidecarClipsProbe.self, from: data) {
            posterFrame = probe.editEnvironment?.editor?.lastPlayheadFrame
            persistedPhotoIdentifier = probe.editEnvironment?.media?.photoLibraryIdentifier
            for clip in probe.clips {
                guard let raw = clip.sourceURL else {
                    continue
                }
                if let descriptor = descriptor(
                    sourceReference: raw,
                    persistedPhotoIdentifier: persistedPhotoIdentifier,
                    posterFrame: posterFrame,
                    projectURL: projectURL
                ) {
                    return descriptor
                }
            }
            if let persistedPhotoIdentifier = persistedPhotoIdentifier?.trimmingCharacters(
                in: .whitespacesAndNewlines
            ), !persistedPhotoIdentifier.isEmpty {
                return ProjectBrowserMediaDescriptor(
                    videoPath: nil,
                    photoLibraryIdentifier: persistedPhotoIdentifier,
                    posterFrame: posterFrame
                )
            }
        }

        // Older/recovered recent projects may have no Taption sidecar even
        // though the FCPXML spine still owns a valid <asset uid>. Recover that
        // canonical source before showing a document placeholder. With no
        // sidecar edit position, posterFrame remains nil and the provider above
        // requests the exact first frame.
        if projectURL.pathExtension.lowercased() == "fcpxml",
           let xml = try? String(contentsOf: projectURL, encoding: .utf8) {
            for raw in FinalCutProjectImport.parse(xml).assetSources.values {
                if let descriptor = descriptor(
                    sourceReference: raw,
                    persistedPhotoIdentifier: nil,
                    posterFrame: posterFrame,
                    projectURL: projectURL
                ) {
                    return descriptor
                }
            }
        }

        return ProjectBrowserMediaDescriptor(
            videoPath: nil,
            photoLibraryIdentifier: persistedPhotoIdentifier,
            posterFrame: posterFrame
        )
    }

    private static func descriptor(
        sourceReference: String,
        persistedPhotoIdentifier: String?,
        posterFrame: Int?,
        projectURL: URL
    ) -> ProjectBrowserMediaDescriptor? {
        if let photoIdentifier = photoLibraryIdentifier(
            persistedIdentifier: persistedPhotoIdentifier,
            sourceReference: sourceReference
        ) {
            return ProjectBrowserMediaDescriptor(
                videoPath: nil,
                photoLibraryIdentifier: photoIdentifier,
                posterFrame: posterFrame
            )
        }
        guard let path = accessibleVideoPath(
            sourceReference: sourceReference,
            projectURL: projectURL
        ) else { return nil }
        return ProjectBrowserMediaDescriptor(
            videoPath: path,
            photoLibraryIdentifier: nil,
            posterFrame: posterFrame
        )
    }

    static func photoLibraryIdentifier(
        persistedIdentifier: String?,
        sourceReference: String?
    ) -> String? {
        if let persistedIdentifier = persistedIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !persistedIdentifier.isEmpty {
            return persistedIdentifier
        }
        guard let sourceReference,
              sourceReference.lowercased().hasPrefix("ph://") else {
            return nil
        }
        return PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(
            from: sourceReference
        ).last
    }

    static func accessibleVideoPath(
        sourceReference: String,
        projectURL: URL,
        documentsURL: URL? = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first,
        bundleURL: URL = Bundle.main.bundleURL,
        fileManager: FileManager = .default
    ) -> String? {
        let sourceURL: URL
        if let parsed = URL(string: sourceReference), parsed.isFileURL {
            sourceURL = parsed
        } else if sourceReference.hasPrefix("/") {
            sourceURL = URL(fileURLWithPath: sourceReference)
        } else {
            sourceURL = projectURL.deletingLastPathComponent()
                .appendingPathComponent(sourceReference)
        }
        let sourcePath = sourceURL.standardizedFileURL.path
        if fileManager.fileExists(atPath: sourcePath) {
            return sourcePath
        }

        if let relocated = relocatedApplicationContainerDocumentsPath(
            forStaleAbsolutePath: sourcePath,
            documentsURL: documentsURL,
            fileManager: fileManager
        ) {
            return relocated
        }

        if sourcePath.contains(".app/") {
            let relocated = bundleURL
                .appendingPathComponent(sourceURL.lastPathComponent)
                .standardizedFileURL.path
            if fileManager.fileExists(atPath: relocated) {
                return relocated
            }
        }
        return nil
    }

    /// rev431 atomic G — the shared, fail-closed "stale app-container Documents"
    /// media relocator reused by BOTH the project-browser poster resolver above
    /// and the project-open playback recovery (`ContentViewModel`
    /// `healingStaleApplicationContainerDocumentsClips`).
    ///
    /// iOS mints a fresh Data-container UUID on every reinstall, so a project that
    /// persisted an absolute
    /// `…/Containers/Data/Application/<OLD-UUID>/Documents/<relative>` media path
    /// can no longer open that file after reinstall even though the identical
    /// `<relative>` file survives under the NEW container's Documents (project
    /// bundles restore their media into the current Documents). This maps the OLD
    /// absolute path to the current one by its Documents-relative tail and returns
    /// it only when that exact file exists now.
    ///
    /// Fail-closed (returns `nil`) for every non-app-container-Documents input:
    /// - no `/Containers/Data/Application/` marker → external / iCloud / Files
    ///   provider / a non-container absolute path (and `ph://`, which is not a path);
    /// - the container subpath is `Library/`, `Library/Caches/` or `tmp/` (no
    ///   `/Documents/` directly under the container UUID) → Library/Caches;
    /// - the segment between `Application/` and `/Documents/` is not a single
    ///   component (a garbled/nested tree, or a `/Documents/` nested under
    ///   Library/Caches) → ambiguous;
    /// - an empty Documents-relative tail, or a relocation that escapes the current
    ///   Documents directory (`../`);
    /// - the relocated file does not exist on disk now → absent.
    static func relocatedApplicationContainerDocumentsPath(
        forStaleAbsolutePath sourcePath: String,
        documentsURL: URL? = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first,
        fileManager: FileManager = .default
    ) -> String? {
        guard let documentsURL else { return nil }
        // App-container marker: reject external / non-container absolute paths.
        guard let applicationRange = sourcePath.range(of: "/Containers/Data/Application/") else {
            return nil
        }
        let containerSubpath = sourcePath[applicationRange.upperBound...]
        // The container subpath must be `<UUID>/Documents/<relative>`. A path with
        // no `/Documents/` under the container UUID is Library/Caches/tmp — fail closed.
        guard let documentsRange = containerSubpath.range(of: "/Documents/") else {
            return nil
        }
        // The segment between `Application/` and `/Documents/` must be exactly the
        // container UUID (one path component). A `/` here means `/Documents/` sits
        // under Library/Caches/etc. or a nested tree — ambiguous, fail closed.
        let containerID = containerSubpath[..<documentsRange.lowerBound]
        guard !containerID.isEmpty, !containerID.contains("/") else { return nil }
        let relativePath = String(containerSubpath[documentsRange.upperBound...])
        guard !relativePath.isEmpty else { return nil }
        let relocated = documentsURL
            .appendingPathComponent(relativePath)
            .standardizedFileURL
        // Confinement: the standardized relocation must stay inside the current
        // Documents directory (reject `../` escapes) before trusting the file.
        let documentsPrefix = documentsURL.standardizedFileURL.path
        guard relocated.path.hasPrefix(documentsPrefix + "/") else { return nil }
        guard fileManager.fileExists(atPath: relocated.path) else { return nil }
        return relocated.path
    }
}

/// Leading media chip for a project browser card: shows the cached poster frame
/// when available, otherwise the document icon placeholder. Loading is lazy
/// (kicked off in `.task(id:)`) and never blocks the row's first render.
struct ProjectCardThumbnailView: View {
    let videoPath: String?
    var photoLibraryIdentifier: String? = nil
    var posterFrame: Int? = nil
    /// Committed edit-point poster JPEG (`HomeProjectPosterStore`). Preferred
    /// over the live-media decode chain: it IS the edit point, and it renders
    /// with no media file, no Photos access and no workspace restore (the
    /// build-670 cold-start defect).
    var posterImagePath: String? = nil
    let accent: Color
    var placeholderSystemName: String = "doc.text.fill"
    var size: CGSize = CGSize(width: 96, height: 54)
    var cornerRadius: CGFloat = 5
    /// Palette-driven placeholder fill / border, so surfaces that must read in
    /// both the dark and white themes (Home) can pass chrome tokens instead of
    /// the white-on-dark defaults the project browser sheet uses.
    var placeholderFill: Color = Color.white.opacity(0.05)
    var borderColor: Color = Color.white.opacity(0.12)

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                placeholder
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
        .task(
            id: "\(posterImagePath ?? "")|\(videoPath ?? "")|\(photoLibraryIdentifier ?? "")|\(posterFrame ?? 0)"
        ) {
            await loadThumbnail()
        }
    }

    private var placeholder: some View {
        ZStack {
            placeholderFill
            Image(systemName: placeholderSystemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent.opacity(0.95))
        }
    }

    private func loadThumbnail() async {
        if let posterImagePath, !posterImagePath.isEmpty {
            image = await ProjectThumbnailProvider.shared.thumbnail(
                forPosterImagePath: posterImagePath
            )
            if image != nil {
                logResolution(outcome: "sidecar_poster_used")
                return
            }
            // Committed poster unreadable — fall through to the live chain.
        }
        if let videoPath, !videoPath.isEmpty {
            if let cached = ProjectThumbnailProvider.shared.cachedThumbnail(
                forVideoPath: videoPath,
                frame: posterFrame
            ) {
                image = cached
                logResolution(outcome: "video_frame_cached")
                return
            }
            image = await ProjectThumbnailProvider.shared.thumbnail(
                forVideoPath: videoPath,
                frame: posterFrame
            )
            if image != nil {
                logResolution(outcome: "video_frame_decoded")
                return
            }
            logResolution(
                outcome: FileManager.default.fileExists(atPath: videoPath)
                    ? "video_frame_resolve_failed"
                    : "video_file_missing"
            )
        }
        guard let photoLibraryIdentifier, !photoLibraryIdentifier.isEmpty else {
            image = nil
            if videoPath?.isEmpty != false {
                logResolution(outcome: "no_media_reference")
            }
            return
        }
        if let cached = ProjectThumbnailProvider.shared.cachedThumbnail(
            forPhotoLibraryIdentifier: photoLibraryIdentifier,
            frame: posterFrame
        ) {
            image = cached
            logResolution(outcome: "photo_frame_cached")
            return
        }
        image = await ProjectThumbnailProvider.shared.thumbnail(
            forPhotoLibraryIdentifier: photoLibraryIdentifier,
            frame: posterFrame
        )
        logResolution(
            outcome: image != nil ? "photo_frame_decoded" : "photo_frame_resolve_failed"
        )
    }

    /// Owner (build 670): the thumbnail chain used to fail into the document
    /// icon with zero log output, so the cold-start and stale-edit-point
    /// reports could not be confirmed from device logs. One event per load
    /// names the outcome.
    private func logResolution(outcome: String) {
        AutomationLogger.shared.log(
            "project_thumbnail_resolved",
            fields: [
                "outcome": .string(outcome),
                "poster_frame": .int(posterFrame ?? -1),
                "has_poster_image": .bool(posterImagePath?.isEmpty == false),
                "has_video_path": .bool(videoPath?.isEmpty == false),
                "has_photo_identifier": .bool(photoLibraryIdentifier?.isEmpty == false),
                "status": .string(image != nil ? "ok" : "placeholder")
            ]
        )
    }
}

/// Geometry of the project browser card's overview filmstrip.
///
/// Owner (07-29, build 667): the card's left edge was clipped — the filename
/// lost its first character, every metadata line lost its first glyph, and the
/// filmstrip's first thumbnail was cut in half. The cause was *this* strip, not
/// the card's outer margins: each cell drew its decoded poster with
/// `aspectRatio(contentMode: .fill)` as a **sibling inside the cell's own
/// layout**. `.fill` reports a size that covers the proposal, so at the strip's
/// fixed 46pt height every cell reported a minimum width of `46 * 16/9 ≈ 82pt`
/// however little width was proposed — and `.clipped()` only masks drawing, it
/// never shrinks a reported size. Ten such cells demanded ~836pt inside a
/// ~785pt card, the oversized content was centred by its host, and the whole
/// card (filmstrip and text alike) spilled symmetrically past both card edges.
///
/// The poster now hangs off the cell in an `.overlay`, whose content can never
/// feed a size back into the base, so a cell is purely flexible again.
nonisolated enum ProjectCardFilmstripMetrics {
    /// Owner (07-29): "썸네일 10장". One sample per equal-duration bin.
    static var thumbnailCount: Int { ProjectThumbnailStripPolicy.defaultCount }
    static let interThumbnailSpacing: CGFloat = 2
    /// Owner (07-29): "왼쪽 오른쪽 마진 추가" — the strip no longer runs into the
    /// card's rounded edge on either side.
    static let horizontalMargin: CGFloat = 6
    static let height: CGFloat = 46
    static let cornerRadius: CGFloat = 5
    static let placeholderGlyphPointSize: CGFloat = 10

    /// Width the strip needs when every thumbnail is `thumbnailWidth` wide.
    static func requiredWidth(thumbnailWidth: CGFloat) -> CGFloat {
        let count = CGFloat(max(0, thumbnailCount))
        let gaps = CGFloat(max(0, thumbnailCount - 1))
        return (horizontalMargin * 2)
            + (interThumbnailSpacing * gaps)
            + (max(0, thumbnailWidth) * count)
    }

    /// Width one thumbnail gets when the strip is laid out flexibly inside
    /// `availableWidth` — the shipping behaviour.
    static func flexibleThumbnailWidth(availableWidth: CGFloat) -> CGFloat {
        let count = CGFloat(max(1, thumbnailCount))
        let gaps = CGFloat(max(0, thumbnailCount - 1))
        let content = availableWidth
            - (horizontalMargin * 2)
            - (interThumbnailSpacing * gaps)
        return max(0, content / count)
    }

    /// Width a cell would be *forced* to take if its poster were laid out inside
    /// the cell with `aspectRatio(contentMode: .fill)` — the 667 defect, kept as
    /// a named value so the regression test can state what must never return.
    static func aspectFillMinimumThumbnailWidth(
        posterAspectRatio: CGFloat = 16.0 / 9.0
    ) -> CGFloat {
        height * max(0, posterAspectRatio)
    }

    /// How far the strip spills past *each* edge of a container that offers
    /// `availableWidth`. Oversized content is centred by its host, so the spill
    /// is symmetric; anything above zero clips the card's leading edge.
    static func horizontalOverflowPerEdge(
        availableWidth: CGFloat,
        thumbnailWidth: CGFloat
    ) -> CGFloat {
        max(0, (requiredWidth(thumbnailWidth: thumbnailWidth) - availableWidth) / 2)
    }
}

/// LumaFusion-style overview strip: ten equal-duration thumbnail samples stay
/// cached together so reopening the project browser never re-decodes them.
struct ProjectCardThumbnailStripView: View {
    let videoPath: String?
    var photoLibraryIdentifier: String? = nil
    let accent: Color

    @State private var images = Array<UIImage?>(
        repeating: nil,
        count: ProjectThumbnailStripPolicy.defaultCount
    )

    var body: some View {
        HStack(spacing: ProjectCardFilmstripMetrics.interThumbnailSpacing) {
            ForEach(0..<ProjectCardFilmstripMetrics.thumbnailCount, id: \.self) { index in
                filmstripCell(at: index)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: ProjectCardFilmstripMetrics.height)
        .clipShape(
            RoundedRectangle(
                cornerRadius: ProjectCardFilmstripMetrics.cornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: ProjectCardFilmstripMetrics.cornerRadius,
                style: .continuous
            )
            .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        // Applied outside the flexible frame, so the margin is taken *out of*
        // the proposal instead of being added to the strip's demanded width.
        .padding(.horizontal, ProjectCardFilmstripMetrics.horizontalMargin)
        .task(id: "\(videoPath ?? "")|\(photoLibraryIdentifier ?? "")") {
            await loadThumbnails()
        }
    }

    /// The cell base is a plain flexible rectangle. The poster is an overlay —
    /// never a sibling in the cell's own layout — because an overlay's size can
    /// never propagate back into the view it decorates. That is the whole fix
    /// for the owner's clipped left edge; a `ZStack` here would let the
    /// aspect-fill poster impose its ~82pt minimum width again.
    private func filmstripCell(at index: Int) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.05))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { filmstripCellContent(at: index) }
            .clipped()
    }

    @ViewBuilder
    private func filmstripCellContent(at index: Int) -> some View {
        if let image = images[safe: index] ?? nil {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            Image(systemName: "film")
                .font(
                    .system(
                        size: ProjectCardFilmstripMetrics.placeholderGlyphPointSize,
                        weight: .semibold
                    )
                )
                .foregroundStyle(accent.opacity(0.72))
        }
    }

    private func loadThumbnails() async {
        if let videoPath, !videoPath.isEmpty {
            if let cached = ProjectThumbnailProvider.shared.cachedThumbnailStrip(
                forVideoPath: videoPath
            ) {
                images = cached
                return
            }
            let loaded = await ProjectThumbnailProvider.shared.thumbnailStrip(
                forVideoPath: videoPath
            )
            if loaded.contains(where: { $0 != nil }) {
                images = loaded
                return
            }
        }
        guard let photoLibraryIdentifier, !photoLibraryIdentifier.isEmpty else {
            images = Array(
                repeating: nil,
                count: ProjectThumbnailStripPolicy.defaultCount
            )
            return
        }
        if let cached = ProjectThumbnailProvider.shared.cachedThumbnailStrip(
            forPhotoLibraryIdentifier: photoLibraryIdentifier
        ) {
            images = cached
            return
        }
        images = await ProjectThumbnailProvider.shared.thumbnailStrip(
            forPhotoLibraryIdentifier: photoLibraryIdentifier
        )
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
