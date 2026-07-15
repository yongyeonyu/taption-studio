import AVFoundation
import CoreGraphics
import CoreImage
import Foundation
import QuartzCore

nonisolated struct BurnedSubtitleVideoExportRuntimeAsset: Equatable, @unchecked Sendable {
    let sourceID: String
    let displayName: String
    let asset: AVAsset

    static func == (
        lhs: BurnedSubtitleVideoExportRuntimeAsset,
        rhs: BurnedSubtitleVideoExportRuntimeAsset
    ) -> Bool {
        lhs.sourceID == rhs.sourceID && lhs.displayName == rhs.displayName
    }
}

enum BurnedSubtitleVideoExportSource: Equatable, Sendable {
    case fileURL(URL)
    case photoLibrary(localIdentifier: String, displayName: String)
    case runtimeAsset(BurnedSubtitleVideoExportRuntimeAsset)

    nonisolated var displayName: String {
        switch self {
        case .fileURL(let url):
            return url.lastPathComponent
        case .photoLibrary(_, let displayName):
            return displayName
        case .runtimeAsset(let runtimeAsset):
            return runtimeAsset.displayName
        }
    }

    func loadAsset() async throws -> AVAsset {
        switch self {
        case .fileURL(let url):
            return AVURLAsset(url: url)
        case .photoLibrary(let localIdentifier, _):
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            return video.asset
        case .runtimeAsset(let runtimeAsset):
            return runtimeAsset.asset
        }
    }
}

struct BurnedSubtitleVideoExportPlan: Equatable, Sendable {
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let fps: Double
    let duration: TimeInterval
    let outputFilename: String
    let sourceCodec: String?
    let sourceBitrate: Int?
    let sourceColorPrimaries: String?
    let sourceTransferFunction: String?
    let sourceAudioTrackCount: Int
    let sourceAudioPreservationPolicy: String
    let deviceTier: String
    let presetCandidates: [String]
    let allowsMultiPass: Bool
    let progressPollNanoseconds: UInt64
}

struct BurnedSubtitleVideoCueTiming: Equatable, Sendable {
    let startFrame: Int
    let endFrameExclusive: Int
    let startTime: TimeInterval
    let endTime: TimeInterval

    func contains(frame: Int) -> Bool {
        frame >= startFrame && frame < endFrameExclusive
    }
}

enum BurnedSubtitleVideoExportValidationError: LocalizedError, Equatable, Sendable {
    case noSubtitles
    case missingVideoSource
    case missingVideoTrack

    var errorDescription: String? {
        switch self {
        case .noSubtitles:
            return AppUIStrings.subtitleVideoExportNoSubtitleMessage
        case .missingVideoSource:
            return AppUIStrings.videoWithSubtitlesExportNoVideoMessage
        case .missingVideoTrack:
            return AppUIStrings.videoWithSubtitlesExportUnavailableMessage
        }
    }
}

enum BurnedSubtitleVideoExportRenderError: LocalizedError, Equatable, Sendable {
    case missingVideoTrack
    case exportSessionUnavailable
    case unsupportedFileType
    case videoCompositionUnavailable
    case exportFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingVideoTrack, .videoCompositionUnavailable, .exportSessionUnavailable, .unsupportedFileType:
            return AppUIStrings.videoWithSubtitlesExportUnavailableMessage
        case .exportFailed(let reason):
            return reason
        case .cancelled:
            return AppUIStrings.subtitleVideoExportCancelledMessage
        }
    }
}

enum BurnedSubtitleVideoExportRenderer {
    nonisolated private static let unavailableReason = "Video with subtitles export unavailable."

    nonisolated static func prepareAndRender(
        source: BurnedSubtitleVideoExportSource?,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fallbackBaseName: String,
        fps: Double,
        cropPreset: BurnedSubtitleVideoExportCropPreset = .source,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan) {
        guard let source else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoSource
        }

