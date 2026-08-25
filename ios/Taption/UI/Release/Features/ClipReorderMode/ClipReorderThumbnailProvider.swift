import AVFoundation
import Combine
import SwiftUI
import UIKit

nonisolated enum ClipReorderThumbnailRenderPolicy {
    static let maximumDisplaySize = CGSize(width: 280, height: 116)
    static let pixelBucket: CGFloat = 8

    static func pixelSize(
        displaySize: CGSize,
        displayScale: CGFloat
    ) -> CGSize {
        let resolvedScale = displayScale.isFinite && displayScale > 0
            ? min(3, max(1, displayScale))
            : 2
        let boundedWidth = min(
            maximumDisplaySize.width,
            max(1, displaySize.width.isFinite ? displaySize.width : 1)
        )
        let boundedHeight = min(
            maximumDisplaySize.height,
            max(1, displaySize.height.isFinite ? displaySize.height : 1)
        )
        func bucketed(_ value: CGFloat) -> CGFloat {
            let pixelBudget = max(1, floor(value * resolvedScale))
            guard pixelBudget >= pixelBucket else { return pixelBudget }
            return max(pixelBucket, floor(pixelBudget / pixelBucket) * pixelBucket)
        }
        return CGSize(
            width: bucketed(boundedWidth),
            height: bucketed(boundedHeight)
        )
    }
}

/// Prevents malformed media metadata or transient container geometry from
/// reaching SwiftUI's clipping mask as a non-finite frame.
nonisolated enum ClipReorderThumbnailLayoutPolicy {
    static let fallbackAspectRatio: CGFloat = 16.0 / 9.0
    private static let minimumDisplayWidth: CGFloat = 62
    private static let minimumDisplayHeight: CGFloat = 1
    private static let fallbackDisplayHeight: CGFloat = 54

    static func isUsable(aspectRatio: CGFloat) -> Bool {
        aspectRatio.isFinite && aspectRatio > 0
    }

    static func aspectRatio(width: CGFloat, height: CGFloat) -> CGFloat? {
        guard width.isFinite,
              height.isFinite,
              width > 0,
              height > 0 else {
            return nil
        }
        let ratio = width / height
        return isUsable(aspectRatio: ratio) ? ratio : nil
    }

    static func displaySize(
        proposedHeight: CGFloat,
        aspectRatio: CGFloat
    ) -> CGSize {
        let maximumSize = ClipReorderThumbnailRenderPolicy.maximumDisplaySize
        if proposedHeight == 0 {
            return .zero
        }
        let hasUsableHeight = proposedHeight.isFinite && proposedHeight > 0
        let safeHeight = hasUsableHeight
            ? min(maximumSize.height, proposedHeight)
            : fallbackDisplayHeight
        let safeAspectRatio = isUsable(aspectRatio: aspectRatio)
            ? aspectRatio
            : fallbackAspectRatio
        let proposedWidth = safeHeight * safeAspectRatio
        let width = proposedWidth.isFinite
            ? min(
                maximumSize.width,
                max(
                    hasUsableHeight
                        ? minimumDisplayHeight * safeAspectRatio
                        : minimumDisplayWidth,
                    proposedWidth
                )
            )
            : maximumSize.width
        let proposedResolvedHeight = width / safeAspectRatio
        let height = proposedResolvedHeight.isFinite && proposedResolvedHeight > 0
            ? min(
                maximumSize.height,
                max(
                    minimumDisplayHeight,
                    hasUsableHeight
                        ? min(safeHeight, proposedResolvedHeight)
                        : proposedResolvedHeight
                )
            )
            : safeHeight
        return CGSize(width: width, height: height)
    }
}

nonisolated struct ClipReorderTouchpadLayout: Equatable {
    static let footerHeight: CGFloat = 38
    static let stackSpacing: CGFloat = 8
    static let bottomPadding: CGFloat = 12
    static let thumbnailFraction: CGFloat = 0.30
    static let maximumThumbnailHeight: CGFloat = 116
    static let minimumThumbnailHeight: CGFloat = 54

    let topInset: CGFloat
    let filmstripHeight: CGFloat
    let thumbnailHeight: CGFloat
    let columnHeight: CGFloat

    static func resolve(
        containerHeight: CGFloat,
        requestedTopInset: CGFloat
    ) -> Self {
        let safeContainerHeight = containerHeight.isFinite
            ? max(0, containerHeight)
            : 0
        let availableHeight = max(0, safeContainerHeight - (
            footerHeight + stackSpacing + bottomPadding
        ))
        let safeRequestedTopInset = requestedTopInset.isFinite
            ? max(0, requestedTopInset)
            : 0
        let topInset = min(safeRequestedTopInset, availableHeight)
        let filmstripHeight = max(0, availableHeight - topInset)
        let thumbnailHeight = min(
            filmstripHeight,
            max(
                0,
                min(
                    maximumThumbnailHeight,
                    max(minimumThumbnailHeight, filmstripHeight * thumbnailFraction)
                )
            )
        )
        return Self(
            topInset: topInset,
            filmstripHeight: filmstripHeight,
            thumbnailHeight: thumbnailHeight,
            columnHeight: filmstripHeight
        )
    }
}

nonisolated enum ClipReorderTouchWidgetChromePolicy {
    static func showsBoundary(
        isClipReorderModeActive: Bool,
        isOtherwiseHidden: Bool = false
    ) -> Bool {
        !isClipReorderModeActive && !isOtherwiseHidden
    }
}

nonisolated struct ClipReorderSelectionMoveAvailability: Equatable {
    let canMoveLeft: Bool
    let canMoveRight: Bool

    static func resolve(
        selectedIndex: Int?,
        clipCount: Int,
        isDragActive: Bool
    ) -> Self {
        guard !isDragActive,
              let selectedIndex,
              selectedIndex >= 0,
              selectedIndex < clipCount else {
            return Self(canMoveLeft: false, canMoveRight: false)
        }
        return Self(
            canMoveLeft: selectedIndex > 0,
            canMoveRight: selectedIndex + 1 < clipCount
        )
    }
}

nonisolated enum ClipReorderSelectionHighlightPolicy {
    static let previousSelectionLineWidth: CGFloat = 2
    static let selectionLineWidth: CGFloat = 3
    static let draggingLineWidth: CGFloat = 5
}

private struct ClipEditSubtitleViewport: View {
    let clipID: String
    let texts: [String]
    let onSelect: () -> Void
    let onHorizontalPan: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var panAxis: Axis?
    @State private var previousHorizontalTranslation: CGFloat = 0

    private static let rowHeight: CGFloat = 20
    static let viewportHeight: CGFloat = rowHeight * 3

    var body: some View {
        ScrollView(.vertical, showsIndicators: texts.count > 3) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                    Text(text)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
                }
            }
        }
        .scrollIndicators(texts.count > 3 ? .visible : .hidden)
        .frame(height: Self.viewportHeight, alignment: .top)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    if panAxis == nil {
                        panAxis = abs(value.translation.width) > abs(value.translation.height)
                            ? .horizontal
                            : .vertical
                    }
                    guard panAxis == .horizontal else { return }
                    let delta = value.translation.width - previousHorizontalTranslation
                    previousHorizontalTranslation = value.translation.width
                    onHorizontalPan(delta)
                }
                .onEnded { _ in
                    panAxis = nil
                    previousHorizontalTranslation = 0
                }
        )
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("list.trackpad.clip_edit.subtitles.\(clipID)")
    }
}

