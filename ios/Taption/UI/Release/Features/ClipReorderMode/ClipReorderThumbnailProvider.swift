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
    private static let fallbackDisplayWidth: CGFloat = 62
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
        slotWidth: CGFloat
    ) -> CGSize {
        let maximumSize = ClipReorderThumbnailRenderPolicy.maximumDisplaySize
        if proposedHeight == 0 || slotWidth == 0 {
            return .zero
        }
        let hasUsableHeight = proposedHeight.isFinite && proposedHeight > 0
        let height = hasUsableHeight
            ? min(maximumSize.height, proposedHeight)
            : fallbackDisplayHeight
        let width = slotWidth.isFinite && slotWidth > 0
            ? min(maximumSize.width, slotWidth)
            : fallbackDisplayWidth
        return CGSize(width: width, height: height)
    }
}

nonisolated struct ClipReorderCardSlotLayout: Equatable {
    let horizontalInset: CGFloat
    let interCardSpacing: CGFloat
    let visibleSlotCount: Int
    let slotWidth: CGFloat

    func contentWidth(cardCount: Int) -> CGFloat {
        let count = max(0, cardCount)
        guard count > 0 else { return horizontalInset * 2 }
        return horizontalInset * 2
            + slotWidth * CGFloat(count)
            + interCardSpacing * CGFloat(max(0, count - 1))
    }

    func scrollOffset(cardIndex: Int, viewportWidth: CGFloat, anchorX: CGFloat) -> CGFloat {
        horizontalInset + CGFloat(cardIndex) * (slotWidth + interCardSpacing)
            + (slotWidth - viewportWidth) * anchorX
    }
}

nonisolated enum ClipReorderCardSlotLayoutPolicy {
    static let regularVisibleSlotCount = 8
    static let minimumHitWidth: CGFloat = 44

    static func resolve(
        viewportWidth: CGFloat,
        isCompact: Bool
    ) -> ClipReorderCardSlotLayout {
        let safeViewportWidth = viewportWidth.isFinite
            ? max(0, viewportWidth)
            : 0
        let horizontalInset = isCompact
            ? TaptionDesignMetrics.compactSpacing
            : TaptionDesignMetrics.standardPadding
        let interCardSpacing = isCompact
            ? TaptionDesignMetrics.compactSpacing
            : TaptionDesignMetrics.standardSpacing
        let availableWidth = max(0, safeViewportWidth - horizontalInset * 2)
        let visibleSlotCount: Int
        if isCompact {
            let eightCardMinimumWidth = minimumHitWidth
                * CGFloat(regularVisibleSlotCount)
                + interCardSpacing * CGFloat(regularVisibleSlotCount - 1)
            if availableWidth >= eightCardMinimumWidth {
                visibleSlotCount = regularVisibleSlotCount
            } else {
                let wholeCardCount = Int(floor(
                    (availableWidth + interCardSpacing)
                        / (minimumHitWidth + interCardSpacing)
                ))
                visibleSlotCount = max(1, wholeCardCount)
            }
        } else {
            visibleSlotCount = regularVisibleSlotCount
        }
        let totalSpacing = interCardSpacing
            * CGFloat(max(0, visibleSlotCount - 1))
        let resolvedWidth = (availableWidth - totalSpacing)
            / CGFloat(visibleSlotCount)
        return ClipReorderCardSlotLayout(
            horizontalInset: horizontalInset,
            interCardSpacing: interCardSpacing,
            visibleSlotCount: visibleSlotCount,
            slotWidth: max(minimumHitWidth, resolvedWidth)
        )
    }
}