        guard containsRenderableSubtitle(in: subtitles) else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }

        let asset = try await source.loadAsset()
        let metadata = await VideoFileMetadata.load(from: asset)
        let sourceProfile = BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: metadata)
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            cropPreset: cropPreset
        )
        let cues = makeCues(from: subtitles, settings: settings, fps: plan.fps, duration: plan.duration)
        guard !cues.isEmpty else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        let outputURL = try await render(
            asset: asset,
            plan: plan,
            cues: cues,
            settings: settings.normalized,
            reportProgress: reportProgress
        )
        return (outputURL, plan)
    }

    private struct Cue: Sendable {
        let timing: BurnedSubtitleVideoCueTiming
        let renderedCue: SubtitleVideoExportRenderedCue
    }

    private struct CueTimingSource: Equatable, Sendable {
        let ordinal: Int
        let startTime: TimeInterval
        let endTime: TimeInterval
    }

    private nonisolated static func containsRenderableSubtitle(in subtitles: [SubtitleSegment]) -> Bool {
        subtitles.contains { segment in
            !segment.isGap && !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private nonisolated static func makePlan(
        asset: AVAsset,
        sourceDisplayName: String,
        fallbackBaseName: String,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fps: Double,
        sourceProfile: BurnedSubtitleVideoSourceProfile,
        deviceProfile: BurnedSubtitleVideoDeviceProfile,
        cropPreset: BurnedSubtitleVideoExportCropPreset = .source
    ) async throws -> BurnedSubtitleVideoExportPlan {
        let tracks = try? await asset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }
        let sourceAudioTrackCount = tracks?.filter { $0.mediaType == .audio }.count ?? 0

        let sourceRenderSize = await normalizedRenderSize(for: videoTrack)
        guard sourceRenderSize.width > 0, sourceRenderSize.height > 0 else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }
        // Q3: a crop preset re-frames the output (9:16 shorts / 1:1). `.source`
        // returns the source size unchanged, so the default export is untouched.
        let renderSize = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: sourceRenderSize,
            preset: cropPreset
        )
        guard renderSize.width > 0, renderSize.height > 0 else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }

        let trackFrameRate = (try? await videoTrack.load(.nominalFrameRate)) ?? 0
        let normalizedFPS = FrameClockSync.normalizeFPS(
            fps > 0 ? fps : Double(trackFrameRate)
        )
        let durationValue = (try? await asset.load(.duration)) ?? .zero
        let duration = validDuration(durationValue).seconds
        let baseName = sanitizedStem(
            URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent.isEmpty
                ? fallbackBaseName
                : URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent
        )
        let sessionPolicy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            requireHEVCOutput: true
        )

        return BurnedSubtitleVideoExportPlan(
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            fps: normalizedFPS,
            duration: duration,
            outputFilename: "\(baseName)_자막입힘.\(outputFormat.rawValue)",
            sourceCodec: sourceProfile.codec,
            sourceBitrate: sourceProfile.bitrate,
            sourceColorPrimaries: sourceProfile.colorPrimaries,
            sourceTransferFunction: sourceProfile.transferFunction,
            sourceAudioTrackCount: sourceAudioTrackCount,
            sourceAudioPreservationPolicy: sourceAudioTrackCount > 0
                ? "copy_source_audio_tracks"
                : "no_audio_fallback",
            deviceTier: deviceProfile.tierLabel,
            presetCandidates: sessionPolicy.presetCandidates,
            allowsMultiPass: sessionPolicy.allowsMultiPass,
            progressPollNanoseconds: sessionPolicy.progressPollNanoseconds
        )
    }

    private nonisolated static func render(
        asset: AVAsset,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws -> URL {
        let exportAsset = await AVAssetExportSessionFeasibility.makeExportComposition(from: asset) ?? asset
        let tracks = try? await exportAsset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            throw BurnedSubtitleVideoExportRenderError.missingVideoTrack
        }
        guard let videoComposition = await makeVideoComposition(
            asset: exportAsset,
            videoTrack: videoTrack,
            plan: plan,
            cues: cues,
            settings: settings
        ) else {
            throw BurnedSubtitleVideoExportRenderError.videoCompositionUnavailable
        }

        let outputFileType = fileType(for: plan.outputFormat)
        guard let session = exportSession(
            asset: exportAsset,
            presetCandidates: plan.presetCandidates,
            outputFileType: outputFileType
        ) else {
            throw BurnedSubtitleVideoExportRenderError.exportSessionUnavailable
        }

        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "burned-subtitle-video-export"
        )
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        session.outputURL = outputURL
        session.outputFileType = outputFileType
        session.shouldOptimizeForNetworkUse = false
        session.canPerformMultiplePassesOverSourceMediaData = plan.allowsMultiPass
        session.videoComposition = videoComposition
        session.metadata = await copiedMetadata(from: asset)

        await reportProgress(0)
        // Use the async state stream instead of deprecated status polling while export(to:as:) runs.
        let progressTask = Task {
            var lastReportedProgress = 0.0
            var lastReportedPercent = 0
            for await state in session.states(updateInterval: max(0.05, Double(plan.progressPollNanoseconds) / 1_000_000_000)) {
                guard !Task.isCancelled else { break }
                guard case .exporting(let exportProgress) = state else {
                    continue
                }
                let progress = max(
                    lastReportedProgress,
                    streamedProgressValue(rawProgress: exportProgress.fractionCompleted)
                )
                let percent = Int((progress * 100).rounded(.down))
                if percent != lastReportedPercent {
                    lastReportedPercent = percent
                    lastReportedProgress = progress
                    await reportProgress(progress)
                }
            }
        }

        do {
            try await session.export(to: outputURL, as: outputFileType)
        } catch is CancellationError {
            progressTask.cancel()
            _ = await progressTask.result
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch {
            progressTask.cancel()
            _ = await progressTask.result
            throw BurnedSubtitleVideoExportRenderError.exportFailed(error.localizedDescription)
        }
        progressTask.cancel()
        _ = await progressTask.result

        guard outputFileIsUsable(outputURL) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }

        await reportProgress(1)
        return outputURL
    }

    private nonisolated static func makeCues(
        from subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fps: Double,
        duration: TimeInterval
    ) -> [Cue] {
        let rawCues = subtitles
            .enumerated()
            .filter { !$0.element.isGap }
            .compactMap { ordinal, segment -> (ordinal: Int, renderedCue: SubtitleVideoExportRenderedCue)? in
                let renderedCue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
                guard !renderedCue.text.isEmpty else { return nil }
                return (ordinal, renderedCue)
            }
        let timingsByOrdinal = Dictionary(
            uniqueKeysWithValues: quantizedCueTimingsByOrdinal(
                for: rawCues.map { rawCue in
                    let segment = subtitles[rawCue.ordinal]
                    return CueTimingSource(
                        ordinal: rawCue.ordinal,
                        startTime: segment.start,
                        endTime: segment.end
                    )
                },
                fps: fps,
                duration: duration
            )
            .map { ($0.ordinal, $0.timing) }
        )

        return rawCues
            .compactMap { rawCue -> Cue? in
                guard let timing = timingsByOrdinal[rawCue.ordinal] else { return nil }
                return Cue(
                    timing: timing,
                    renderedCue: rawCue.renderedCue
                )
            }
            .sorted {
                if $0.timing.startFrame == $1.timing.startFrame {
                    return $0.timing.endFrameExclusive < $1.timing.endFrameExclusive
                }
                return $0.timing.startFrame < $1.timing.startFrame
            }
    }

    nonisolated static func quantizedCueTimings(
        for subtitles: [SubtitleSegment],
        fps: Double,
        duration: TimeInterval
    ) -> [BurnedSubtitleVideoCueTiming] {
        let sources = subtitles
            .enumerated()
            .compactMap { ordinal, segment -> CueTimingSource? in
                guard !segment.isGap,
                      !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return CueTimingSource(ordinal: ordinal, startTime: segment.start, endTime: segment.end)
            }
        return quantizedCueTimingsByOrdinal(for: sources, fps: fps, duration: duration)
            .map(\.timing)
    }

    private nonisolated static func quantizedCueTimingsByOrdinal(
        for sources: [CueTimingSource],
        fps: Double,
        duration: TimeInterval
    ) -> [(ordinal: Int, timing: BurnedSubtitleVideoCueTiming)] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let durationFrame = max(1, FrameClockSync.frame(for: duration, fps: normalizedFPS, mode: .ceil))
        var rawIntervals = sources.compactMap { source -> (ordinal: Int, startFrame: Int, endFrameExclusive: Int)? in
            let startFrame = min(
                durationFrame,
                FrameClockSync.frame(for: source.startTime, fps: normalizedFPS, mode: .floor)
            )
            guard startFrame < durationFrame else { return nil }
            let safeEndTime = max(source.endTime, source.startTime + 1 / normalizedFPS)
            let endFrameExclusive = min(
                durationFrame,
                max(startFrame + 1, FrameClockSync.frame(for: safeEndTime, fps: normalizedFPS, mode: .ceil))
            )
            guard startFrame < endFrameExclusive else { return nil }
            return (source.ordinal, startFrame, endFrameExclusive)
        }
        rawIntervals.sort {
            if $0.startFrame == $1.startFrame {
                if $0.endFrameExclusive == $1.endFrameExclusive {
                    return $0.ordinal < $1.ordinal
                }
                return $0.endFrameExclusive < $1.endFrameExclusive
            }
            return $0.startFrame < $1.startFrame
        }

        var resolved: [(ordinal: Int, startFrame: Int, endFrameExclusive: Int)] = []
        resolved.reserveCapacity(rawIntervals.count)
        for interval in rawIntervals {
            var startFrame = interval.startFrame
            var endFrameExclusive = interval.endFrameExclusive
            if var previous = resolved.popLast() {
                if previous.endFrameExclusive > startFrame {
                    if previous.startFrame < startFrame {
                        previous.endFrameExclusive = max(previous.startFrame + 1, startFrame)
                    }
                    if previous.endFrameExclusive > startFrame {
                        startFrame = previous.endFrameExclusive
                    }
                }
                resolved.append(previous)
            }
            guard startFrame < durationFrame else { continue }
            endFrameExclusive = min(durationFrame, max(startFrame + 1, endFrameExclusive))
            guard startFrame < endFrameExclusive else { continue }
            resolved.append((interval.ordinal, startFrame, endFrameExclusive))
        }

        return resolved.map { interval in
            (
                interval.ordinal,
                BurnedSubtitleVideoCueTiming(
                    startFrame: interval.startFrame,
                    endFrameExclusive: interval.endFrameExclusive,
                    startTime: FrameClockSync.time(for: interval.startFrame, fps: normalizedFPS),
                    endTime: FrameClockSync.time(for: interval.endFrameExclusive, fps: normalizedFPS)
                )
            )
        }
    }

    /// Per-frame lookup for the CoreImage compositor. Holds each cue's render
    /// signature + rendered content and the cue time ranges for an O(log n)
    /// active-cue search. Overlay bitmaps are rasterized ON DEMAND the first time a
    /// cue becomes active (via `renderer`, scaled/positioned by the constant
    /// `placement` transform) and kept behind a small signature-keyed LRU, so at
    /// most `capacity` overlay bitmaps are ever resident — instead of one
    /// full-width bitmap per distinct cue, which grew to hundreds of MB / GB on
    /// long, mostly-unique subtitle tracks.
    ///
    /// Marked `@unchecked Sendable` because the filtering handler may invoke it
    /// concurrently: the time arrays and rendered cues are read-only after init,
    /// and the mutable LRU is guarded by `lock`.
    nonisolated final class OverlayTimeline: @unchecked Sendable {
        let startTimes: [TimeInterval]
        let endTimes: [TimeInterval]
        let renderSize: CGSize
        let renderRect: CGRect

        private let signatures: [String]
        private let renderedCues: [SubtitleVideoExportRenderedCue]
        private let renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer
        // Constant transform that scales an overlay bitmap and positions it into the
        // render frame's (bottom-left origin) CoreImage space. Every overlay shares
        // the same source dimensions, so the caller computes this once.
        private let placement: CGAffineTransform

        // Signature-keyed LRU of positioned overlays. A cached value may be `nil`
        // (a cue that failed to rasterize) so the failure is not retried every
        // frame. `recency` keeps most-recently-used signatures at the front and the
        // least-recently-used at the back for eviction. Both are guarded by `lock`
        // because the filter handler can run on several frames at once.
        private let lock = NSLock()
        private var cache: [String: CIImage?] = [:]
        private var recency: [String] = []
        private let capacity: Int

        nonisolated init(
            startTimes: [TimeInterval],
            endTimes: [TimeInterval],
            signatures: [String],
            renderedCues: [SubtitleVideoExportRenderedCue],
            renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer,
            placement: CGAffineTransform,
            renderSize: CGSize,
            capacity: Int
        ) {
            self.startTimes = startTimes
            self.endTimes = endTimes
            self.signatures = signatures
            self.renderedCues = renderedCues
            self.renderer = renderer
            self.placement = placement
            self.renderSize = renderSize
            self.renderRect = CGRect(origin: .zero, size: renderSize)
            self.capacity = max(1, capacity)
        }

        /// Cues are sorted by start time and resolved to be non-overlapping, so the
        /// active cue at `time` is the last one whose start is `<= time` — found by
        /// binary search and then validated against its exclusive end.
        func overlay(at time: TimeInterval) -> CIImage? {
            guard !startTimes.isEmpty else { return nil }
            var low = 0
            var high = startTimes.count - 1
            var candidate = -1
            while low <= high {
                let mid = (low + high) / 2
                if startTimes[mid] <= time {
                    candidate = mid
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            guard candidate >= 0, time < endTimes[candidate] else { return nil }
            return positionedOverlay(forCueAt: candidate)
        }

        #if DEBUG
        var cachedOverlayCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return cache.count
        }
        #endif

        /// Returns the positioned overlay for the cue at `index`, rasterizing it on
        /// first use. A cache hit returns immediately; a miss rasterizes OUTSIDE
        /// `lock` (so different cues can render in parallel) and then inserts under
        /// the lock, reusing whatever a racing frame may have inserted first.
        private func positionedOverlay(forCueAt index: Int) -> CIImage? {
            let signature = signatures[index]
            lock.lock()
            if let cached = cache[signature] {
                touch(signature)
                lock.unlock()
                return cached
            }
            lock.unlock()

            let positioned: CIImage? = renderer.image(for: renderedCues[index]).map {
                CIImage(cgImage: $0).transformed(by: placement)
            }

            lock.lock()
            defer { lock.unlock() }
            // A concurrent frame with the same signature may have won the race; if
            // so keep its entry so identical cues stay pointer-stable.
            if let existing = cache[signature] {
                touch(signature)
                return existing
            }
            cache[signature] = positioned
            recency.insert(signature, at: 0)
            evictIfNeeded()
            return positioned
        }

        /// Promotes `signature` to most-recently-used. Caller holds `lock`.
        private func touch(_ signature: String) {
            guard let position = recency.firstIndex(of: signature), position != 0 else { return }
            recency.remove(at: position)
            recency.insert(signature, at: 0)
        }

        /// Drops least-recently-used entries until `cache` fits `capacity`.
        /// Caller holds `lock`.
        private func evictIfNeeded() {
            while cache.count > capacity, let evicted = recency.popLast() {
                cache.removeValue(forKey: evicted)
            }
        }
    }

    private nonisolated static func makeVideoComposition(
        asset: AVAsset,
        videoTrack: AVAssetTrack,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings
    ) async -> AVMutableVideoComposition? {
        let renderSize = CGSize(width: plan.renderWidth, height: plan.renderHeight)
        let nominalFrameRate = (try? await videoTrack.load(.nominalFrameRate)) ?? 0

        let overlayFrame = subtitleOverlayFrame(
            renderWidth: plan.renderWidth,
            renderHeight: plan.renderHeight,
            settings: settings
        )

        // Rather than materializing one full-width overlay bitmap per distinct cue
        // up front (which grew to hundreds of MB / GB of resident memory on long,
        // mostly-unique subtitle tracks), the timeline rasterizes each overlay ON
        // DEMAND the first time its cue becomes active and keeps only the most
        // recent handful behind a small signature-keyed LRU. The per-frame handler
        // still composites just the single active cue, and adjacent repeated cues
        // still share one bitmap, so the composited output is identical — only the
        // lifetime of each overlay bitmap changes.
        //
        // The renderer reuses one shared render style (font, metrics) and decodes
        // each speaker avatar once for the whole export, exactly as the previous
        // batch rasterization did.
        let overlayImageHeight = Int(overlayFrame.height.rounded())
        let overlayRenderer = SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer(
            width: plan.renderWidth,
            height: overlayImageHeight,
            settings: settings,
            referenceHeight: CGFloat(plan.renderHeight)
        )

        // Every overlay shares the same source dimensions (renderWidth × the
        // overlay-frame height), so the scale/flip/translate that positions a
        // bitmap into the render frame's CoreImage space is a constant — computed
        // once here and reused for every cue. `overlayExtent` mirrors the extent of
        // a `CIImage(cgImage:)` built from that fixed-size bitmap.
        let overlayExtent = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(plan.renderWidth),
            height: CGFloat(overlayImageHeight)
        )
        let scaleX = overlayExtent.width > 0 ? overlayFrame.width / overlayExtent.width : 1
        let scaleY = overlayExtent.height > 0 ? overlayFrame.height / overlayExtent.height : 1
        // `AVMutableVideoComposition.videoComposition(with:applyingCIFiltersWithHandler:)`
        // hands back `request.sourceImage` in the video buffer's own vertical
        // orientation, which is inverted relative to a plain `CIImage(cgImage:)`
        // built from our top-left-drawn overlay bitmap. Without correcting this
        // the burned subtitle rendered upside down over an upright video
        // (DEX-001). Flip the overlay vertically inside its own extent so it
        // matches the source frame; the coordinate conversion only ever
        // disagrees on the y axis, so no horizontal mirror is needed.
        let verticalFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: overlayExtent.maxY + overlayExtent.minY)
        // CoreImage y grows upward, so the overlay's bottom edge sits at
        // renderHeight - overlayFrame.maxY (the same visual position the
        // top-left overlayFrame described).
        let placement = verticalFlip
            .concatenating(CGAffineTransform(scaleX: scaleX, y: scaleY))
            .concatenating(CGAffineTransform(
                translationX: overlayFrame.minX,
                y: renderSize.height - overlayFrame.maxY
            ))

        let timeline = OverlayTimeline(
            startTimes: cues.map(\.timing.startTime),
            endTimes: cues.map(\.timing.endTime),
            signatures: cues.map(\.renderedCue.renderSignature),
            renderedCues: cues.map(\.renderedCue),
            renderer: overlayRenderer,
            placement: placement,
            renderSize: renderSize,
            // Keep the most-recent distinct overlays resident; adjacent repeated
            // cues stay deduped while memory stays O(cache) instead of O(cues).
            capacity: 24
        )

        guard let composition = try? await AVMutableVideoComposition.videoComposition(
            with: asset,
            applyingCIFiltersWithHandler: { request in
                autoreleasepool {
                    let renderSize = timeline.renderSize
                    let renderRect = timeline.renderRect
                    let source = request.sourceImage
                    let extent = source.extent
                    // Aspect-fill center-crop the (display-oriented) source frame into
                    // the render size. A no-op when they already match; when the
                    // render size re-frames the picture (Q3 9:16 / 1:1 crop) the source
                    // scales uniformly to cover and is centered, so the picture is
                    // cropped — never stretched. Also absorbs a natural-size frame that
                    // differs from the even-rounded render dimensions.
                    let scaledSource: CIImage
                    if extent.width > 0, extent.height > 0,
                       abs(extent.width - renderSize.width) > 0.5
                        || abs(extent.height - renderSize.height) > 0.5
                        || extent.minX != 0 || extent.minY != 0 {
                        let normalize = BurnedSubtitleVideoExportCropGeometry.aspectFillTransform(
                            sourceExtent: extent,
                            outputSize: renderSize
                        )
                        scaledSource = source.transformed(by: normalize)
                    } else {
                        scaledSource = source
                    }

                    guard let overlay = timeline.overlay(at: request.compositionTime.seconds) else {
                        request.finish(with: scaledSource.cropped(to: renderRect), context: nil)
                        return
                    }
                    let composited = overlay.composited(over: scaledSource).cropped(to: renderRect)
                    request.finish(with: composited, context: nil)
                }
            }
        ) else {
            return nil
        }

        composition.renderSize = renderSize
        composition.frameDuration = frameDuration(
            requestedFPS: plan.fps,
            trackFPS: Double(nominalFrameRate)
        )
        return composition
    }

    nonisolated static func subtitleOverlayFrame(
        renderWidth: Int,
        renderHeight: Int,
        settings: SubtitleStyleSettings
    ) -> CGRect {
        let safeRenderHeight = max(1, CGFloat(renderHeight))
        let desiredOverlayHeight = CGFloat(
            SubtitleVideoExportRenderer.overlayRenderHeight(
                settings: settings,
                width: renderWidth,
                height: renderHeight
            )
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: CGFloat(renderWidth),
            containerHeight: CGFloat(renderHeight)
        )
        let effectiveBottomInset = min(
            bottomInset,
            max(0, safeRenderHeight - 1)
        )
        let availableOverlayHeight = max(1, safeRenderHeight - effectiveBottomInset)
        let overlayHeight = min(desiredOverlayHeight, availableOverlayHeight)
        let y = max(0, safeRenderHeight - overlayHeight - effectiveBottomInset)
        return CGRect(
            x: 0,
            y: y.rounded(.down),
            width: CGFloat(renderWidth),
            height: overlayHeight
        )
    }

    nonisolated static func streamedProgressValue(rawProgress: Double) -> Double {
        let clampedProgress = max(0, min(1, rawProgress.isFinite ? rawProgress : 0))
        return min(0.98, max(0.01, clampedProgress))
    }

    nonisolated static func outputFileIsUsable(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber else {
            return false
        }
        return fileSize.int64Value > 0
    }

    nonisolated static func opacityAnimationKeyTimes(
        startTime: TimeInterval,
        endTime: TimeInterval,
        totalDuration: TimeInterval
    ) -> [Double] {
        let total = max(totalDuration, 0.001)
        let start = max(0, min(startTime / total, 1))
        let end = max(start, min(endTime / total, 1))
        let epsilon = min(0.0015, max(0.0001, 1 / max(total * 240, 1)))
        let before = max(0, start - epsilon)
        let visibleEnd = max(start, end - epsilon)

        return [0, before, start, visibleEnd, end, 1]
    }

    private nonisolated static func exportSession(
        asset: AVAsset,
        presetCandidates: [String],
        outputFileType: AVFileType
    ) -> AVAssetExportSession? {
        for preset in presetCandidates {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            if session.supportedFileTypes.contains(outputFileType) {
                return session
            }
        }
        return nil
    }

    nonisolated static func normalizedRenderSize(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGSize {
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        let width = abs(transformedRect.width.rounded())
        let height = abs(transformedRect.height.rounded())
        if width > 0, height > 0 {
            return CGSize(width: width, height: height)
        }
        return CGSize(
            width: abs(naturalSize.width.rounded()),
            height: abs(naturalSize.height.rounded())
        )
    }

    nonisolated static func normalizedVideoTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGAffineTransform {
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        guard transformedRect.width > 0, transformedRect.height > 0 else {
            return preferredTransform
        }
        return preferredTransform.concatenating(
            CGAffineTransform(
                translationX: -transformedRect.minX,
                y: -transformedRect.minY
            )
        )
    }

    private nonisolated static func normalizedRenderSize(for track: AVAssetTrack) async -> CGSize {
        let trackLoaded = try? await track.load(.naturalSize, .preferredTransform)
        return normalizedRenderSize(
            naturalSize: trackLoaded?.0 ?? .zero,
            preferredTransform: trackLoaded?.1 ?? .identity
        )
    }

    private nonisolated static func frameDuration(
        requestedFPS: Double,
        trackFPS: Double
    ) -> CMTime {
        let fps = [requestedFPS, trackFPS, 30]
            .first { $0.isFinite && $0 > 0 } ?? 30
        return CMTime(value: 1, timescale: CMTimeScale(max(fps.rounded(), 1)))
    }

    private nonisolated static func validDuration(_ duration: CMTime) -> CMTime {
        guard duration.isValid, duration.isNumeric, duration.seconds.isFinite, duration.seconds > 0 else {
            return CMTime(seconds: 1, preferredTimescale: 600)
        }
        return duration
    }

    private nonisolated static func fileType(
        for format: EditorInterfaceSettings.VideoExportFormat
    ) -> AVFileType {
        switch format {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        }
    }

    private nonisolated static func copiedMetadata(from asset: AVAsset) async -> [AVMetadataItem] {
        (try? await asset.load(.commonMetadata)) ?? []
    }

    private nonisolated static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
    }

    private nonisolated static func sanitizedStem(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "subtitle_video" }
        let invalidCharacters = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let parts = trimmed.components(separatedBy: invalidCharacters)
        let joined = parts.joined(separator: "_")
        return joined.isEmpty ? "subtitle_video" : joined
    }
}