private struct ClipEditHorizontalPanLane: View {
    let clipID: String
    let onHorizontalPan: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var previousHorizontalTranslation: CGFloat = 0

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(editorInterfaceSettings.palette.subtleControlFill)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(
                        editorInterfaceSettings.palette.controlIslandDivider,
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        let delta = value.translation.width
                            - previousHorizontalTranslation
                        previousHorizontalTranslation = value.translation.width
                        onHorizontalPan(delta)
                    }
                    .onEnded { _ in
                        previousHorizontalTranslation = 0
                    }
            )
            .accessibilityIdentifier("trackpad.clip_edit.horizontal_pan.\(clipID)")
    }
}

nonisolated enum ClipReorderDragActivationPolicy {
    static let minimumPressDuration: TimeInterval = 0.5
}

nonisolated struct ClipReorderFilmstripScrollMetrics: Equatable {
    static let zero = Self(contentOffsetX: 0, contentWidth: 0, viewportWidth: 0)

    let contentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat

    var maximumOffsetX: CGFloat {
        guard contentWidth.isFinite, viewportWidth.isFinite else { return 0 }
        return max(0, contentWidth - viewportWidth)
    }
}

nonisolated enum ClipReorderFilmstripSeekPolicy {
    static func thumbWidth(
        trackWidth: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard trackWidth.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite else { return 0 }
        guard trackWidth > 0, contentWidth > viewportWidth, viewportWidth > 0 else {
            return max(0, trackWidth)
        }
        return min(trackWidth, max(28, trackWidth * viewportWidth / contentWidth))
    }

    static func contentOffset(
        locationX: CGFloat,
        trackWidth: CGFloat,
        thumbWidth: CGFloat,
        maximumOffsetX: CGFloat
    ) -> CGFloat {
        guard locationX.isFinite,
              trackWidth.isFinite,
              thumbWidth.isFinite,
              maximumOffsetX.isFinite else { return 0 }
        let travel = max(0, trackWidth - thumbWidth)
        guard travel > 0, maximumOffsetX > 0 else { return 0 }
        let thumbOrigin = min(travel, max(0, locationX - thumbWidth / 2))
        return maximumOffsetX * thumbOrigin / travel
    }
}

nonisolated enum ClipReorderDragGestureLifecyclePolicy {
    static func shouldEndLocalDrag(
        previousGestureClipID: String?,
        currentGestureClipID: String?,
        locallyDraggedClipID: String?
    ) -> Bool {
        previousGestureClipID != nil
            && currentGestureClipID == nil
            && locallyDraggedClipID != nil
    }

}

nonisolated struct ClipReorderLatencySummary: Equatable, Sendable {
    let sampleCount: Int
    let retainedSampleCount: Int
    let p50Milliseconds: Double
    let p95Milliseconds: Double
    let maximumMilliseconds: Double
}

@MainActor
final class ClipReorderLatencyRecorder {
    private var samples = Array(repeating: 0.0, count: 4_096)
    private var writeIndex = 0
    private var retainedSampleCount = 0
    private var sampleCount = 0

    func begin() {
        writeIndex = 0
        retainedSampleCount = 0
        sampleCount = 0
    }

    func record(milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        samples[writeIndex] = milliseconds
        writeIndex = (writeIndex + 1) % samples.count
        retainedSampleCount = min(samples.count, retainedSampleCount + 1)
        sampleCount += 1
    }

    func finish() -> ClipReorderLatencySummary {
        let retained: [Double]
        if retainedSampleCount == samples.count {
            retained = Array(samples[writeIndex...]) + Array(samples[..<writeIndex])
        } else {
            retained = Array(samples.prefix(retainedSampleCount))
        }
        let sorted = retained.sorted()
        func percentile(_ fraction: Double) -> Double {
            guard !sorted.isEmpty else { return 0 }
            let index = min(
                sorted.count - 1,
                max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)
            )
            return sorted[index]
        }
        let summary = ClipReorderLatencySummary(
            sampleCount: sampleCount,
            retainedSampleCount: retainedSampleCount,
            p50Milliseconds: percentile(0.50),
            p95Milliseconds: percentile(0.95),
            maximumMilliseconds: sorted.last ?? 0
        )
        begin()
        return summary
    }
}