nonisolated struct ClipReorderTouchpadLayout: Equatable {
    static let regularFooterHeight: CGFloat = 44
    static let compactFooterHeight: CGFloat = 92
    static let stackSpacing: CGFloat = 8
    static let bottomPadding: CGFloat = 12
    static let thumbnailFraction: CGFloat = 0.30
    static let maximumThumbnailHeight: CGFloat = 116
    static let minimumThumbnailHeight: CGFloat = 54
    static let compactTopInset: CGFloat = 12

    static var minimumCompleteHeight: CGFloat {
        compactFooterHeight
            + stackSpacing
            + bottomPadding
            + compactTopInset
            + minimumThumbnailHeight
            + ClipEditSubtitleViewportLayoutPolicy.cardSpacing
            + ClipEditSubtitleViewportLayoutPolicy.viewportHeight
            + ClipEditSubtitleViewportLayoutPolicy.cardSpacing
            + ClipEditSubtitleViewportLayoutPolicy.horizontalPanLaneHeight
    }

    let topInset: CGFloat
    let filmstripHeight: CGFloat
    let thumbnailHeight: CGFloat
    let columnHeight: CGFloat

    static func resolve(
        containerHeight: CGFloat,
        requestedTopInset: CGFloat,
        isCompact: Bool = false
    ) -> Self {
        let safeContainerHeight = containerHeight.isFinite
            ? max(0, containerHeight)
            : 0
        let footerHeight = isCompact ? compactFooterHeight : regularFooterHeight
        let availableHeight = max(
            0,
            safeContainerHeight - (footerHeight + stackSpacing + bottomPadding)
        )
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

    static func presentationHeight(
        containerHeight: CGFloat,
        isCompact: Bool
    ) -> CGFloat {
        let safeContainerHeight = containerHeight.isFinite
            ? max(0, containerHeight)
            : 0
        guard isCompact, safeContainerHeight > 0 else {
            return safeContainerHeight
        }
        return max(safeContainerHeight, minimumCompleteHeight)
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

nonisolated enum ClipEditSubtitleViewportLayoutPolicy {
    static let rowHeight: CGFloat = 20
    static let rowSpacing: CGFloat = TaptionDesignMetrics.compactSpacing
    static let cardSpacing: CGFloat = 6
    static let horizontalPanLaneHeight: CGFloat = 20
    static let maximumViewportHeight: CGFloat = 76
    static let viewportHeight = maximumViewportHeight

    static func naturalContentHeight(
        for rows: [ClipEditSubtitlePreviewRow]
    ) -> CGFloat {
        guard !rows.isEmpty else { return 0 }
        let textHeight = rows.reduce(CGFloat.zero) { partial, row in
            let lineCount = max(
                1,
                row.text.split(
                    separator: "\n",
                    omittingEmptySubsequences: false
                ).count
            )
            return partial + rowHeight * CGFloat(lineCount)
        }
        let groupGapHeight = rows.dropFirst().reduce(CGFloat.zero) { partial, row in
            partial + (row.startsNewGroup ? cardSpacing : 0)
        }
        return textHeight + groupGapHeight
    }

    static func viewportHeight(
        for rows: [ClipEditSubtitlePreviewRow],
        availableHeight: CGFloat
    ) -> CGFloat {
        let safeAvailableHeight = availableHeight.isFinite
            ? max(0, availableHeight)
            : 0
        return safeAvailableHeight
    }

    static func maximumScrollOffset(
        contentHeight: CGFloat,
        viewportHeight: CGFloat
    ) -> CGFloat {
        guard contentHeight.isFinite, viewportHeight.isFinite else { return 0 }
        return max(0, contentHeight - max(0, viewportHeight))
    }

    static func maximumScrollOffset(rowCount: Int) -> CGFloat {
        let count = max(0, rowCount)
        guard count > 0 else { return 0 }
        let contentHeight = rowHeight * CGFloat(count)
            + rowSpacing * CGFloat(max(0, count - 1))
        return maximumScrollOffset(
            contentHeight: contentHeight,
            viewportHeight: viewportHeight
        )
    }
}

nonisolated enum ClipEditPanAxis: Equatable {
    case horizontal
    case vertical
}

nonisolated enum ClipEditPanAxisPolicy {
    static func lockedAxis(
        current: ClipEditPanAxis?,
        translation: CGSize
    ) -> ClipEditPanAxis? {
        if let current { return current }
        guard translation.width.isFinite,
              translation.height.isFinite,
              translation != .zero else {
            return nil
        }
        return abs(translation.width) > abs(translation.height)
            ? .horizontal
            : .vertical
    }
}

nonisolated struct ClipEditPanEvent: Equatable, Sendable {
    let translation: CGSize
    let startLocation: CGPoint
    let location: CGPoint
}

private struct ClipEditSubtitleViewport: View {
    let clipID: String
    let rows: [ClipEditSubtitlePreviewRow]
    let viewportHeight: CGFloat
    let onSelect: (UUID) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        // The native scroll view is the sole vertical position owner. A manual
        // drag must not write scrollTo while UIKit is integrating the same pan.
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0, row.startsNewGroup {
                        Color.clear
                            .frame(height: ClipEditSubtitleViewportLayoutPolicy.cardSpacing)
                    }
                    Text(row.text)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: ClipEditSubtitleViewportLayoutPolicy.rowHeight,
                            alignment: .leading
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let subtitleID = row.subtitleID { onSelect(subtitleID) }
                        }
                }
            }
        }
        .frame(height: max(0, viewportHeight), alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("list.trackpad.clip_edit.subtitles.\(clipID)")
    }
}

private struct ClipEditHorizontalPanLane: View {
    let clipID: String
    let onHorizontalPan: (ClipEditPanEvent?) -> Void

