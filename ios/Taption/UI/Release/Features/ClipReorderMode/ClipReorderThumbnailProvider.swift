import AVFoundation
import SwiftUI
import UIKit

@MainActor
final class ClipReorderThumbnailProvider {
    static let shared = ClipReorderThumbnailProvider()

    private init() {}

    func image(for descriptor: ClipReorderThumbnailDescriptor) async -> UIImage? {
        guard let sourceURL = descriptor.sourceURL else { return nil }
        if sourceURL.isFileURL {
            return await Self.generateFileThumbnail(
                sourceURL: sourceURL,
                frame: descriptor.sourceFrame
            )
        }
        guard let identifier = ProjectPhotoLibraryIdentifierPolicy.identifier(from: sourceURL) else {
            return nil
        }
        return await ProjectThumbnailProvider.shared.thumbnail(
            forPhotoLibraryIdentifier: identifier,
            frame: descriptor.sourceFrame
        )
    }

    /// Reorder thumbnails intentionally bypass the shared Home-card path cache.
    /// A project can relink or replace media at the same path between sessions;
    /// this bounded decode therefore follows the descriptor's file revision.
    private nonisolated static func generateFileThumbnail(
        sourceURL: URL,
        frame: Int
    ) async -> UIImage? {
        guard FileManager.default.fileExists(atPath: sourceURL.path) else { return nil }
        let asset = AVURLAsset(url: sourceURL)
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
        let duration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? requestedSeconds
        let time = FrameTimeQuantizer.cmTime(
            seconds: min(max(0, requestedSeconds), max(0, duration - 0.1)),
            preferredTimescale: 600
        )
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = ProjectThumbnailProvider.posterSize
        let tolerance = frame == 0
            ? CMTime.zero
            : FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        guard let result = try? await generator.image(at: time) else { return nil }
        return UIImage(cgImage: result.image)
    }
}

private struct ClipReorderThumbnailImage: View {
    let descriptor: ClipReorderThumbnailDescriptor
    let onAspectRatioResolved: (CGFloat) -> Void

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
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
        .task(id: descriptor.cacheIdentity) {
            image = nil
            let resolvedImage = await ClipReorderThumbnailProvider.shared.image(for: descriptor)
            guard !Task.isCancelled else { return }
            image = resolvedImage
            if let resolvedImage,
               resolvedImage.size.width.isFinite,
               resolvedImage.size.height.isFinite,
               resolvedImage.size.width > 0,
               resolvedImage.size.height > 0 {
                onAspectRatioResolved(
                    resolvedImage.size.width / resolvedImage.size.height
                )
            }
        }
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

struct ClipReorderTouchpadView: View {
    let presentation: ClipReorderModePresentation
    let onMove: (String, Int) -> Void
    let onDragEnded: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var thumbnailFrames: [String: CGRect] = [:]
    @State private var resolvedAspectRatioByClipID: [String: CGFloat] = [:]
    @State private var draggedClipID: String?
    @State private var dragTranslation: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let thumbnailHeight = min(116, max(54, proxy.size.height * 0.44))
            ZStack(alignment: .bottom) {
                editorInterfaceSettings.palette.panelBackground
                    .contentShape(Rectangle())

                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Text(appUILocalization.text(AppUIStrings.clipReorderModeHint))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.controlIslandMutedText)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(Array(presentation.orderedThumbnails.enumerated()), id: \.element.id) {
                                index, descriptor in
                                thumbnail(
                                    descriptor,
                                    index: index,
                                    height: thumbnailHeight
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                        .coordinateSpace(name: "clip_reorder_row")
                    }
                    .scrollDisabled(draggedClipID != nil)
                }
                .padding(.bottom, 12)
            }
            .overlay(
                Rectangle()
                    .stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.76), lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
        .onPreferenceChange(ClipReorderThumbnailFramePreferenceKey.self) {
            thumbnailFrames = $0
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget.trackpad.clip_reorder")
        .accessibilityLabel(appUILocalization.text(AppUIStrings.clipReorderModeButtonTitle))
        .onDisappear {
            endDragIfNeeded()
        }
    }

    private func thumbnail(
        _ descriptor: ClipReorderThumbnailDescriptor,
        index: Int,
        height: CGFloat
    ) -> some View {
        let aspectRatio = resolvedAspectRatioByClipID[descriptor.id]
            ?? descriptor.aspectRatio
        let width = min(220, height * aspectRatio)
        let resolvedHeight = width / aspectRatio
        let isDragging = draggedClipID == descriptor.id
        return ZStack(alignment: .topLeading) {
            ClipReorderThumbnailImage(
                descriptor: descriptor,
                onAspectRatioResolved: { resolvedAspectRatio in
                    resolvedAspectRatioByClipID[descriptor.id] = resolvedAspectRatio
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
        .frame(width: width, height: resolvedHeight)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(
                    isDragging
                        ? editorInterfaceSettings.palette.destructiveAccent
                        : editorInterfaceSettings.palette.controlIslandDivider,
                    lineWidth: isDragging ? 2.5 : 1
                )
        )
        .shadow(color: Color.black.opacity(isDragging ? 0.56 : 0.24), radius: isDragging ? 9 : 3)
        .offset(isDragging ? dragTranslation : .zero)
        .zIndex(isDragging ? 10 : 0)
        .background(
            GeometryReader { itemProxy in
                Color.clear.preference(
                    key: ClipReorderThumbnailFramePreferenceKey.self,
                    value: [descriptor.id: itemProxy.frame(in: .named("clip_reorder_row"))]
                )
            }
        )
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("clip_reorder_row"))
                .onChanged { value in
                    draggedClipID = descriptor.id
                    dragTranslation = value.translation
                    guard let targetIndex = nearestTargetIndex(to: value.location) else { return }
                    guard presentation.orderedThumbnails[targetIndex].id != descriptor.id else { return }
                    onMove(descriptor.id, targetIndex)
                }
                .onEnded { _ in
                    endDragIfNeeded()
                }
        )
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
            onMove(descriptor.id, index - 1)
            onDragEnded()
        }
        .accessibilityAction(
            named: Text(
                appUILocalization.text(AppUIStrings.timelineTrackpadSpecialScriptNextTitle)
            )
        ) {
            guard index + 1 < presentation.orderedThumbnails.count else { return }
            onMove(descriptor.id, index + 1)
            onDragEnded()
        }
        .accessibilityIdentifier("button.trackpad.clip_reorder.thumbnail.\(descriptor.id)")
    }

    private func endDragIfNeeded() {
        guard draggedClipID != nil else { return }
        draggedClipID = nil
        dragTranslation = .zero
        onDragEnded()
    }

    private func nearestTargetIndex(to location: CGPoint) -> Int? {
        presentation.orderedThumbnails.enumerated().min { lhs, rhs in
            let lhsDistance = abs((thumbnailFrames[lhs.element.id]?.midX ?? .greatestFiniteMagnitude) - location.x)
            let rhsDistance = abs((thumbnailFrames[rhs.element.id]?.midX ?? .greatestFiniteMagnitude) - location.x)
            return lhsDistance < rhsDistance
        }?.offset
    }
}
