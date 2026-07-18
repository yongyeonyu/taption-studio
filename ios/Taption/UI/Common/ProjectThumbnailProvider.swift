import AVFoundation
import SwiftUI
import UIKit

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

    private init() {
        cache.countLimit = 64
    }

    /// Synchronous cache peek — safe to call from a view body / `.task` prologue.
    func cachedThumbnail(forVideoPath path: String) -> UIImage? {
        cache.object(forKey: path as NSString)
    }

    /// Returns the cached poster frame, generating (and caching) it off the main
    /// actor on first request. Returns `nil` when the media is absent/unreadable
    /// or generation fails — callers then fall back to the document icon.
    func thumbnail(forVideoPath path: String) async -> UIImage? {
        if let cached = cache.object(forKey: path as NSString) {
            return cached
        }
        if let existing = inFlight[path] {
            return await existing.value
        }
        let task = Task<UIImage?, Never> {
            await Self.generatePoster(forVideoPath: path)
        }
        inFlight[path] = task
        let image = await task.value
        inFlight[path] = nil
        if let image {
            cache.setObject(image, forKey: path as NSString)
        }
        return image
    }

    /// Decodes a single poster frame. `nonisolated` so the AVFoundation work runs
    /// off the main actor. Returns `nil` on any failure (missing file, no video
    /// track, decode error).
    nonisolated private static func generatePoster(forVideoPath path: String) async -> UIImage? {
        guard !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = posterSize
        // Tolerant seek near t=0: a nearby keyframe is fine for a poster and far
        // cheaper than an exact (`.zero` tolerance) decode.
        let tolerance = CMTime(seconds: 1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        do {
            let cgImage = try await generator.image(at: time).image
            return UIImage(cgImage: cgImage)
        } catch {
            return nil
        }
    }
}

/// Best-effort resolver for a project's linked video file path, read from the
/// project's `<name>.assets/taption-project.json` sidecar (the app-only project
/// state). Only local, currently-readable `file://` sources are returned;
/// Photos (`ph://`) sources and missing files resolve to `nil` (card shows the
/// document icon). Results are cached by project path + modification time so the
/// SwiftUI `projectBrowserEntries` computed var never re-reads disk on every
/// body evaluation.
nonisolated enum ProjectBrowserVideoPathResolver {
    /// Sentinel stored for a negative (no usable video) resolution so repeated
    /// lookups stay off disk.
    private static let none = "\u{0}none"
    private static let cache = NSCache<NSString, NSString>()

    private struct SidecarClipsProbe: Decodable {
        struct Clip: Decodable {
            let sourceURL: String?
        }
        let clips: [Clip]
        enum CodingKeys: String, CodingKey {
            case clips = "project_graph_clips"
        }
    }

    static func resolveVideoPath(forProjectAt projectPath: String, modifiedAt: Date) -> String? {
        let key = "\(projectPath)|\(Int64(modifiedAt.timeIntervalSince1970 * 1000))" as NSString
        if let cached = cache.object(forKey: key) {
            let value = cached as String
            return value == none ? nil : value
        }
        let resolved = readVideoPath(forProjectAt: projectPath)
        cache.setObject((resolved ?? none) as NSString, forKey: key)
        return resolved
    }

    private static func readVideoPath(forProjectAt projectPath: String) -> String? {
        let sidecarURL = TaptionFCPXMLProjectWriter.sidecarURL(
            for: URL(fileURLWithPath: projectPath)
        )
        guard let data = try? Data(contentsOf: sidecarURL),
              let probe = try? JSONDecoder().decode(SidecarClipsProbe.self, from: data) else {
            return nil
        }
        for clip in probe.clips {
            guard let raw = clip.sourceURL,
                  let url = URL(string: raw),
                  url.isFileURL else {
                continue
            }
            let path = url.standardizedFileURL.path
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }
}

/// Leading media chip for a project browser card: shows the cached poster frame
/// when available, otherwise the document icon placeholder. Loading is lazy
/// (kicked off in `.task(id:)`) and never blocks the row's first render.
struct ProjectCardThumbnailView: View {
    let videoPath: String?
    let accent: Color
    var size: CGSize = CGSize(width: 46, height: 30)
    var cornerRadius: CGFloat = 5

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
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .task(id: videoPath) {
            await loadThumbnail()
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.05)
            Image(systemName: "doc.text.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent.opacity(0.95))
        }
    }

    private func loadThumbnail() async {
        guard let videoPath, !videoPath.isEmpty else {
            image = nil
            return
        }
        if let cached = ProjectThumbnailProvider.shared.cachedThumbnail(forVideoPath: videoPath) {
            image = cached
            return
        }
        image = await ProjectThumbnailProvider.shared.thumbnail(forVideoPath: videoPath)
    }
}