    @State private var panAxis: ClipEditPanAxis?
    @GestureState private var isPanGestureActive = false

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($isPanGestureActive) { _, active, _ in
                        active = true
                    }
                    .onChanged { value in
                        panAxis = ClipEditPanAxisPolicy.lockedAxis(
                            current: panAxis,
                            translation: value.translation
                        )
                        guard panAxis == .horizontal else { return }
                        onHorizontalPan(
                            ClipEditPanEvent(
                                translation: value.translation,
                                startLocation: value.startLocation,
                                location: value.location
                            )
                        )
                    }
                    .onEnded { value in
                        if panAxis == .horizontal {
                            onHorizontalPan(
                                ClipEditPanEvent(
                                    translation: value.translation,
                                    startLocation: value.startLocation,
                                    location: value.location
                                )
                            )
                        }
                        resetPanState()
                    }
            )
            .onChange(of: isPanGestureActive) { _, active in
                if !active { resetPanState() }
            }
            .onDisappear(perform: resetPanState)
            .accessibilityIdentifier("trackpad.clip_edit.horizontal_pan.\(clipID)")
    }

    private func resetPanState() {
        onHorizontalPan(nil)
        panAxis = nil
    }
}

nonisolated enum ClipReorderDragActivationPolicy {
    static let promotionDistance: CGFloat = 8

    static func reachesPromotionThreshold(_ translation: CGSize) -> Bool {
        guard translation.width.isFinite, translation.height.isFinite else {
            return false
        }
        return hypot(translation.width, translation.height) >= promotionDistance
    }
}

@MainActor
final class ClipReorderFilmstripScrollDriver {
    weak var scrollView: UIScrollView?

    @discardableResult
    func scroll(to offsetX: CGFloat) -> CGFloat? {
        guard offsetX.isFinite, let scrollView else { return nil }
        let offset = min(max(0, offsetX), max(0, scrollView.contentSize.width - scrollView.bounds.width))
        scrollView.setContentOffset(CGPoint(x: offset, y: scrollView.contentOffset.y), animated: false)
        return offset
    }
}

private struct ClipReorderFilmstripScrollResolver: UIViewRepresentable {
    let driver: ClipReorderFilmstripScrollDriver

    func makeUIView(context: Context) -> ResolverView {
        let view = ResolverView()
        view.driver = driver
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: ResolverView, context: Context) {
        view.driver = driver
        view.resolve()
    }

    final class ResolverView: UIView {
        weak var driver: ClipReorderFilmstripScrollDriver?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolve()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            resolve()
        }

        func resolve() {
            var ancestor = superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView {
                    driver?.scrollView = scrollView
                    return
                }
                ancestor = view.superview
            }
        }
    }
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

nonisolated struct ClipReorderFilmstripSeekGeometry: Equatable, Sendable {
    static let zero = Self(trackWidth: 0, thumbWidth: 0, maximumOffsetX: 0)

    let trackWidth: CGFloat
    let thumbWidth: CGFloat
    let maximumOffsetX: CGFloat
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
        return contentOffset(
            thumbOriginX: thumbOrigin,
            travel: travel,
            maximumOffsetX: maximumOffsetX
        )
    }

    static func translatedContentOffset(
        startOffsetX: CGFloat,
        translationX: CGFloat,
        trackWidth: CGFloat,
        thumbWidth: CGFloat,
        maximumOffsetX: CGFloat
    ) -> CGFloat {
        guard startOffsetX.isFinite,
              trackWidth.isFinite,
              thumbWidth.isFinite,
              maximumOffsetX.isFinite,
              translationX.isFinite,
              trackWidth > 0,
              thumbWidth >= 0,
              maximumOffsetX > 0 else {
            return 0
        }

        let boundedStartOffset = min(maximumOffsetX, max(0, startOffsetX))
        let travel = max(0, trackWidth - thumbWidth)
        guard travel > 0 else { return boundedStartOffset }

        let startThumbOrigin = travel * boundedStartOffset / maximumOffsetX
        let translatedThumbOrigin = min(
            travel,
            max(0, startThumbOrigin - translationX)
        )
        return contentOffset(
            thumbOriginX: translatedThumbOrigin,
            travel: travel,
            maximumOffsetX: maximumOffsetX
        )
    }

    private static func contentOffset(
        thumbOriginX: CGFloat,
        travel: CGFloat,
        maximumOffsetX: CGFloat
    ) -> CGFloat {
        maximumOffsetX * thumbOriginX / travel
    }
}

private struct ClipReorderFilmstripSeekGeometryPreferenceKey: PreferenceKey {
    static let defaultValue = ClipReorderFilmstripSeekGeometry.zero

    static func reduce(
        value: inout ClipReorderFilmstripSeekGeometry,
        nextValue: () -> ClipReorderFilmstripSeekGeometry
    ) {
        value = nextValue()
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

    @Environment(\.displayScale) private var displayScale
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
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
                    editorInterfaceSettings.palette.surfaceRecessed
                    Image(systemName: "film")
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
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
        }
    }
}