private actor ClipReorderThumbnailDecodeLimiter {
    private var availablePermits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        availablePermits = max(1, limit)
    }

    func acquire() async {
        if availablePermits > 0 {
            availablePermits -= 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            availablePermits += 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}

@MainActor
final class ClipReorderThumbnailProvider {
    static let shared = ClipReorderThumbnailProvider()

    private let imageCache = NSCache<NSString, UIImage>()
    private let decodeLimiter = ClipReorderThumbnailDecodeLimiter(limit: 3)
    private var inFlightTasks: [String: (token: UUID, task: Task<UIImage?, Never>)] = [:]

    private init() {
        imageCache.countLimit = 48
        imageCache.totalCostLimit = 48 * 1_048_576
    }

    func cachedImage(
        for descriptor: ClipReorderThumbnailDescriptor,
        maximumPixelSize: CGSize
    ) -> UIImage? {
        imageCache.object(
            forKey: cacheKey(
                descriptor: descriptor,
                maximumPixelSize: maximumPixelSize
            ) as NSString
        )
    }

    func image(
        for descriptor: ClipReorderThumbnailDescriptor,
        maximumPixelSize: CGSize
    ) async -> UIImage? {
        guard !Task.isCancelled,
              let sourceURL = descriptor.sourceURL else { return nil }
        let key = cacheKey(
            descriptor: descriptor,
            maximumPixelSize: maximumPixelSize
        )
        if let cached = imageCache.object(forKey: key as NSString) {
            return cached
        }
        if let inFlight = inFlightTasks[key] {
            return await inFlight.task.value
        }
        let token = UUID()
        let decodeLimiter = decodeLimiter
        let task = Task<UIImage?, Never> {
            await decodeLimiter.acquire()
            guard !Task.isCancelled else {
                await decodeLimiter.release()
                return nil
            }
            let resolvedImage = await Self.generateThumbnail(
                sourceURL: sourceURL,
                primaryFrame: descriptor.sourceFrame,
                fallbackFrame: descriptor.fallbackSourceFrame,
                maximumPixelSize: maximumPixelSize
            )
            await decodeLimiter.release()
            return resolvedImage
        }
        inFlightTasks[key] = (token, task)
        let resolvedImage = await task.value
        if inFlightTasks[key]?.token == token {
            inFlightTasks.removeValue(forKey: key)
        }
        if let resolvedImage {
            imageCache.setObject(
                resolvedImage,
                forKey: key as NSString,
                cost: resolvedImage.cgImage.map {
                    $0.bytesPerRow * $0.height
                } ?? 0
            )
        }
        return resolvedImage
    }

    private func cacheKey(
        descriptor: ClipReorderThumbnailDescriptor,
        maximumPixelSize: CGSize
    ) -> String {
        "\(descriptor.cacheIdentity)|\(Int(maximumPixelSize.width))x\(Int(maximumPixelSize.height))"
    }

    /// Reorder thumbnails intentionally bypass the shared Home-card path cache.
    /// A project can relink or replace media at the same path between sessions;
    /// this bounded decode therefore follows the descriptor's file revision.
    private nonisolated static func generateThumbnail(
        sourceURL: URL,
        primaryFrame: Int,
        fallbackFrame: Int,
        maximumPixelSize: CGSize
    ) async -> UIImage? {
        let asset: AVAsset
        if sourceURL.isFileURL {
            guard !Task.isCancelled,
                  FileManager.default.fileExists(atPath: sourceURL.path) else { return nil }
            asset = AVURLAsset(url: sourceURL)
        } else {
            guard let identifier = ProjectPhotoLibraryIdentifierPolicy.identifier(
                from: sourceURL
            ), let playbackAsset = try? await PhotoLibraryVideoPlaybackPipeline.load(
                localIdentifier: identifier
            ), !Task.isCancelled else { return nil }
            asset = await playbackAsset.asset
        }
        if let image = await generateThumbnail(
            asset: asset,
            frame: primaryFrame,
            maximumPixelSize: maximumPixelSize
        ) {
            return image
        }
        guard fallbackFrame != primaryFrame, !Task.isCancelled else { return nil }
        return await generateThumbnail(
            asset: asset,
            frame: fallbackFrame,
            maximumPixelSize: maximumPixelSize
        )
    }

    private nonisolated static func generateThumbnail(
        asset: AVAsset,
        frame: Int,
        maximumPixelSize: CGSize
    ) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        let nominalFPS: Double?
        if let tracks = try? await asset.loadTracks(withMediaType: .video),
           let track = tracks.first,
           let nominalFrameRate = try? await track.load(.nominalFrameRate) {
            nominalFPS = Double(nominalFrameRate)
        } else {
            nominalFPS = nil
        }
        guard !Task.isCancelled else { return nil }
        let requestedSeconds = ProjectThumbnailPosterFramePolicy.requestedSeconds(
            frame: frame,
            nominalFPS: nominalFPS
        )
        let duration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? requestedSeconds
        guard !Task.isCancelled else { return nil }
        let time = FrameTimeQuantizer.cmTime(
            seconds: min(max(0, requestedSeconds), max(0, duration - 0.1)),
            preferredTimescale: 600
        )
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maximumPixelSize
        let tolerance = frame == 0
            ? CMTime.zero
            : FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        guard let result = try? await generator.image(at: time),
              !Task.isCancelled else { return nil }
        return UIImage(cgImage: result.image)
    }
}

private struct ClipReorderThumbnailImage: View {
    let descriptor: ClipReorderThumbnailDescriptor
    let displaySize: CGSize
    let isPriority: Bool
    let onAspectRatioResolved: (CGFloat) -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var isVisible = false

    private var maximumPixelSize: CGSize {
        ClipReorderThumbnailRenderPolicy.pixelSize(
            displaySize: displaySize,
            displayScale: displayScale
        )
    }

    private var requestIdentity: String {
        "\(descriptor.cacheIdentity)|\(Int(maximumPixelSize.width))x\(Int(maximumPixelSize.height))"
    }

    private var activeRequestIdentity: String? {
        isVisible || isPriority ? requestIdentity : nil
    }

    var body: some View {
        Group {
            if let image = image ?? ClipReorderThumbnailProvider.shared.cachedImage(
                for: descriptor,
                maximumPixelSize: maximumPixelSize
            ) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                ZStack {
                    Color.black.opacity(0.34)
                    Image(systemName: "film")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .clipped()
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            isVisible = visible
        }
        .onChange(of: descriptor.cacheIdentity) { _, _ in
            image = nil
        }
        .task(id: activeRequestIdentity) {
            guard activeRequestIdentity != nil else { return }
            if let cached = ClipReorderThumbnailProvider.shared.cachedImage(
                for: descriptor,
                maximumPixelSize: maximumPixelSize
            ) {
                image = cached
                return
            }
            let resolvedImage = await ClipReorderThumbnailProvider.shared.image(
                for: descriptor,
                maximumPixelSize: maximumPixelSize
            )
            guard !Task.isCancelled else { return }
            image = resolvedImage
            if let resolvedImage,
               let resolvedAspectRatio = ClipReorderThumbnailLayoutPolicy.aspectRatio(
                   width: resolvedImage.size.width,
                   height: resolvedImage.size.height
               ) {
                onAspectRatioResolved(resolvedAspectRatio)
            }
        }
    }
}

@MainActor
final class ClipReorderDragPointerState: ObservableObject {
    @Published private(set) var location: CGPoint?
    private var pendingThumbnailFrames: [String: CGRect]?
    private var pendingAspectRatios: [String: CGFloat] = [:]

    func publish(_ location: CGPoint) {
        guard self.location != location else { return }
        self.location = location
    }

    func retainPendingThumbnailFrames(_ frames: [String: CGRect]) {
        pendingThumbnailFrames = frames
    }

    func consumePendingThumbnailFrames() -> [String: CGRect]? {
        defer { pendingThumbnailFrames = nil }
        return pendingThumbnailFrames
    }

    func retainPendingAspectRatio(_ aspectRatio: CGFloat, for clipID: String) {
        pendingAspectRatios[clipID] = aspectRatio
    }

    func consumePendingAspectRatios() -> [String: CGFloat] {
        defer { pendingAspectRatios.removeAll(keepingCapacity: true) }
        return pendingAspectRatios
    }

    func reset() {
        location = nil
        pendingThumbnailFrames = nil
        pendingAspectRatios.removeAll(keepingCapacity: true)
    }
}

private struct ClipReorderLiftedThumbnailMotionHost<Content: View>: View {
    @ObservedObject var pointerState: ClipReorderDragPointerState
    let fallbackPosition: CGPoint
    let grabOffsetFromCenter: CGSize
    let content: Content

    init(
        pointerState: ClipReorderDragPointerState,
        fallbackPosition: CGPoint,
        grabOffsetFromCenter: CGSize,
        @ViewBuilder content: () -> Content
    ) {
        self.pointerState = pointerState
        self.fallbackPosition = fallbackPosition
        self.grabOffsetFromCenter = grabOffsetFromCenter
        self.content = content()
    }