@MainActor
final class ClipReorderDragPointerState: ObservableObject {
    @Published private(set) var location: CGPoint?
    private var pendingThumbnailFrames: [String: CGRect]?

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

    func reset() {
        location = nil
        pendingThumbnailFrames = nil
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
        spacing: CGFloat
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
    let onSelectSubtitle: (UUID) -> Void
    let onMove: (String, Int) -> Bool
    let onDragEnded: () -> Void
    let onReset: () -> Void
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let onDelete: () -> Void
    let canUndo: Bool
    let onUndo: () -> Void
    let canRedo: Bool
    let onRedo: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @EnvironmentObject private var clipReorderModeCoordinator: ClipReorderModeCoordinator
    @GestureState private var activeGestureClipID: String?
    @State private var thumbnailFrames: [String: CGRect] = [:]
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
    @State private var filmstripScrollDriver = ClipReorderFilmstripScrollDriver()
    @State private var filmstripScrollMetrics = ClipReorderFilmstripScrollMetrics.zero
    @State private var filmstripSeekGeometry = ClipReorderFilmstripSeekGeometry.zero
    @State private var horizontalPanOwnerClipID: String?
    @State private var horizontalPanStartOffsetX: CGFloat?
    @State private var lastQualifiedDragEnd: (clipID: String, uptime: TimeInterval)?
    // Keep the 240 Hz pointer publisher out of this parent view's observation
    // graph. Only the lifted-thumbnail child subscribes to it.
    @State private var dragPointerState = ClipReorderDragPointerState()
    @State private var inputLatencyRecorder = ClipReorderLatencyRecorder()
    @State private var isMoveEnabled = false
    @State private var subtitleAreaDragAxis: ClipEditPanAxis?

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
            let isCompact = proxy.size.width < 600
            let horizontalPadding: CGFloat = isCompact ? 10 : 14
            let layout = ClipReorderTouchpadLayout.resolve(
                containerHeight: proxy.size.height,
                requestedTopInset: filmstripTopInset
                    + ClipReorderTouchpadLayout.compactTopInset,
                isCompact: isCompact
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

                    footer(moveAvailability: moveAvailability, isCompact: isCompact)
                        .padding(.horizontal, horizontalPadding)
                }
                .padding(.bottom, 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear {
            isMoveEnabled = false
            orderedClipIDs = presentation.orderedThumbnails.map(\.id)
            requestScroll(to: presentation.activeClipID, anchor: .center)
        }
        .onChange(of: presentation.orderedThumbnails.map(\.id)) { _, clipIDs in
            guard orderedClipIDs != clipIDs else { return }
            orderedClipIDs = clipIDs
            if let horizontalPanOwnerClipID,
               !clipIDs.contains(horizontalPanOwnerClipID) {
                resetHorizontalPanOwner()
            }
            refreshOrderedTargetCenters()
            if let draggedClipID {
                draggedClipIndex = clipIDs.firstIndex(of: draggedClipID)
            }
        }
        .onReceive(clipReorderModeCoordinator.navigationTargets) { clipID in
            guard draggedClipID == nil else { return }
            requestScroll(to: clipID, anchor: .center, animated: false)
        }
        .onChange(of: activeGestureClipID) { previousClipID, currentClipID in
            if currentClipID == nil { subtitleAreaDragAxis = nil }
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
        .onPreferenceChange(ClipReorderFilmstripSeekGeometryPreferenceKey.self) {
            guard filmstripSeekGeometry != $0 else { return }
            filmstripSeekGeometry = $0
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget.trackpad.clip_reorder")
        .accessibilityLabel(appUILocalization.text(AppUIStrings.clipReorderModeButtonTitle))
        .accessibilityAction(.escape, onCancel)
        .onDisappear {
            resetHorizontalPanOwner()
            endDragIfNeeded(selectAfterDrop: false)
        }
    }

    @ViewBuilder
    private func footer(
        moveAvailability: ClipReorderSelectionMoveAvailability,
        isCompact: Bool
    ) -> some View {
        if isCompact {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    selectionControls(moveAvailability: moveAvailability, compact: true)
                }
                .frame(height: 44)

                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    mutationControls(compact: true)
                }
                .frame(height: 44)
            }
            .frame(height: ClipReorderTouchpadLayout.compactFooterHeight)
        } else {
            HStack(spacing: 8) {
                selectionControls(moveAvailability: moveAvailability, compact: false)
                mutationControls(compact: false)
            }
            .frame(height: ClipReorderTouchpadLayout.regularFooterHeight)
        }
    }

    @ViewBuilder
    private func selectionControls(
        moveAvailability: ClipReorderSelectionMoveAvailability,
        compact: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(appUILocalization.text(AppUIStrings.clipReorderModeButtonTitle))
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(selectionPositionText)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(editorInterfaceSettings.palette.controlIslandMutedText)
        .frame(width: compact ? 62 : 104, alignment: .leading)

        SegmentTextToolButton(
            title: appUILocalization.text(AppUIStrings.segmentSelectionActionMoveTitle),
            accessibilityID: "button.trackpad.clip_edit.move_toggle",
            accessibilityLabel: appUILocalization.text(AppUIStrings.segmentSelectionActionMoveTitle),
            accentColor: isMoveEnabled
                ? editorInterfaceSettings.palette.clipReorderSelectionAccent
                : editorInterfaceSettings.palette.controlIslandMutedText,
            borderColor: isMoveEnabled
                ? editorInterfaceSettings.palette.clipReorderSelectionAccent
                : editorInterfaceSettings.palette.controlIslandSubtleStroke,
            size: TaptionControlMetrics.minimumTouchTargetHeight,
            fontSize: TaptionTypographyMetrics.metadataFontSize
        ) {
            isMoveEnabled.toggle()
        }
        .accessibilityAddTraits(isMoveEnabled ? .isSelected : [])

        moveButton(
            systemName: "arrow.left",
            accessibilityLabel: isMoveEnabled ? AppUIStrings.clipReorderMoveLeftTitle : AppUIStrings.clipReorderPreviousTitle,
            enabled: moveAvailability.canMoveLeft,
            action: { moveSelection(by: -1) }
        )
        moveButton(
            systemName: "arrow.right",
            accessibilityLabel: isMoveEnabled ? AppUIStrings.clipReorderMoveRightTitle : AppUIStrings.clipReorderNextTitle,
            enabled: moveAvailability.canMoveRight,
            action: { moveSelection(by: 1) }
        )

        filmstripSeekBar
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func mutationControls(compact: Bool) -> some View {
        actionButton(
            title: AppUIStrings.clipReorderResetTitle,
            isPrimary: false,
            compact: compact,
            enabled: presentation.hasChanges && draggedClipID == nil,
            action: resetOrder
        )
        historyButton(
            systemName: "arrow.uturn.backward",
            accessibilityID: "button.trackpad.clip_edit.undo",
            accessibilityLabel: "Undo",
            enabled: canUndo && draggedClipID == nil,
            action: onUndo
        )
        historyButton(
            systemName: "arrow.uturn.forward",
            accessibilityID: "button.trackpad.clip_edit.redo",
            accessibilityLabel: "Redo",
            enabled: canRedo && draggedClipID == nil,
            action: onRedo
        )
        actionButton(
            title: AppUIStrings.deleteNLEClipCancelButtonTitle,
            isPrimary: false,
            compact: compact,
            action: onCancel
        )
        actionButton(
            title: AppUIStrings.projectCardRenameConfirmTitle,
            isPrimary: true,
            compact: compact,
            action: onConfirm
        )
        deleteButton
            .frame(width: 44, height: 44)
    }

    private func filmstrip(
        thumbnailHeight: CGFloat,
        columnHeight: CGFloat
    ) -> some View {
        ScrollViewReader { scrollProxy in
            GeometryReader { proxy in
                let cardLayout = ClipReorderCardSlotLayoutPolicy.resolve(
                    viewportWidth: proxy.size.width,
                    isCompact: proxy.size.width < 600
                )
                ZStack(alignment: .topLeading) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(
                            alignment: .top,
                            spacing: cardLayout.interCardSpacing
                        ) {
                            ForEach(Array(presentation.orderedThumbnails.enumerated()), id: \.element.id) {
                                index, descriptor in
                                thumbnail(
                                    descriptor,
                                    index: index,
                                    slotWidth: cardLayout.slotWidth,
                                    height: thumbnailHeight,
                                    columnHeight: columnHeight,
                                    viewportWidth: proxy.size.width
                                )
                                .id(descriptor.id)
                            }
                        }
                        .padding(.horizontal, cardLayout.horizontalInset)
                        .background(ClipReorderFilmstripScrollResolver(driver: filmstripScrollDriver))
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
                    .scrollDisabled(true)
                    .onAppear {
                        stripViewportWidth = proxy.size.width
                        refreshOrderedTargetCenters(viewportWidth: proxy.size.width)
                    }
                    .onChange(of: proxy.size.width) { _, width in
                        guard stripViewportWidth != width else { return }
                        stripViewportWidth = width
                        refreshOrderedTargetCenters(viewportWidth: width)
                        requestScroll(
                            to: presentation.activeClipID,
                            anchor: .center,
                            animated: false
                        )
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
                                slotWidth: cardLayout.slotWidth,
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
        slotWidth: CGFloat,
        height: CGFloat,
        columnHeight: CGFloat,
        viewportWidth: CGFloat
    ) -> some View {
        let thumbnailSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: height,
            slotWidth: slotWidth
        )
        let isDragging = draggedClipID == descriptor.id
        let isSelected = descriptor.id == presentation.activeClipID
        let showsInsertionGuide = draggedClipID != nil
            && insertionTargetIndex == index
            && !isDragging
        let subtitleMaximumHeight = max(
            0,
            columnHeight
                - thumbnailSize.height
                - 2 * ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                - ClipEditSubtitleViewportLayoutPolicy.horizontalPanLaneHeight
        )
        let subtitleViewportHeight = ClipEditSubtitleViewportLayoutPolicy.viewportHeight(
            for: descriptor.subtitleRows,
            availableHeight: subtitleMaximumHeight
        )
        let horizontalPanLaneHeight = max(
            0,
            columnHeight
                - thumbnailSize.height
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                - subtitleViewportHeight
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
        )
        return VStack(
            alignment: .leading,
            spacing: ClipEditSubtitleViewportLayoutPolicy.cardSpacing
        ) {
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

            ClipEditSubtitleViewport(
                clipID: descriptor.id,
                rows: descriptor.subtitleRows,
                viewportHeight: subtitleViewportHeight,
                onSelect: onSelectSubtitle
            )
            .frame(height: subtitleViewportHeight, alignment: .top)
            .clipped()
            .simultaneousGesture(
                subtitleAreaMoveGesture(
                    descriptor: descriptor,
                    viewportWidth: viewportWidth
                )
            )

            ClipEditHorizontalPanLane(
                clipID: descriptor.id,
                onHorizontalPan: { event in
                    applyHorizontalPanTranslation(
                        clipID: descriptor.id,
                        event: event
                    )
                }
            )
            .frame(height: horizontalPanLaneHeight)
            .frame(maxWidth: .infinity)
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
        .accessibilityElement(children: .contain)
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
        slotWidth: CGFloat,
        height: CGFloat,
        columnHeight: CGFloat
    ) -> some View {
        let thumbnailSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: height,
            slotWidth: slotWidth
        )
        let subtitleMaximumHeight = max(
            0,
            columnHeight
                - thumbnailSize.height
                - 2 * ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                - ClipEditSubtitleViewportLayoutPolicy.horizontalPanLaneHeight
        )
        let subtitleViewportHeight = ClipEditSubtitleViewportLayoutPolicy.viewportHeight(
            for: descriptor.subtitleRows,
            availableHeight: subtitleMaximumHeight
        )
        let horizontalPanLaneHeight = max(
            0,
            columnHeight
                - thumbnailSize.height
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                - subtitleViewportHeight
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
        )
        return VStack(
            alignment: .leading,
            spacing: ClipEditSubtitleViewportLayoutPolicy.cardSpacing
        ) {
            thumbnailArtwork(
                descriptor,
                index: index,
                size: thumbnailSize,
                isDragging: true,
                isSelected: true
            )
            ClipEditSubtitleViewport(
                clipID: "\(descriptor.id).lifted",
                rows: descriptor.subtitleRows,
                viewportHeight: subtitleViewportHeight,
                onSelect: { _ in }
            )
            .frame(height: subtitleViewportHeight, alignment: .top)
            .clipped()

            ClipEditHorizontalPanLane(
                clipID: "\(descriptor.id).lifted",
                onHorizontalPan: { _ in }
            )
            .frame(height: horizontalPanLaneHeight)
            .frame(maxWidth: .infinity)
        }
        .frame(width: thumbnailSize.width, height: columnHeight, alignment: .top)
        .shadow(color: Color.black.opacity(0.60), radius: 12)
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
                isPriority: isSelected || isDragging
            )
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
                .padding(.vertical, 3)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .clipShape(Capsule())
                .padding(5)
        }
        .overlay(alignment: .bottomTrailing) {
            if presentation.hasChanges,
               let originalIndex,
               originalIndex != index {
                Text("\(originalIndex + 1)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
                    .padding(.vertical, 3)
                    .background(editorInterfaceSettings.palette.badgeBackground)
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
        DragGesture(
            minimumDistance: 0,
            coordinateSpace: .named("clip_reorder_filmstrip")
        )
            .updating($activeGestureClipID) { _, activeClipID, _ in
                // Keep a stable ID for the complete touch lifecycle so a
                // layout retarget cannot look like a cancellation.
                activeClipID = descriptor.id
            }
            .onChanged { value in
                guard ClipReorderDragActivationPolicy.reachesPromotionThreshold(
                    value.translation
                ) else {
                    return
                }
                beginDragIfNeeded(clipID: descriptor.id)
                guard draggedClipID == descriptor.id else { return }
                updateDrag(
                    clipID: descriptor.id,
                    startLocation: value.startLocation,
                    location: value.location,
                    viewportWidth: viewportWidth
                )
            }
            .onEnded { value in
                let wasQualifiedDrag = draggedClipID == descriptor.id
                if wasQualifiedDrag {
                    updateDrag(
                        clipID: descriptor.id,
                        startLocation: value.startLocation,
                        location: value.location,
                        viewportWidth: viewportWidth
                    )
                    endDragIfNeeded(selectAfterDrop: true)
                } else {
                    selectFromTap(descriptor.id)
                }
            }
    }

    /// The subtitle list under a thumbnail lifts the same card, but only for a
    /// horizontal-first drag: a vertical-first drag stays with the list's own
    /// scroll and a tap stays with subtitle selection.
    private func subtitleAreaMoveGesture(
        descriptor: ClipReorderThumbnailDescriptor,
        viewportWidth: CGFloat
    ) -> some Gesture {
        DragGesture(
            minimumDistance: ClipReorderDragActivationPolicy.promotionDistance,
            coordinateSpace: .named("clip_reorder_filmstrip")
        )
            .updating($activeGestureClipID) { _, activeClipID, _ in
                activeClipID = descriptor.id
            }
            .onChanged { value in
                subtitleAreaDragAxis = ClipEditPanAxisPolicy.lockedAxis(
                    current: subtitleAreaDragAxis,
                    translation: value.translation
                )
                guard subtitleAreaDragAxis == .horizontal else { return }
                beginDragIfNeeded(clipID: descriptor.id)
                guard draggedClipID == descriptor.id else { return }
                updateDrag(
                    clipID: descriptor.id,
                    startLocation: value.startLocation,
                    location: value.location,
                    viewportWidth: viewportWidth
                )
            }
            .onEnded { value in
                subtitleAreaDragAxis = nil
                guard draggedClipID == descriptor.id else { return }
                updateDrag(
                    clipID: descriptor.id,
                    startLocation: value.startLocation,
                    location: value.location,
                    viewportWidth: viewportWidth
                )
                endDragIfNeeded(selectAfterDrop: true)
            }
    }

    private func beginDragIfNeeded(clipID: String) {
        guard draggedClipID == nil else { return }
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
        startLocation: CGPoint,
        location: CGPoint,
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
        guard location.x.isFinite,
              location.y.isFinite else {
            return
        }
        if dragGrabOffsetFromCenter == nil,
           let frame = thumbnailFrames[clipID],
           let grabOffset = ClipReorderDragGeometryPolicy.grabOffset(
               startLocation: startLocation,
               frame: frame
           ) {
            dragGrabOffsetFromCenter = grabOffset
        }
        dragPointerState.publish(location)
        if stripViewportWidth != viewportWidth {
            stripViewportWidth = viewportWidth
        }
        if let targetIndex = nearestTargetIndex(to: location),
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
        onSelect(clipID)
        requestScroll(to: clipID, anchor: .center, animated: false)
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
        dragPointerState.reset()
        dragGrabOffsetFromCenter = nil
        insertionTargetIndex = nil
        edgeAutoScrollAccumulator = 0
        if let pendingThumbnailFrames,
           pendingThumbnailFrames != thumbnailFrames {
            thumbnailFrames = pendingThumbnailFrames
            refreshOrderedTargetCenters()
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

    private func refreshOrderedTargetCenters(viewportWidth: CGFloat? = nil) {
        let resolvedViewportWidth = viewportWidth ?? stripViewportWidth
        let cardLayout = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: resolvedViewportWidth,
            isCompact: resolvedViewportWidth < 600
        )
        orderedTargetCenters = ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: orderedClipIDs,
            framesByClipID: thumbnailFrames,
            spacing: cardLayout.interCardSpacing
        ) ?? []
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
        guard isMoveEnabled else {
            let targetID = presentation.orderedThumbnails[targetIndex].id
            onSelect(targetID)
            requestScroll(to: targetID, anchor: .center, animated: false)
            return
        }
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
        if !animated, let scrollView = filmstripScrollDriver.scrollView,
           let index = clipReorderModeCoordinator.presentation.orderedThumbnails.firstIndex(where: { $0.id == clipID }) {
            let width = scrollView.bounds.width
            let slots = ClipReorderCardSlotLayoutPolicy.resolve(viewportWidth: width, isCompact: width < 600)
            setFilmstripOffset(slots.scrollOffset(
                cardIndex: index,
                viewportWidth: width,
                anchorX: anchor.x
            ))
            return
        }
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
            .preference(
                key: ClipReorderFilmstripSeekGeometryPreferenceKey.self,
                value: ClipReorderFilmstripSeekGeometry(
                    trackWidth: trackWidth,
                    thumbWidth: thumbWidth,
                    maximumOffsetX: maximumOffsetX
                )
            )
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
        if let offset = filmstripScrollDriver.scroll(to: offsetX),
           let scrollView = filmstripScrollDriver.scrollView {
            scrollRequestClipID = nil
            filmstripScrollMetrics = .init(contentOffsetX: offset,
                                          contentWidth: scrollView.contentSize.width,
                                          viewportWidth: scrollView.bounds.width)
            filmstripScrollPosition.scrollTo(x: offset)
            return
        }
        let boundedOffset = min(
            filmstripScrollMetrics.maximumOffsetX,
            max(0, offsetX)
        )
        guard abs(boundedOffset - filmstripScrollMetrics.contentOffsetX) > 0.5 else {
            return
        }
        filmstripScrollPosition.scrollTo(x: boundedOffset)
    }


    private var filmstripPanSeekGeometry: ClipReorderFilmstripSeekGeometry {
        let maximumOffsetX = filmstripScrollMetrics.maximumOffsetX
        if filmstripSeekGeometry.trackWidth > 0,
           filmstripSeekGeometry.thumbWidth >= 0,
           abs(filmstripSeekGeometry.maximumOffsetX - maximumOffsetX) <= 0.5 {
            return ClipReorderFilmstripSeekGeometry(
                trackWidth: filmstripSeekGeometry.trackWidth,
                thumbWidth: filmstripSeekGeometry.thumbWidth,
                maximumOffsetX: maximumOffsetX
            )
        }

        let trackWidth = max(0, stripViewportWidth)
        return ClipReorderFilmstripSeekGeometry(
            trackWidth: trackWidth,
            thumbWidth: ClipReorderFilmstripSeekPolicy.thumbWidth(
                trackWidth: trackWidth,
                contentWidth: filmstripScrollMetrics.contentWidth,
                viewportWidth: filmstripScrollMetrics.viewportWidth
            ),
            maximumOffsetX: maximumOffsetX
        )
    }

    private func applyHorizontalPanTranslation(
        clipID: String,
        event: ClipEditPanEvent?
    ) {
        guard let event else {
            if horizontalPanOwnerClipID == clipID {
                resetHorizontalPanOwner()
            }
            return
        }
        let translationX = event.translation.width
        guard translationX.isFinite else { return }
        if let horizontalPanOwnerClipID,
           horizontalPanOwnerClipID != clipID {
            return
        }
        if horizontalPanOwnerClipID == nil {
            horizontalPanOwnerClipID = clipID
            horizontalPanStartOffsetX = filmstripScrollMetrics.contentOffsetX
        }
        guard let horizontalPanStartOffsetX else { return }
        let seekGeometry = filmstripPanSeekGeometry
        setFilmstripOffset(
            ClipReorderFilmstripSeekPolicy.translatedContentOffset(
                startOffsetX: horizontalPanStartOffsetX,
                translationX: translationX,
                trackWidth: seekGeometry.trackWidth,
                thumbWidth: seekGeometry.thumbWidth,
                maximumOffsetX: seekGeometry.maximumOffsetX
            )
        )
    }

    private func resetHorizontalPanOwner() {
        horizontalPanOwnerClipID = nil
        horizontalPanStartOffsetX = nil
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
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .semibold
                ))
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: editorInterfaceSettings.palette.destructiveAccent,
            borderColor: editorInterfaceSettings.palette.destructiveAccent.opacity(0.55),
            size: TaptionControlMetrics.minimumTouchTargetHeight
        ))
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
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .bold
                ))
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: enabled
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.mutedText,
            borderColor: nil,
            size: TaptionControlMetrics.minimumTouchTargetHeight
        ))
        .disabled(!enabled)
        .taptionDisabledAppearance(!enabled)
        .accessibilityLabel(appUILocalization.text(accessibilityLabel))
    }

    private func historyButton(
        systemName: String,
        accessibilityID: String,
        accessibilityLabel: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .bold
                ))
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: enabled
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.mutedText,
            borderColor: nil,
            size: TaptionControlMetrics.minimumTouchTargetHeight
        ))
        .disabled(!enabled)
        .taptionDisabledAppearance(!enabled)
        .accessibilityLabel(appUILocalization.text(accessibilityLabel))
        .accessibilityIdentifier(accessibilityID)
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
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(
                    !enabled
                        ? editorInterfaceSettings.palette.mutedText
                        : isPrimary
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.primaryText
                )
                .padding(.horizontal, compact ? 10 : 18)
                .frame(
                    minWidth: compact ? 60 : 76,
                    minHeight: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight
                )
                .background(
                    isPrimary
                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                        : editorInterfaceSettings.palette.controlIslandBackground
                )
                .taptionSoftControlChrome(
                    border: isPrimary
                        ? editorInterfaceSettings.palette.accentPrimaryBorder
                        : editorInterfaceSettings.palette.controlIslandDivider
                )
                .taptionButtonFamilyHitTarget(.touchWidgetAction)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .taptionDisabledAppearance(!enabled)
    }
}

extension ClipReorderDragPointerState {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \ClipReorderDragPointerState.location,
            \ClipReorderDragPointerState._location
        ]
    }
}