    var body: some View {
        content.position(
            x: pointerState.location.map {
                $0.x - grabOffsetFromCenter.width
            } ?? fallbackPosition.x,
            y: pointerState.location.map {
                $0.y - grabOffsetFromCenter.height
            } ?? fallbackPosition.y
        )
    }
}

struct ClipReorderThumbnailFramePreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]

    static func reduce(
        value: inout [String: CGRect],
        nextValue: () -> [String: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Keeps transient SwiftUI layout sentinels out of Core Animation transforms.
/// During an in-place `ForEach` reorder, `GeometryReader.frame(in:)` can briefly
/// publish a null or non-finite rectangle before the new slot is resolved.
/// Passing a translation derived from that rectangle to `.offset` terminates
/// the process inside `CALayer.setPosition`.
nonisolated enum ClipReorderDragGeometryPolicy {
    static func isUsable(frame: CGRect) -> Bool {
        !frame.isNull
            && !frame.isInfinite
            && frame.origin.x.isFinite
            && frame.origin.y.isFinite
            && frame.width.isFinite
            && frame.height.isFinite
            && frame.midX.isFinite
            && frame.midY.isFinite
            && frame.maxX.isFinite
            && frame.maxY.isFinite
            && frame.width > 0
            && frame.height > 0
    }

    static func grabOffset(
        startLocation: CGPoint,
        frame: CGRect
    ) -> CGSize? {
        guard startLocation.x.isFinite,
              startLocation.y.isFinite,
              isUsable(frame: frame) else {
            return nil
        }
        let offset = CGSize(
            width: startLocation.x - frame.midX,
            height: startLocation.y - frame.midY
        )
        guard offset.width.isFinite,
              offset.height.isFinite else {
            return nil
        }
        return offset
    }

    static func translation(
        pointer: CGPoint,
        grabOffset: CGSize,
        frame: CGRect
    ) -> CGSize? {
        guard pointer.x.isFinite,
              pointer.y.isFinite,
              grabOffset.width.isFinite,
              grabOffset.height.isFinite,
              isUsable(frame: frame) else {
            return nil
        }
        let translation = CGSize(
            width: pointer.x - frame.midX - grabOffset.width,
            height: pointer.y - frame.midY - grabOffset.height
        )
        guard translation.width.isFinite,
              translation.height.isFinite else {
            return nil
        }
        return translation
    }
}

/// Binary nearest-slot lookup with a small boundary deadband. Variable-width
/// thumbnail centers are cached by the view when layout changes, so pointer
/// samples do O(log n) work and cannot oscillate between adjacent slots when
/// the finger rests on their midpoint.
nonisolated enum ClipReorderTargetIndexResolver {
    static func completeOrderedCenters(
        clipIDs: [String],
        framesByClipID: [String: CGRect],
        spacing: CGFloat = 10
    ) -> [CGFloat]? {
        let frames = clipIDs.compactMap { clipID -> CGRect? in
            guard let frame = framesByClipID[clipID],
                  ClipReorderDragGeometryPolicy.isUsable(frame: frame) else {
                return nil
            }
            return frame
        }
        guard frames.count == clipIDs.count,
              let leadingX = framesByClipID.values.map(\.minX).min(),
              leadingX.isFinite else { return nil }
        let resolvedSpacing = spacing.isFinite ? max(0, spacing) : 0
        var cursor = leadingX
        return frames.map { frame in
            let center = cursor + frame.width / 2
            cursor += frame.width + resolvedSpacing
            return center
        }
    }

    static func targetIndex(
        pointerX: CGFloat,
        orderedCenters: [CGFloat],
        currentIndex: Int?,
        hysteresis: CGFloat
    ) -> Int? {
        guard pointerX.isFinite, !orderedCenters.isEmpty else { return nil }
        var lowerBound = 0
        var upperBound = orderedCenters.count
        while lowerBound < upperBound {
            let middle = lowerBound + (upperBound - lowerBound) / 2
            if orderedCenters[middle] < pointerX {
                lowerBound = middle + 1
            } else {
                upperBound = middle
            }
        }
        let candidate: Int
        if lowerBound == 0 {
            candidate = 0
        } else if lowerBound == orderedCenters.count {
            candidate = orderedCenters.count - 1
        } else {
            let left = lowerBound - 1
            candidate = pointerX - orderedCenters[left]
                    <= orderedCenters[lowerBound] - pointerX
                ? left
                : lowerBound
        }

        guard let currentIndex,
              orderedCenters.indices.contains(currentIndex),
              abs(candidate - currentIndex) == 1 else {
            return candidate
        }
        let boundary = (
            orderedCenters[currentIndex] + orderedCenters[candidate]
        ) * 0.5
        let resolvedHysteresis = max(0, hysteresis)
        if candidate > currentIndex,
           pointerX < boundary + resolvedHysteresis {
            return currentIndex
        }
        if candidate < currentIndex,
           pointerX > boundary - resolvedHysteresis {
            return currentIndex
        }
        return candidate
    }
}

struct ClipReorderTouchpadView: View {
    var filmstripTopInset: CGFloat = 0
    let onSelect: (String) -> Void
    let onMove: (String, Int) -> Bool
    let onDragEnded: () -> Void
    let onReset: () -> Void
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let onDelete: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @EnvironmentObject private var clipReorderModeCoordinator: ClipReorderModeCoordinator
    @GestureState private var activeGestureClipID: String?
    @State private var thumbnailFrames: [String: CGRect] = [:]
    @State private var resolvedAspectRatioByClipID: [String: CGFloat] = [:]
    @State private var draggedClipID: String?
    @State private var draggedClipIndex: Int?
    @State private var dragGrabOffsetFromCenter: CGSize?
    @State private var insertionTargetIndex: Int?
    @State private var stripViewportWidth: CGFloat = 0
    @State private var edgeAutoScrollAccumulator: CGFloat = 0
    @State private var orderedTargetCenters: [CGFloat] = []
    @State private var cachedMedianThumbnailWidth: CGFloat = 120
    @State private var orderedClipIDs: [String] = []
    @State private var edgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var scrollRequestClipID: String?
    @State private var scrollRequestAnchor = UnitPoint.center
    @State private var scrollRequestIsAnimated = true
    @State private var scrollRequestRevision = 0
    @State private var filmstripScrollPosition = ScrollPosition()
    @State private var filmstripScrollMetrics = ClipReorderFilmstripScrollMetrics.zero
    @State private var selectionScrollSuppressionClipID: String?
    @State private var lastQualifiedDragEnd: (clipID: String, uptime: TimeInterval)?
    // Keep the 240 Hz pointer publisher out of this parent view's observation
    // graph. Only the lifted-thumbnail child subscribes to it.
    @State private var dragPointerState = ClipReorderDragPointerState()
    @State private var inputLatencyRecorder = ClipReorderLatencyRecorder()

    private var presentation: ClipReorderModePresentation {
        clipReorderModeCoordinator.presentation
    }

    var body: some View {
        let moveAvailability = ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: selectedIndex,
            clipCount: presentation.orderedThumbnails.count,
            isDragActive: draggedClipID != nil
                || presentation.draggedClipID != nil
        )
        GeometryReader { proxy in
            let horizontalPadding: CGFloat = proxy.size.width < 600 ? 10 : 14
            let layout = ClipReorderTouchpadLayout.resolve(
                containerHeight: proxy.size.height,
                requestedTopInset: filmstripTopInset + 12
            )

            ZStack(alignment: .bottom) {
                editorInterfaceSettings.palette.touchWidgetBase
                    .contentShape(Rectangle())

                VStack(spacing: 8) {
                    filmstrip(
                        thumbnailHeight: layout.thumbnailHeight,
                        columnHeight: layout.columnHeight
                    )
                    .frame(height: layout.filmstripHeight)
                    .padding(.top, layout.topInset)

                    HStack(spacing: proxy.size.width < 600 ? 6 : 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(appUILocalization.text(AppUIStrings.clipReorderModeButtonTitle))
                                .font(.system(size: 11, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                            Text(selectionPositionText)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                        }
                        .foregroundStyle(editorInterfaceSettings.palette.controlIslandMutedText)
                        .frame(
                            width: proxy.size.width < 600 ? 62 : 104,
                            alignment: .leading
                        )

                        moveButton(
                            systemName: "arrow.left",
                            accessibilityLabel: AppUIStrings.clipReorderMoveLeftTitle,
                            enabled: moveAvailability.canMoveLeft,
                            action: { moveSelection(by: -1) }
                        )
                        moveButton(
                            systemName: "arrow.right",
                            accessibilityLabel: AppUIStrings.clipReorderMoveRightTitle,
                            enabled: moveAvailability.canMoveRight,
                            action: { moveSelection(by: 1) }
                        )

                        filmstripSeekBar
                            .frame(maxWidth: .infinity)

                        actionButton(
                            title: AppUIStrings.clipReorderResetTitle,
                            isPrimary: false,
                            compact: proxy.size.width < 600,
                            enabled: presentation.hasChanges && draggedClipID == nil,
                            action: resetOrder
                        )

                        actionButton(
                            title: AppUIStrings.deleteNLEClipCancelButtonTitle,
                            isPrimary: false,
                            compact: proxy.size.width < 600,
                            action: onCancel
                        )
                        actionButton(
                            title: AppUIStrings.projectCardRenameConfirmTitle,
                            isPrimary: true,
                            compact: proxy.size.width < 600,
                            action: onConfirm
                        )

                        deleteButton
                            .frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.bottom, 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear {
            orderedClipIDs = presentation.orderedThumbnails.map(\.id)
            requestScroll(to: presentation.activeClipID, anchor: .center)
        }
        .onChange(of: presentation.orderedThumbnails.map(\.id)) { _, clipIDs in
            guard orderedClipIDs != clipIDs else { return }
            orderedClipIDs = clipIDs
            refreshOrderedTargetCenters()
            if let draggedClipID {
                draggedClipIndex = clipIDs.firstIndex(of: draggedClipID)
            }
        }
        .onChange(of: presentation.activeClipID) { _, clipID in
            guard draggedClipID == nil else { return }
            if selectionScrollSuppressionClipID == clipID {
                selectionScrollSuppressionClipID = nil
                return
            }
            selectionScrollSuppressionClipID = nil
            requestScroll(to: clipID, anchor: .center)
        }
        .onChange(of: activeGestureClipID) { previousClipID, currentClipID in
            guard ClipReorderDragGestureLifecyclePolicy.shouldEndLocalDrag(
                previousGestureClipID: previousClipID,
                currentGestureClipID: currentClipID,
                locallyDraggedClipID: draggedClipID
            ) else { return }
            // SwiftUI may clear GestureState before the gesture's onEnded
            // callback. Settle both the local lift and the coordinator here so
            // a cancelled recognizer cannot leave a stale draggedClipID that
            // blocks the next drag.
            endDragIfNeeded(selectAfterDrop: false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget.trackpad.clip_reorder")
        .accessibilityLabel(appUILocalization.text(AppUIStrings.clipReorderModeButtonTitle))
        .accessibilityAction(.escape, onCancel)
        .onDisappear {
            endDragIfNeeded(selectAfterDrop: false)
        }
    }

    private func filmstrip(
        thumbnailHeight: CGFloat,
        columnHeight: CGFloat
    ) -> some View {
        ScrollViewReader { scrollProxy in
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(Array(presentation.orderedThumbnails.enumerated()), id: \.element.id) {
                                index, descriptor in
                                thumbnail(
                                    descriptor,
                                    index: index,
                                    height: thumbnailHeight,
                                    columnHeight: columnHeight,
                                    viewportWidth: proxy.size.width
                                )
                                .id(descriptor.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .animation(
                            draggedClipID == nil
                                ? .interactiveSpring(
                                    response: 0.22,
                                    dampingFraction: 0.88,
                                    blendDuration: 0.08
                                )
                                : nil,
                            value: presentation.orderedThumbnails.map(\.id)
                        )
                    }
                    .scrollPosition($filmstripScrollPosition)
                    .onScrollGeometryChange(
                        for: ClipReorderFilmstripScrollMetrics.self,
                        of: { geometry in
                            ClipReorderFilmstripScrollMetrics(
                                contentOffsetX: max(0, geometry.contentOffset.x),
                                contentWidth: max(0, geometry.contentSize.width),
                                viewportWidth: max(0, geometry.containerSize.width)
                            )
                        },
                        action: { _, metrics in
                            filmstripScrollMetrics = metrics
                        }
                    )
                    .coordinateSpace(name: "clip_reorder_filmstrip")
                    .scrollDisabled(draggedClipID != nil)
                    .onAppear {
                        stripViewportWidth = proxy.size.width
                    }
                    .onChange(of: proxy.size.width) { _, width in
                        stripViewportWidth = width
                    }
                    .onChange(of: scrollRequestRevision) { _, _ in
                        guard let scrollRequestClipID else { return }
                        if scrollRequestIsAnimated {
                            withAnimation(.easeOut(duration: 0.16)) {
                                scrollProxy.scrollTo(
                                    scrollRequestClipID,
                                    anchor: scrollRequestAnchor
                                )
                            }
                        } else {
                            scrollProxy.scrollTo(
                                scrollRequestClipID,
                                anchor: scrollRequestAnchor
                            )
                        }
                    }

                    if let draggedClipID,
                       let descriptor = presentation.orderedThumbnails.first(where: {
                           $0.id == draggedClipID
                       }),
                       let frame = thumbnailFrames[draggedClipID] {
                        ClipReorderLiftedThumbnailMotionHost(
                            pointerState: dragPointerState,
                            fallbackPosition: CGPoint(x: frame.midX, y: frame.midY),
                            grabOffsetFromCenter: dragGrabOffsetFromCenter ?? .zero
                        ) {
                            liftedThumbnail(
                                descriptor,
                                index: presentation.orderedThumbnails.firstIndex(where: {
                                    $0.id == draggedClipID
                                }) ?? 0,
                                height: thumbnailHeight,
                                columnHeight: columnHeight
                            )
                        }
                        .allowsHitTesting(false)
                        .zIndex(100)
                    }
                }
            }
        }
        .onPreferenceChange(ClipReorderThumbnailFramePreferenceKey.self) {
            updateThumbnailGeometry($0)
        }
    }

    private func thumbnail(
        _ descriptor: ClipReorderThumbnailDescriptor,
        index: Int,
        height: CGFloat,
        columnHeight: CGFloat,
        viewportWidth: CGFloat
    ) -> some View {
        let aspectRatio = resolvedAspectRatioByClipID[descriptor.id]
            ?? descriptor.aspectRatio
        let thumbnailSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: height,
            aspectRatio: aspectRatio
        )
        let isDragging = draggedClipID == descriptor.id
        let isSelected = descriptor.id == presentation.activeClipID
        let showsInsertionGuide = draggedClipID != nil
            && insertionTargetIndex == index
            && !isDragging
        let subtitleViewportHeight = min(
            ClipEditSubtitleViewport.viewportHeight,
            max(0, columnHeight - thumbnailSize.height - 6)
        )
        return VStack(alignment: .leading, spacing: 6) {
            thumbnailArtwork(
                descriptor,
                index: index,
                size: thumbnailSize,
                isDragging: isDragging,
                isSelected: isSelected
            )
            .contentShape(Rectangle())
            .simultaneousGesture(
                thumbnailGesture(
                    descriptor: descriptor,
                    viewportWidth: viewportWidth
                )
            )
            .onTapGesture { selectFromTap(descriptor.id) }

            ClipEditSubtitleViewport(
                clipID: descriptor.id,
                texts: descriptor.subtitleTexts,
                onSelect: { selectFromTap(descriptor.id) },
                onHorizontalPan: { delta in
                    setFilmstripOffset(filmstripScrollMetrics.contentOffsetX - delta)
                }
            )
            .frame(height: subtitleViewportHeight, alignment: .top)
            .clipped()

            ClipEditHorizontalPanLane(
                clipID: descriptor.id,
                onHorizontalPan: { delta in
                    setFilmstripOffset(filmstripScrollMetrics.contentOffsetX - delta)
                }
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: thumbnailSize.width, height: columnHeight, alignment: .top)
        // Measure the layout slot before the drag transform. When the HStack
        // reorders, `updateThumbnailGeometry` can compensate the base-center
        // change and keep the lifted card locked under the finger.
        .background(
            GeometryReader { itemProxy in
                Color.clear.preference(
                    key: ClipReorderThumbnailFramePreferenceKey.self,
                    value: [
                        descriptor.id: itemProxy.frame(
                            in: .named("clip_reorder_filmstrip")
                        )
                    ]
                )
            }
        )
        .overlay(alignment: .leading) {
            if showsInsertionGuide {
                Capsule()
                    .fill(editorInterfaceSettings.palette.destructiveAccent)
                    .frame(width: 4, height: columnHeight)
                    .offset(x: -7)
                    .allowsHitTesting(false)
            }
        }
        .opacity(isDragging ? 0 : 1)
        .zIndex(isDragging ? 10 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(descriptor.displayName)
        .accessibilityValue("\(index + 1)")
        .accessibilityHint(appUILocalization.text(AppUIStrings.clipReorderModeHint))
        .accessibilityAction(
            named: Text(
                appUILocalization.text(AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle)
            )
        ) {
            guard index > 0 else { return }
            onSelect(descriptor.id)
            _ = onMove(descriptor.id, index - 1)
            onDragEnded()
            requestScroll(to: descriptor.id, anchor: .center)
        }
        .accessibilityAction(
            named: Text(
                appUILocalization.text(AppUIStrings.timelineTrackpadSpecialScriptNextTitle)
            )
        ) {
            guard index + 1 < presentation.orderedThumbnails.count else { return }
            onSelect(descriptor.id)
            _ = onMove(descriptor.id, index + 1)
            onDragEnded()
            requestScroll(to: descriptor.id, anchor: .center)
        }
        .accessibilityIdentifier("button.trackpad.clip_reorder.thumbnail.\(descriptor.id)")
    }

    private func liftedThumbnail(
        _ descriptor: ClipReorderThumbnailDescriptor,
        index: Int,
        height: CGFloat,
        columnHeight: CGFloat
    ) -> some View {
        let aspectRatio = resolvedAspectRatioByClipID[descriptor.id]
            ?? descriptor.aspectRatio
        let thumbnailSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: height,
            aspectRatio: aspectRatio
        )
        return VStack(alignment: .leading, spacing: 6) {
            thumbnailArtwork(
                descriptor,
                index: index,
                size: thumbnailSize,
                isDragging: true,
                isSelected: true
            )
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(descriptor.subtitleTexts.prefix(3).enumerated()), id: \.offset) {
                    _, text in
                    Text(text)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
        }
        .frame(width: thumbnailSize.width, height: columnHeight, alignment: .top)
        .shadow(color: Color.black.opacity(0.60), radius: 12)
        .scaleEffect(1.04)
        .accessibilityHidden(true)
    }

    private func thumbnailArtwork(
        _ descriptor: ClipReorderThumbnailDescriptor,
        index: Int,
        size: CGSize,
        isDragging: Bool,
        isSelected: Bool
    ) -> some View {
        let originalIndex = presentation.sourceClipIDs.firstIndex(of: descriptor.id)
        return ZStack(alignment: .topLeading) {
            ClipReorderThumbnailImage(
                descriptor: descriptor,
                displaySize: size,
                isPriority: isSelected || isDragging,
                onAspectRatioResolved: { resolvedAspectRatio in
                    applyResolvedAspectRatio(resolvedAspectRatio, for: descriptor.id)
                }
            )
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.72))
                .clipShape(Capsule())
                .padding(5)
        }
        .overlay(alignment: .bottomTrailing) {
            if presentation.hasChanges,
               let originalIndex,
               originalIndex != index {
                Text("\(originalIndex + 1)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.72))
                    .clipShape(Capsule())
                    .padding(5)
                    .opacity(0.5)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(
                    isDragging
                        ? editorInterfaceSettings.palette.destructiveAccent
                        : isSelected
                            ? editorInterfaceSettings.palette.clipReorderSelectionAccent
                            : editorInterfaceSettings.palette.controlIslandDivider,
                    lineWidth: isDragging
                        ? ClipReorderSelectionHighlightPolicy.draggingLineWidth
                        : isSelected
                            ? ClipReorderSelectionHighlightPolicy.selectionLineWidth
                            : 1
                )
        )
        .shadow(
            color: Color.black.opacity(isDragging ? 0.60 : 0.24),
            radius: isDragging ? 12 : 3
        )
    }

    private func thumbnailGesture(
        descriptor: ClipReorderThumbnailDescriptor,
        viewportWidth: CGFloat
    ) -> some Gesture {
        LongPressGesture(
            minimumDuration: ClipReorderDragActivationPolicy.minimumPressDuration,
            maximumDistance: 12
        )
            .sequenced(
                before: DragGesture(
                    minimumDistance: 0,
                    coordinateSpace: .named("clip_reorder_filmstrip")
                )
            )
            .updating($activeGestureClipID) { phase, activeClipID, _ in
                switch phase {
                case .first, .second:
                    // Keep the same stable ID for both the press and drag
                    // stages so a layout retarget cannot look like a cancel.
                    activeClipID = descriptor.id
                }
            }
            .onChanged { phase in
                switch phase {
                case let .first(recognized):
                    if recognized {
                        beginDragIfNeeded(clipID: descriptor.id)
                    }
                case let .second(recognized, dragValue):
                    guard recognized else { return }
                    beginDragIfNeeded(clipID: descriptor.id)
                    if let dragValue {
                        updateDrag(
                            clipID: descriptor.id,
                            value: dragValue,
                            viewportWidth: viewportWidth
                        )
                    }
                }
            }
            .onEnded { _ in
                endDragIfNeeded(selectAfterDrop: true)
            }
    }

    private func beginDragIfNeeded(clipID: String) {
        guard draggedClipID != clipID else { return }
        inputLatencyRecorder.begin()
        draggedClipID = clipID
        dragPointerState.reset()
        dragGrabOffsetFromCenter = nil
        let sourceIndex = orderedClipIDs.firstIndex(of: clipID)
        draggedClipIndex = sourceIndex
        insertionTargetIndex = sourceIndex
        refreshOrderedTargetCenters()
        edgeAutoScrollAccumulator = 0
        edgeAutoScrollClock.configure { dt in
            consumeEdgeAutoScrollTick(dt)
        }
        edgeAutoScrollClock.start()
    }

    private func updateDrag(
        clipID: String,
        value: DragGesture.Value,
        viewportWidth: CGFloat
    ) {
        let inputStartedUptime = ProcessInfo.processInfo.systemUptime
        defer {
            inputLatencyRecorder.record(
                milliseconds: (
                    ProcessInfo.processInfo.systemUptime - inputStartedUptime
                ) * 1_000
            )
        }
        guard value.location.x.isFinite,
              value.location.y.isFinite else {
            return
        }
        if dragGrabOffsetFromCenter == nil,
           let frame = thumbnailFrames[clipID],
           let grabOffset = ClipReorderDragGeometryPolicy.grabOffset(
               startLocation: value.startLocation,
               frame: frame
           ) {
            dragGrabOffsetFromCenter = grabOffset
        }
        dragPointerState.publish(value.location)
        if stripViewportWidth != viewportWidth {
            stripViewportWidth = viewportWidth
        }
        if let targetIndex = nearestTargetIndex(to: value.location),
           targetIndex != draggedClipIndex {
            insertionTargetIndex = targetIndex
            moveDraggedClip(clipID: clipID, to: targetIndex)
        }
    }

    private func consumeEdgeAutoScrollTick(_ dt: TimeInterval) {
        guard let draggedClipID,
              let dragViewportX = dragPointerState.location?.x,
              stripViewportWidth > 0,
              let sourceIndex = draggedClipIndex else {
            return
        }
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: dragViewportX,
            viewportWidth: stripViewportWidth
        )
        guard velocity != 0 else {
            edgeAutoScrollAccumulator = 0
            return
        }
        edgeAutoScrollAccumulator += abs(velocity) * CGFloat(dt)
        let stepDistance = max(42, cachedMedianThumbnailWidth * 0.42)
        guard edgeAutoScrollAccumulator >= stepDistance else { return }
        edgeAutoScrollAccumulator.formTruncatingRemainder(dividingBy: stepDistance)

        let direction = velocity > 0 ? -1 : 1
        let targetIndex = sourceIndex + direction
        guard orderedClipIDs.indices.contains(targetIndex) else { return }
        insertionTargetIndex = targetIndex
        moveDraggedClip(clipID: draggedClipID, to: targetIndex)
        requestScroll(
            to: draggedClipID,
            anchor: direction < 0 ? .leading : .trailing,
            animated: false
        )
    }

    @discardableResult
    private func moveDraggedClip(clipID: String, to targetIndex: Int) -> Bool {
        guard let sourceIndex = draggedClipID == clipID
                ? draggedClipIndex
                : orderedClipIDs.firstIndex(of: clipID),
              orderedClipIDs.indices.contains(targetIndex),
              sourceIndex != targetIndex else {
            return false
        }
        // The coordinator is the synchronous stable-ID source of truth. The
        // local array is only a gesture cache; updating it before the callback
        // could leave the filmstrip one permutation ahead when a stale or
        // invalid move is rejected.
        guard onMove(clipID, targetIndex) else {
            return false
        }
        let movedClipID = orderedClipIDs.remove(at: sourceIndex)
        orderedClipIDs.insert(movedClipID, at: targetIndex)
        // A single drag can cross several slots before SwiftUI delivers the
        // `onChange` for the coordinator presentation. Rebase the pure target
        // centers now so the next pointer sample resolves against the order we
        // just published, including a middle -> other -> final-slot sweep.
        refreshOrderedTargetCenters()
        if draggedClipID == clipID {
            draggedClipIndex = targetIndex
        }
        return true
    }

    private func endDragIfNeeded(selectAfterDrop: Bool) {
        guard let droppedClipID = resetLocalDragState() else { return }
        let inputLatency = inputLatencyRecorder.finish()
        Task.detached(priority: .utility) {
            let budget = InteractionFrameBudgetPolicy.budgetMilliseconds()
            AutomationLogger.shared.log(
                "nle_clip_edit_input_latency",
                fields: [
                    "clip_id": .string(droppedClipID),
                    "sample_count": .int(inputLatency.sampleCount),
                    "retained_sample_count": .int(inputLatency.retainedSampleCount),
                    "p50_ms": .double(inputLatency.p50Milliseconds),
                    "p95_ms": .double(inputLatency.p95Milliseconds),
                    "max_ms": .double(inputLatency.maximumMilliseconds),
                    "budget_ms": .double(budget),
                    "status": .string(
                        inputLatency.p95Milliseconds <= budget
                            && inputLatency.maximumMilliseconds <= budget
                            ? "ok"
                            : "over_budget"
                    )
                ]
            )
        }
        lastQualifiedDragEnd = (
            clipID: droppedClipID,
            uptime: ProcessInfo.processInfo.systemUptime
        )
        onDragEnded()
        if selectAfterDrop {
            onSelect(droppedClipID)
            requestScroll(to: droppedClipID, anchor: .center, animated: false)
        }
    }

    private func selectFromTap(_ clipID: String) {
        guard draggedClipID == nil else { return }
        if let lastQualifiedDragEnd,
           lastQualifiedDragEnd.clipID == clipID,
           ProcessInfo.processInfo.systemUptime - lastQualifiedDragEnd.uptime < 0.25 {
            self.lastQualifiedDragEnd = nil
            return
        }
        lastQualifiedDragEnd = nil
        selectionScrollSuppressionClipID = clipID
        onSelect(clipID)
    }

    @discardableResult
    private func resetLocalDragState() -> String? {
        guard let droppedClipID = draggedClipID else {
            edgeAutoScrollClock.stop()
            return nil
        }
        edgeAutoScrollClock.stop()
        draggedClipID = nil
        draggedClipIndex = nil
        let pendingThumbnailFrames = dragPointerState.consumePendingThumbnailFrames()
        let pendingAspectRatios = dragPointerState.consumePendingAspectRatios()
        dragPointerState.reset()
        dragGrabOffsetFromCenter = nil
        insertionTargetIndex = nil
        edgeAutoScrollAccumulator = 0
        if let pendingThumbnailFrames,
           pendingThumbnailFrames != thumbnailFrames {
            thumbnailFrames = pendingThumbnailFrames
            refreshOrderedTargetCenters()
        }
        if !pendingAspectRatios.isEmpty {
            resolvedAspectRatioByClipID.merge(
                pendingAspectRatios,
                uniquingKeysWith: { _, latest in latest }
            )
        }
        return droppedClipID
    }

    private func nearestTargetIndex(to location: CGPoint) -> Int? {
        ClipReorderTargetIndexResolver.targetIndex(
            pointerX: location.x,
            orderedCenters: orderedTargetCenters,
            currentIndex: insertionTargetIndex,
            hysteresis: min(14, max(4, cachedMedianThumbnailWidth * 0.04))
        )
    }

    private func updateThumbnailGeometry(_ frames: [String: CGRect]) {
        guard !frames.isEmpty,
              frames.values.allSatisfy({
                  ClipReorderDragGeometryPolicy.isUsable(frame: $0)
              }),
              frames != thumbnailFrames else {
            return
        }
        guard draggedClipID == nil else {
            dragPointerState.retainPendingThumbnailFrames(frames)
            return
        }
        thumbnailFrames = frames
        refreshOrderedTargetCenters()
        let widths = frames.values.map(\.width).sorted()
        cachedMedianThumbnailWidth = widths.isEmpty
            ? 120
            : widths[widths.count / 2]
    }

    private func refreshOrderedTargetCenters() {
        orderedTargetCenters = ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: orderedClipIDs,
            framesByClipID: thumbnailFrames
        ) ?? []
    }

    private func applyResolvedAspectRatio(
        _ aspectRatio: CGFloat,
        for clipID: String
    ) {
        guard ClipReorderThumbnailLayoutPolicy.isUsable(
            aspectRatio: aspectRatio
        ), resolvedAspectRatioByClipID[clipID] != aspectRatio else {
            return
        }
        guard draggedClipID == nil else {
            dragPointerState.retainPendingAspectRatio(
                aspectRatio,
                for: clipID
            )
            return
        }
        resolvedAspectRatioByClipID[clipID] = aspectRatio
    }

    private var selectedIndex: Int? {
        guard let activeClipID = presentation.activeClipID else { return nil }
        return presentation.orderedThumbnails.firstIndex { $0.id == activeClipID }
    }

    private var selectionPositionText: String {
        let total = presentation.orderedThumbnails.count
        guard let selectedIndex else { return "-- / \(max(0, total))" }
        let width = max(2, String(total).count)
        return String(format: "%0*d / %0*d", width, selectedIndex + 1, width, total)
    }

    private func moveSelection(by delta: Int) {
        guard let selectedIndex,
              let activeClipID = presentation.activeClipID else {
            return
        }
        let targetIndex = selectedIndex + delta
        guard presentation.orderedThumbnails.indices.contains(targetIndex) else { return }
        orderedClipIDs = presentation.orderedThumbnails.map(\.id)
        moveDraggedClip(clipID: activeClipID, to: targetIndex)
        onDragEnded()
        requestScroll(to: activeClipID, anchor: .center)
    }

    private func requestScroll(
        to clipID: String?,
        anchor: UnitPoint,
        animated: Bool = true
    ) {
        guard let clipID else { return }
        scrollRequestClipID = clipID
        scrollRequestAnchor = anchor
        scrollRequestIsAnimated = animated
        scrollRequestRevision &+= 1
    }

    private var filmstripSeekBar: some View {
        GeometryReader { proxy in
            let trackWidth = max(0, proxy.size.width)
            let maximumOffsetX = filmstripScrollMetrics.maximumOffsetX
            let thumbWidth = ClipReorderFilmstripSeekPolicy.thumbWidth(
                trackWidth: trackWidth,
                contentWidth: filmstripScrollMetrics.contentWidth,
                viewportWidth: filmstripScrollMetrics.viewportWidth
            )
            let travel = max(0, trackWidth - thumbWidth)
            let thumbOffset = maximumOffsetX > 0
                ? travel * filmstripScrollMetrics.contentOffsetX / maximumOffsetX
                : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(editorInterfaceSettings.palette.controlIslandDivider.opacity(0.55))
                    .frame(height: 6)
                Capsule()
                    .fill(editorInterfaceSettings.palette.primaryText.opacity(0.72))
                    .frame(width: thumbWidth, height: 12)
                    .offset(x: min(travel, max(0, thumbOffset)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        setFilmstripOffset(
                            ClipReorderFilmstripSeekPolicy.contentOffset(
                                locationX: value.location.x,
                                trackWidth: trackWidth,
                                thumbWidth: thumbWidth,
                                maximumOffsetX: maximumOffsetX
                            )
                        )
                    }
            )
            .opacity(maximumOffsetX > 0 ? 1 : 0.35)
            .allowsHitTesting(maximumOffsetX > 0)
            .accessibilityHidden(maximumOffsetX <= 0)
            .accessibilityElement()
            .accessibilityLabel(
                appUILocalization.text(AppUIStrings.clipReorderSeekBarTitle)
            )
            .accessibilityAdjustableAction { direction in
                let step = max(1, filmstripScrollMetrics.viewportWidth * 0.8)
                switch direction {
                case .increment:
                    setFilmstripOffset(filmstripScrollMetrics.contentOffsetX + step)
                case .decrement:
                    setFilmstripOffset(filmstripScrollMetrics.contentOffsetX - step)
                @unknown default:
                    break
                }
            }
        }
        .frame(minWidth: 44, minHeight: 38)
    }

    private func setFilmstripOffset(_ offsetX: CGFloat) {
        guard offsetX.isFinite else { return }
        let boundedOffset = min(
            filmstripScrollMetrics.maximumOffsetX,
            max(0, offsetX)
        )
        guard abs(boundedOffset - filmstripScrollMetrics.contentOffsetX) > 0.5 else {
            return
        }
        filmstripScrollPosition.scrollTo(x: boundedOffset)
    }

    private func resetOrder() {
        guard presentation.hasChanges, draggedClipID == nil else { return }
        onReset()
        requestScroll(to: presentation.activeClipID, anchor: .center)
    }

    private var deleteButton: some View {
        let isVisible = presentation.canDeleteSelection && draggedClipID == nil
        return Button(action: onDelete) {
            Image(systemName: "trash")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(editorInterfaceSettings.palette.controlIslandBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(editorInterfaceSettings.palette.controlIslandDivider, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .accessibilityHidden(!isVisible)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.deleteNLEClipButtonTitle))
        .accessibilityIdentifier("button.trackpad.clip_edit.delete")
    }

    private func moveButton(
        systemName: String,
        accessibilityLabel: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(
                    enabled
                        ? editorInterfaceSettings.palette.primaryText
                        : editorInterfaceSettings.palette.controlIslandMutedText.opacity(0.45)
                )
                .frame(width: 46, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(editorInterfaceSettings.palette.controlIslandBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(editorInterfaceSettings.palette.controlIslandDivider, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(appUILocalization.text(accessibilityLabel))
    }

    private func actionButton(
        title: String,
        isPrimary: Bool,
        compact: Bool = false,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(appUILocalization.text(title))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(
                    !enabled
                        ? editorInterfaceSettings.palette.controlIslandMutedText.opacity(0.45)
                        : isPrimary
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.primaryText
                )
                .padding(.horizontal, compact ? 10 : 18)
                .frame(minWidth: compact ? 60 : 76, minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            isPrimary
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : editorInterfaceSettings.palette.controlIslandBackground
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(
                            isPrimary
                                ? editorInterfaceSettings.palette.accentPrimaryBorder
                                : editorInterfaceSettings.palette.controlIslandDivider,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
