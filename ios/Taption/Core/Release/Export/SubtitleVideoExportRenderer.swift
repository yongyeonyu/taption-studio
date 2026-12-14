import AVFoundation
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import OSLog
import TaptionSubtitlePolicy
import TaptionVideoOutputKit
import UIKit
import VideoToolbox

struct SubtitleVideoExportRenderedLine: Equatable, Sendable {
    let lineIndex: Int
    let text: String
    let avatarToken: String?
    let avatarCropMode: SpeakerAvatarCropMode?
    let avatarShowsBorder: Bool
    let avatarBackgroundColorHex: String?
    let avatarBorderStyle: SpeakerAvatarBorderStyle
    let avatarBorderColorHex: String?
    let speakerColorHex: String?
    let textColorHex: String
    /// Leading speaker prefix inside `text`, and the span style it carries.
    ///
    /// Owner (build 38): the 접두어 can be styled on its own, and this renderer
    /// draws both the burned-in export and the live video overlay raster, so the
    /// styled span has to exist here or the video would keep showing the old
    /// look. `nil`/inherited leaves every glyph exactly as before.
    let prefixText: String?
    let prefixStyle: ResolvedSubtitlePrefixStyle?
    /// EMPHDS1213: inline emphasis on this line's words. Drawn by both the
    /// player overlay raster and the burned/subtitle-only export.
    let emphasis: [SubtitleEmphasisSpan]

    nonisolated init(
        lineIndex: Int = 0,
        text: String,
        avatarToken: String?,
        avatarCropMode: SpeakerAvatarCropMode?,
        avatarShowsBorder: Bool,
        avatarBackgroundColorHex: String? = nil,
        avatarBorderStyle: SpeakerAvatarBorderStyle = .default,
        avatarBorderColorHex: String? = nil,
        speakerColorHex: String?,
        textColorHex: String = "#FFFFFF",
        prefixText: String? = nil,
        prefixStyle: ResolvedSubtitlePrefixStyle? = nil,
        emphasis: [SubtitleEmphasisSpan] = []
    ) {
        self.lineIndex = max(0, lineIndex)
        self.text = text
        self.avatarToken = avatarToken
        self.avatarCropMode = avatarCropMode
        self.avatarShowsBorder = avatarShowsBorder
        self.avatarBackgroundColorHex = avatarBackgroundColorHex
        self.avatarBorderStyle = avatarBorderStyle.normalized
        self.avatarBorderColorHex = avatarBorderColorHex
        self.speakerColorHex = speakerColorHex
        self.textColorHex = textColorHex
        self.prefixText = prefixText
        self.prefixStyle = prefixStyle
        self.emphasis = emphasis
    }
}

struct SubtitleVideoExportRenderedCue: Equatable, Sendable {
    let text: String
    let avatarToken: String?
    let avatarCropMode: SpeakerAvatarCropMode?
    let avatarShowsBorder: Bool
    let avatarBackgroundColorHex: String?
    let avatarBorderStyle: SpeakerAvatarBorderStyle
    let avatarBorderColorHex: String?
    let speakerColorHex: String?
    let textColorHex: String
    let lines: [SubtitleVideoExportRenderedLine]
    /// Text art: monospaced, left-aligned inside its block, indentation kept.
    let isPreformattedArt: Bool

    nonisolated init(
        text: String,
        avatarToken: String?,
        avatarCropMode: SpeakerAvatarCropMode?,
        avatarShowsBorder: Bool,
        avatarBackgroundColorHex: String? = nil,
        avatarBorderStyle: SpeakerAvatarBorderStyle = .default,
        avatarBorderColorHex: String? = nil,
        speakerColorHex: String?,
        textColorHex: String = "#FFFFFF",
        lines: [SubtitleVideoExportRenderedLine] = [],
        isPreformattedArt: Bool = false
    ) {
        self.text = text
        self.avatarToken = avatarToken
        self.avatarCropMode = avatarCropMode
        self.avatarShowsBorder = avatarShowsBorder
        self.avatarBackgroundColorHex = avatarBackgroundColorHex
        self.avatarBorderStyle = avatarBorderStyle.normalized
        self.avatarBorderColorHex = avatarBorderColorHex
        self.speakerColorHex = speakerColorHex
        self.textColorHex = textColorHex
        self.lines = lines
        self.isPreformattedArt = isPreformattedArt
    }

    nonisolated var renderSignature: String {
        [
            text,
            avatarToken ?? "",
            avatarCropMode?.rawValue ?? "",
            avatarShowsBorder ? "border" : "no-border",
            avatarBackgroundColorHex ?? "",
            avatarBorderStyle.lineStyle.rawValue,
            String(avatarBorderStyle.width),
            avatarBorderColorHex ?? "",
            speakerColorHex ?? "",
            textColorHex,
            isPreformattedArt ? "art" : "text",
            lines.map {
                [
                    String($0.lineIndex),
                    $0.text,
                    $0.avatarToken ?? "",
                    $0.avatarCropMode?.rawValue ?? "",
                    $0.avatarShowsBorder ? "border" : "no-border",
                    $0.avatarBackgroundColorHex ?? "",
                    $0.avatarBorderStyle.lineStyle.rawValue,
                    String($0.avatarBorderStyle.width),
                    $0.avatarBorderColorHex ?? "",
                    $0.speakerColorHex ?? "",
                    $0.textColorHex,
                    $0.prefixText ?? "",
                    $0.prefixStyle.map { String(reflecting: $0) } ?? "",
                    $0.emphasis.map { "\($0.line):\($0.phrase):\($0.occurrence):\($0.style.rawValue):\($0.colorHex ?? "")" }
                        .joined(separator: ",")
                ].joined(separator: "~")
            }.joined(separator: "^")
        ].joined(separator: "|")
    }
}

nonisolated struct SubtitleVideoExportAvatarRegion: Equatable, Sendable {
    let lineIndex: Int
    let rect: CGRect
}

nonisolated struct SubtitleVideoExportBaselineRowMetrics: Equatable, Sendable {
    let textTopOffset: CGFloat
    let avatarTopOffset: CGFloat
    let rowHeight: CGFloat

    static func resolve(
        textHeight: CGFloat,
        firstBaselineFromTop _: CGFloat,
        avatarSize: CGFloat
    ) -> SubtitleVideoExportBaselineRowMetrics {
        let safeTextHeight = max(0, textHeight)
        let safeAvatarSize = max(0, avatarSize)
        let rowHeight = max(safeTextHeight, safeAvatarSize)
        return SubtitleVideoExportBaselineRowMetrics(
            textTopOffset: max(0, (rowHeight - safeTextHeight) / 2),
            avatarTopOffset: safeAvatarSize == 0 ? 0 : max(0, (rowHeight - safeAvatarSize) / 2),
            rowHeight: rowHeight
        )
    }
}

nonisolated struct SubtitleVideoExportOverlayFrame {
    let image: CGImage
    let avatarRegions: [SubtitleVideoExportAvatarRegion]
}

enum SubtitleVideoExportWidthMode: String, CaseIterable, Sendable {
    case matchLoadedVideo = "match_loaded_video"
    case custom
}

struct SubtitleVideoExportPlan: Equatable, Sendable {
    let widthMode: SubtitleVideoExportWidthMode
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let referenceVideoHeight: Int
    let presentationReferenceWidth: CGFloat?
    let canvasSettings: VideoCanvasDisplaySettings
    let fps: Double
    let duration: TimeInterval
    let totalFrames: Int
    let outputFilename: String

    nonisolated init(
        widthMode: SubtitleVideoExportWidthMode,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        renderWidth: Int,
        renderHeight: Int,
        referenceVideoHeight: Int? = nil,
        presentationReferenceWidth: CGFloat? = nil,
        canvasSettings: VideoCanvasDisplaySettings = .default,
        fps: Double,
        duration: TimeInterval,
        totalFrames: Int,
        outputFilename: String
    ) {
        self.widthMode = widthMode
        self.outputFormat = outputFormat
        self.renderWidth = renderWidth
        self.renderHeight = renderHeight
        self.referenceVideoHeight = referenceVideoHeight
            ?? SubtitleOverlayLayoutPlan.fallback(
                renderWidth: renderWidth,
                renderHeight: renderHeight
            ).referenceVideoHeight
        self.presentationReferenceWidth = presentationReferenceWidth
        self.canvasSettings = canvasSettings
        self.fps = fps
        self.duration = duration
        self.totalFrames = totalFrames
        self.outputFilename = outputFilename
    }
}

enum SubtitleVideoExportValidationError: LocalizedError, Equatable, Sendable {
    case noSubtitles
    case missingLoadedVideoWidth
    case invalidCustomWidth

    var errorDescription: String? {
        switch self {
        case .noSubtitles:
            return AppUIStrings.subtitleVideoExportNoSubtitleMessage
        case .missingLoadedVideoWidth:
            return AppUIStrings.subtitleVideoExportCurrentVideoUnavailable
        case .invalidCustomWidth:
            return AppUIStrings.subtitleVideoExportInvalidWidthMessage
        }
    }
}

enum SubtitleVideoExportRenderError: LocalizedError, Equatable, Sendable {
    case hardwareEncoderUnavailable(
        String,
        diagnostics: HardwareVideoEncoderDiagnostics?
    )
    case writerUnavailable(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case writerInputUnavailable(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case unsupportedVideoCodec(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case pixelBufferPoolUnavailable(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case pixelBufferCreationFailed(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case appendFailed(diagnostics: HardwareVideoEncoderDiagnostics? = nil)
    case finalizeFailed(
        String,
        diagnostics: HardwareVideoEncoderDiagnostics? = nil
    )
    case cancelled

    var hardwareEncoderDiagnostics: HardwareVideoEncoderDiagnostics? {
        switch self {
        case .hardwareEncoderUnavailable(_, let diagnostics),
             .writerUnavailable(let diagnostics),
             .writerInputUnavailable(let diagnostics),
             .unsupportedVideoCodec(let diagnostics),
             .pixelBufferPoolUnavailable(let diagnostics),
             .pixelBufferCreationFailed(let diagnostics),
             .appendFailed(let diagnostics),
             .finalizeFailed(_, let diagnostics):
            return diagnostics
        case .cancelled:
            return nil
        }
    }

    func attachingHardwareEncoderDiagnostics(
        _ diagnostics: HardwareVideoEncoderDiagnostics
    ) -> Self {
        guard hardwareEncoderDiagnostics == nil else { return self }
        switch self {
        case .hardwareEncoderUnavailable(let reason, _):
            return .hardwareEncoderUnavailable(reason, diagnostics: diagnostics)
        case .writerUnavailable:
            return .writerUnavailable(diagnostics: diagnostics)
        case .writerInputUnavailable:
            return .writerInputUnavailable(diagnostics: diagnostics)
        case .unsupportedVideoCodec:
            return .unsupportedVideoCodec(diagnostics: diagnostics)
        case .pixelBufferPoolUnavailable:
            return .pixelBufferPoolUnavailable(diagnostics: diagnostics)
        case .pixelBufferCreationFailed:
            return .pixelBufferCreationFailed(diagnostics: diagnostics)
        case .appendFailed:
            return .appendFailed(diagnostics: diagnostics)
        case .finalizeFailed(let reason, _):
            return .finalizeFailed(reason, diagnostics: diagnostics)
        case .cancelled:
            return .cancelled
        }
    }

    var errorDescription: String? {
        switch self {
        case .hardwareEncoderUnavailable:
            return AppUIStrings.videoHardwareEncoderUnavailableMessage
        case .writerUnavailable:
            return "AVAssetWriter unavailable."
        case .writerInputUnavailable:
            return "AVAssetWriterInput unavailable."
        case .unsupportedVideoCodec:
            return "No supported video codec is available on this device."
        case .pixelBufferPoolUnavailable:
            return "Pixel buffer pool unavailable."
        case .pixelBufferCreationFailed:
            return "Pixel buffer creation failed."
        case .appendFailed:
            return "Frame append failed."
        case .finalizeFailed(let reason, _):
            return reason
        case .cancelled:
            return AppUIStrings.subtitleVideoExportCancelledMessage
        }
    }
}

struct SubtitleVideoExportDiagnostics: Equatable, Sendable {
    let encodingBackend: String
    let hardwareEncoderUsed: Bool
    let effectiveEncoderID: String?
    let codec: String
    let hardwareEncoderDiagnostics: HardwareVideoEncoderDiagnostics?
}

/// Per-export cache of decoded speaker-avatar bitmaps, keyed by avatar token.
///
/// Without it, a cue's avatar PNG is read from disk and decoded once per DISTINCT
/// cue that carries it. Because a handful of speaker avatars recur across
/// hundreds of cues, that repeats the same disk read + decode hundreds of times.
/// Reusing immutable `CGImage` values removes redundant work while producing
/// byte-identical pixels. The cache is bounded by both count and retained bitmap
/// cost because automatic Talking transitions can otherwise create hundreds of
/// distinct outgoing/incoming token pairs during one long export. A `nil` decode
/// is cached too, so a missing/invalid token is not retried on every cue.
///
/// Not internally synchronized: it holds a dictionary and an LRU list, and every
/// accessor mutates one or both. Callers must serialize. `OnDemandOverlayImageRenderer`
/// does exactly that with its own lock, because the burned-in compositor can ask
/// for overlays from overlapping renders. `@unchecked Sendable` therefore means
/// "the caller's lock enforces this", not "concurrent use is safe" — a new caller
/// that skips the lock races on the dictionary.
nonisolated final class ExportAvatarImageCache: @unchecked Sendable {
    private struct Entry {
        let image: CGImage?
        let costBytes: Int
    }

    private static let defaultMaximumEntryCount = 96
    private static let defaultMaximumCostBytes = 48 * 1_024 * 1_024

    private var storage: [String: Entry] = [:]
    private var recency: [String] = []
    private var totalCostBytes = 0
    private let maximumEntryCount: Int
    private let maximumCostBytes: Int

    nonisolated init(
        maximumEntryCount: Int = ExportAvatarImageCache.defaultMaximumEntryCount,
        maximumCostBytes: Int = ExportAvatarImageCache.defaultMaximumCostBytes
    ) {
        self.maximumEntryCount = max(1, maximumEntryCount)
        self.maximumCostBytes = max(1, maximumCostBytes)
    }

    nonisolated func image(for token: String, decode: (String) -> CGImage?) -> CGImage? {
        if let cached = storage[token] {
            touch(token)
            return cached.image
        }
        let decoded = decode(token)
        let costBytes = decoded.map(Self.bitmapCostBytes) ?? 0
        guard costBytes <= maximumCostBytes else { return decoded }

        storage[token] = Entry(image: decoded, costBytes: costBytes)
        recency.insert(token, at: 0)
        totalCostBytes += costBytes
        evictIfNeeded()
        return decoded
    }

    /// Distinct resident tokens. Exposed for focused cache-bound tests.
    nonisolated var decodedTokenCount: Int { storage.count }
    nonisolated var cachedCostBytes: Int { totalCostBytes }

    private nonisolated func touch(_ token: String) {
        guard let index = recency.firstIndex(of: token), index != 0 else { return }
        recency.remove(at: index)
        recency.insert(token, at: 0)
    }

    private nonisolated func evictIfNeeded() {
        while storage.count > maximumEntryCount || totalCostBytes > maximumCostBytes {
            guard let token = recency.popLast(), let removed = storage.removeValue(forKey: token) else {
                break
            }
            totalCostBytes -= removed.costBytes
        }
    }

    private nonisolated static func bitmapCostBytes(_ image: CGImage) -> Int {
        let (cost, overflow) = image.bytesPerRow.multipliedReportingOverflow(by: image.height)
        return overflow ? Int.max : max(1, cost)
    }
}

nonisolated enum SubtitleVideoExportRenderResourcesError: Error, Equatable {
    case invalidPinnedFont(String)
    case invalidPinnedAvatarPack(String)
}

nonisolated struct SubtitleVideoExportRenderResources: @unchecked Sendable {
    let customFontSnapshot: CustomFontLibrarySnapshot
    private let fontURLsByPostScriptName: [String: URL]
    private let avatarLibraryStore: SpeakerAvatarLibraryStore
    private let avatarPackStore: SpeakerAvatarPackStore
    /// TXTDCR1205: the job's encoded decoration, drawn under the subtitles by
    /// `DecorExportOverlay`. nil when the project has none.
    var decorData: Data?
    /// EMPHDS1213: the job's emphasis, read by `renderedCue` for each caption.
    var subtitleEmphasis: SubtitleEmphasis = .empty

    nonisolated init(
        snapshot: BackgroundBurnedExportRenderResourcesSnapshot,
        jobDirectory: URL
    ) throws {
        let fontURLs = Dictionary(uniqueKeysWithValues: snapshot.fonts.map { pinnedFont in
            (pinnedFont.asset.postScriptName, pinnedFont.file.fileURL(in: jobDirectory))
        })
        for pinnedFont in snapshot.fonts {
            guard let url = fontURLs[pinnedFont.asset.postScriptName],
                  let provider = CGDataProvider(url: url as CFURL),
                  let font = CGFont(provider),
                  font.postScriptName as String? == pinnedFont.asset.postScriptName else {
                throw SubtitleVideoExportRenderResourcesError.invalidPinnedFont(
                    pinnedFont.asset.postScriptName
                )
            }
        }
        let libraryStore = SpeakerAvatarLibraryStore(
            baseDirectoryURL: jobDirectory.appendingPathComponent(
                "render-resources/avatars",
                isDirectory: true
            )
        )
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: jobDirectory.appendingPathComponent(
                "render-resources/avatar-packs",
                isDirectory: true
            )
        )
        for pinnedPack in snapshot.avatarPacks {
            guard packStore.manifest(for: pinnedPack.character) == pinnedPack.manifest,
                  packStore.hasPack(for: pinnedPack.character) else {
                throw SubtitleVideoExportRenderResourcesError.invalidPinnedAvatarPack(
                    pinnedPack.character.characterID
                )
            }
        }
        self.customFontSnapshot = snapshot.customFontSnapshot
        self.fontURLsByPostScriptName = fontURLs
        self.avatarLibraryStore = libraryStore
        self.avatarPackStore = packStore
    }

    nonisolated func normalized(_ settings: SubtitleStyleSettings) -> SubtitleStyleSettings {
        settings.normalized(customFontSnapshot: customFontSnapshot)
    }

    nonisolated func fontURL(for family: String) -> URL? {
        guard let font = customFontSnapshot.importedFont(named: family) else { return nil }
        return fontURLsByPostScriptName[font.postScriptName]
    }

    nonisolated func avatarImage(for token: String) -> CGImage? {
        SpeakerAvatarCatalog.resolvedRasterCGImage(
            for: token,
            libraryStore: avatarLibraryStore,
            packStore: avatarPackStore
        )
    }
}

enum SubtitleVideoExportRenderer {
    private nonisolated static let logger = Logger(
        subsystem: "com.taption.studio",
        category: "SubtitleVideoExportRenderer"
    )

    /// How often the export loop re-reads the thermal state while it is
    /// proceeding normally. Thermal state changes on the order of seconds, so a
    /// throttled loop re-evaluates on its own duty-cycle window instead.
    nonisolated static let thermalEvaluationIntervalSeconds: TimeInterval = 0.25

    /// Wall-clock gap until the thermal state is re-read after `decision`.
    ///
    /// `.slow(d)` returns `d * 2`: the loop sleeps for `d`, works for `d`, then
    /// re-evaluates — a 50% duty cycle. Paying `d` on every iteration instead
    /// is what made a 1250 s / 74,944-frame 4K60 export spend 3,747 s asleep
    /// (57% of a 6,585 s export) while the device stayed at `.serious` from the
    /// first sample to the last and only returned to `.nominal` after
    /// `finishWriting`. The sleep bought no recovery; it only stretched the hot
    /// period. Both export loops must route through this so the duty cycle is
    /// defined in exactly one place.
    nonisolated static func thermalReevaluationInterval(
        for decision: ExportThermalThrottleDecision
    ) -> TimeInterval {
        switch decision {
        case .proceed, .pause:
            return thermalEvaluationIntervalSeconds
        case .slow(let interFrameDelaySec):
            return interFrameDelaySec * 2
        }
    }

    nonisolated static func overlayRenderHeight(
        settings: SubtitleStyleSettings,
        width: Int,
        height: Int? = nil,
        presentationReferenceWidth: CGFloat? = nil
    ) -> Int {
        SubtitleOverlayPresentationMetrics.overlayRenderHeight(
            settings: settings,
            containerWidth: CGFloat(width),
            containerHeight: height.map(CGFloat.init),
            referenceWidth: presentationReferenceWidth
                ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
        )
    }

    nonisolated static func requiresPremium(
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?
    ) -> Bool {
        switch widthMode {
        case .matchLoadedVideo:
            return false
        case .custom:
            guard let customWidth else { return false }
            return customWidth > 1920
        }
    }

    nonisolated static func makePlan(
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?,
        loadedVideoHeight: Int? = nil,
        loadedVideoDuration: TimeInterval? = nil,
        canvasSettings: VideoCanvasDisplaySettings? = nil,
        presentationReferenceWidth: CGFloat? = nil,
        sourceDisplayName: String?,
        fallbackBaseName: String,
        fps: Double,
        isPremiumActive: Bool = true,
        hasDecor: Bool = false
    ) throws -> SubtitleVideoExportPlan {
        let normalizedSubtitles = subtitles.filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !normalizedSubtitles.isEmpty || hasDecor else {
            throw SubtitleVideoExportValidationError.noSubtitles
        }

        let legacyResolvedWidth = try resolveRenderWidth(
            widthMode: widthMode,
            customWidth: customWidth,
            loadedVideoWidth: loadedVideoWidth,
            isPremiumActive: isPremiumActive
        )

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let layoutPlan: SubtitleOverlayLayoutPlan
        if let canvasSettings {
            let sourceSize = CGSize(
                width: max(loadedVideoWidth ?? legacyResolvedWidth, 1),
                height: max(loadedVideoHeight ?? Int((Double(legacyResolvedWidth) * 9 / 16).rounded()), 1)
            )
            let canvasSize = canvasSettings.canvasSize(sourceSize: sourceSize)
            layoutPlan = SubtitleOverlayLayoutPlan.fullCanvas(
                renderWidth: SubtitleExportFileNaming.even(Int(canvasSize.width.rounded())),
                renderHeight: SubtitleExportFileNaming.even(Int(canvasSize.height.rounded()))
            )
        } else {
            layoutPlan = SubtitleOverlayLayoutPlan.make(
                settings: settings.normalized,
                renderWidth: legacyResolvedWidth,
                sourceVideoWidth: loadedVideoWidth,
                sourceVideoHeight: loadedVideoHeight
            )
        }
        let resolvedWidth = layoutPlan.renderWidth
        let renderHeight = layoutPlan.renderHeight
        // The subtitle-only track is a transparent overlay meant to be composited
        // over its source video in an NLE, so it must span the full video length —
        // otherwise a project whose subtitles end before the video (e.g. 150s of
        // captions on a 180s clip) exported a short overlay that no longer lines up
        // (DEX-016). When the loaded video duration is known, match it (extending
        // only if a late subtitle would otherwise be cut). Without a loaded video
        // (pure subtitle draft) keep the subtitle extent plus a small tail.
        let subtitleExtent = normalizedSubtitles.map(\.end).max() ?? 0
        let duration: TimeInterval
        if let loadedVideoDuration, loadedVideoDuration > 0 {
            duration = max(loadedVideoDuration, subtitleExtent, 0.5)
        } else {
            duration = max(subtitleExtent + 0.5, 0.5)
        }
        let totalFrames = max(1, FrameClockSync.frame(for: duration, fps: normalizedFPS, mode: .ceil))
        let baseName = SubtitleExportFileNaming.sanitizedStem(
            sourceDisplayName.map {
                URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent
            } ?? fallbackBaseName
        )

        // The subtitle-only track is always a transparent overlay (see the
        // DEX-016 note above): it is composited over its source video in an NLE,
        // so its frame background MUST stay transparent. Transparency requires an
        // alpha-capable codec. H.264 — the codec the MP4 container uses, and MP4
        // is the default `videoExportFormat` — has no alpha channel, so it bakes
        // an opaque (black) background into the overlay and defeats its purpose.
        // Promote any requested container to the alpha-capable path (MOV +
        // required-hardware HEVC-with-alpha) so the exported overlay is
        // genuinely transparent regardless of the user's MP4/MOV toggle.
        let transparentOverlayFormat = alphaCapableOverlayFormat(for: outputFormat)

        return SubtitleVideoExportPlan(
            widthMode: widthMode,
            outputFormat: transparentOverlayFormat,
            renderWidth: resolvedWidth,
            renderHeight: renderHeight,
            referenceVideoHeight: layoutPlan.referenceVideoHeight,
            presentationReferenceWidth: presentationReferenceWidth,
            canvasSettings: canvasSettings ?? .default,
            fps: normalizedFPS,
            duration: duration,
            totalFrames: totalFrames,
            outputFilename: "\(baseName)_자막.\(transparentOverlayFormat.rawValue)"
        )
    }

    /// The subtitle-only overlay must be encoded with an alpha-capable codec so
    /// its transparent background survives compression. On Apple platforms only
    /// the MOV container carries the required hardware HEVC-with-alpha stream;
    /// H.264/MP4 cannot, so a requested MP4 is promoted to MOV.
    nonisolated static func alphaCapableOverlayFormat(
        for requested: EditorInterfaceSettings.VideoExportFormat
    ) -> EditorInterfaceSettings.VideoExportFormat {
        switch requested {
        case .mov:
            return .mov
        case .mp4:
            // H.264 (MP4) has no alpha channel; fall through to the MOV path.
            return .mov
        case .webmAV1:
            // WebM/AV1 is opaque; subtitle-only export always retains its
            // transparent HEVC-alpha MOV contract.
            return .mov
        }
    }

    nonisolated static func renderSync(
        plan: SubtitleVideoExportPlan,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in },
        reportActivity: @escaping @Sendable (SubtitleVideoExportActivity) async -> Void = { _ in },
        forceActualRenderInTests: Bool = false
    ) async throws -> URL {
        try await renderWithDiagnostics(
            plan: plan,
            subtitles: subtitles,
            settings: settings,
            reportProgress: reportProgress,
            reportActivity: reportActivity,
            forceActualRenderInTests: forceActualRenderInTests
        ).0
    }

    nonisolated static func renderWithDiagnostics(
        plan: SubtitleVideoExportPlan,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in },
        reportActivity: @escaping @Sendable (SubtitleVideoExportActivity) async -> Void = { _ in },
        forceActualRenderInTests: Bool = false,
        emphasis: SubtitleEmphasis = .empty,
        decorData: Data? = nil
    ) async throws -> (URL, SubtitleVideoExportDiagnostics) {
        logger.debug("renderSync entry")
        let isRunningTests = NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if isRunningTests && !forceActualRenderInTests {
            let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
                in: TaptionTemporaryWorkspace.exportDirectory(),
                prefix: "subtitle-video-export-test"
            )
            let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
            try? Data([0x00, 0x01]).write(to: outputURL)
            await reportProgress(1.0)
            return (
                outputURL,
                SubtitleVideoExportDiagnostics(
                    encodingBackend: "test_stub",
                    hardwareEncoderUsed: false,
                    effectiveEncoderID: nil,
                    codec: "HEVCWithAlpha",
                    hardwareEncoderDiagnostics: nil
                )
            )
        }

        await reportActivity(.init(stage: .preparingEncoder, totalFrames: plan.totalFrames))
        let encoder: HardwareVideoEncoder
        do {
            encoder = try makeHardwareAlphaEncoder(plan: plan)
            logHardwareEncoderDiagnostics(
                encoder.diagnosticsSnapshot,
                outcome: "ready"
            )
        } catch HardwareVideoEncoderError.cancelled {
            throw SubtitleVideoExportRenderError.cancelled
        } catch let encoderError as HardwareVideoEncoderError {
            let diagnostics = encoderError.diagnostics
            if let diagnostics {
                logHardwareEncoderDiagnostics(
                    diagnostics,
                    outcome: "failed"
                )
            }
            throw SubtitleVideoExportRenderError.hardwareEncoderUnavailable(
                encoderError.localizedDescription,
                diagnostics: diagnostics
            )
        } catch {
            throw SubtitleVideoExportRenderError.hardwareEncoderUnavailable(
                error.localizedDescription,
                diagnostics: nil
            )
        }
        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "subtitle-video-export"
        )
        var keepsScopedOutput = false
        defer {
            if !keepsScopedOutput {
                try? FileManager.default.removeItem(at: tempDirectoryURL)
            }
        }
        logger.debug("scoped export directory created")
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)
        let cues = makeCues(from: subtitles, settings: settings, fps: plan.fps)
        logger.debug("cues created count=\(cues.count)")
        do {
            try await render(
                plan: plan,
                cues: cues,
                settings: settings.normalized,
                outputURL: outputURL,
                fileType: SubtitleExportFileNaming.fileType(for: plan.outputFormat),
                encoder: encoder,
                reportProgress: reportProgress,
                reportActivity: reportActivity,
                emphasis: emphasis,
                decorOverlay: DecorExportOverlay.make(
                    data: decorData,
                    fps: plan.fps,
                    renderSize: CGSize(width: plan.renderWidth, height: plan.renderHeight)
                )
            )
        } catch is CancellationError {
            throw SubtitleVideoExportRenderError.cancelled
        } catch let error as SubtitleVideoExportRenderError {
            throw error.attachingHardwareEncoderDiagnostics(
                encoder.diagnosticsSnapshot
            )
        } catch HardwareVideoEncoderError.cancelled {
            throw SubtitleVideoExportRenderError.cancelled
        } catch let error as HardwareVideoEncoderError {
            throw SubtitleVideoExportRenderError.hardwareEncoderUnavailable(error.localizedDescription,
                diagnostics: logHardwareEncoderFailure(error, encoder: encoder))
        } catch {
            throw SubtitleVideoExportRenderError.finalizeFailed(String(describing: error),
                diagnostics: encoder.diagnosticsSnapshot)
        }
        keepsScopedOutput = true
        return (
            outputURL,
            SubtitleVideoExportDiagnostics(
                encodingBackend: "VideoToolbox.hardware",
                hardwareEncoderUsed: true,
                effectiveEncoderID: encoder.encoderID,
                codec: "HEVCWithAlpha",
                hardwareEncoderDiagnostics: encoder.diagnosticsSnapshot
            )
        )
    }

    private nonisolated static func makeHardwareAlphaEncoder(
        plan: SubtitleVideoExportPlan
    ) throws -> HardwareVideoEncoder {
        try makeHardwareAlphaEncoder(width: plan.renderWidth, height: plan.renderHeight, fps: plan.fps)
    }

    /// The transparent HEVC-with-alpha encoder of this renderer, for any size.
    /// FCPEMO1214: the Final Cut emoticon movies use the same encoder.
    nonisolated static func makeHardwareAlphaEncoder(
        width: Int,
        height: Int,
        fps: Double
    ) throws -> HardwareVideoEncoder {
        var attributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: width,
            height: height
        )
        attributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        let parameters = HEVCExportBitratePolicy.parameters(
            width: width,
            height: height,
            fps: fps,
            tier: .high,
            isHDR: false
        )
        let encoder = try HardwareVideoEncoder(
            codec: kCMVideoCodecType_HEVCWithAlpha,
            width: width,
            height: height,
            averageBitRate: parameters.averageBitRateBitsPerSecond,
            frameRate: fps,
            profileLevel: kVTProfileLevel_HEVC_Main_AutoLevel as String,
            colorSpace: .bt709,
            sourceImageBufferAttributes: attributes as CFDictionary,
            pixelFormat: kCVPixelFormatType_32BGRA,
            preservesAlpha: true,
            maximumQueuedFrameCount: VideoOutputSamplePipeline.frameLimit(width: width, height: height)
        )
        try encoder.prepareFormatHint(
            width: width,
            height: height,
            sourceImageBufferAttributes: attributes as CFDictionary
        )
        return encoder
    }

    private nonisolated static func logHardwareEncoderDiagnostics(
        _ diagnostics: HardwareVideoEncoderDiagnostics,
        outcome: String
    ) {
        let message = [
            "outcome=\(outcome)",
            "codec=\(diagnostics.codecFourCC)",
            "width=\(diagnostics.width)",
            "height=\(diagnostics.height)",
            "fps=\(diagnostics.frameRate)",
            "session_create=\(String(describing: diagnostics.sessionCreateStatus))",
            "supported_properties=\(String(describing: diagnostics.supportedPropertyQueryStatus))",
            "preserve_alpha_supported=\(String(describing: diagnostics.preserveAlphaPropertySupported))",
            "preserve_alpha_status=\(String(describing: diagnostics.preserveAlphaPropertyStatus))",
            "alpha_mode_supported=\(String(describing: diagnostics.alphaModePropertySupported))",
            "alpha_mode_status=\(String(describing: diagnostics.alphaModePropertyStatus))",
            "prepare=\(String(describing: diagnostics.prepareStatus))",
            "hardware_readback=\(String(describing: diagnostics.hardwareReadbackStatus))",
            "using_hardware=\(String(describing: diagnostics.usingHardware))",
            "encoder_id_readback=\(String(describing: diagnostics.encoderIDReadbackStatus))",
            "encoder_id=\(diagnostics.encoderID ?? "nil")"
        ].joined(separator: " ")
        logger.info("hardware_encoder_diagnostics \(message, privacy: .public)")
        AutomationLogger.shared.log("subtitle_video_hardware_encoder", fields: [
            "outcome": .string(outcome), "diagnostics": .string(message)
        ])
    }

    private nonisolated static func logHardwareEncoderFailure(
        _ error: HardwareVideoEncoderError,
        encoder: HardwareVideoEncoder
    ) -> HardwareVideoEncoderDiagnostics {
        let diagnostics = error.diagnostics ?? encoder.diagnosticsSnapshot
        logHardwareEncoderDiagnostics(
            diagnostics,
            outcome: "failed"
        )
        return diagnostics
    }

    private struct Cue {
        let startFrame: Int
        let endFrameExclusive: Int
        let segment: SubtitleSegment
    }

    private struct RenderStyle {
        /// One immutable geometry source for all CoreText/export adapters.
        /// The scalar fields below remain as compatibility shims for the
        /// existing drawing code, but geometry-sensitive paths consume this
        /// plan directly so they cannot drift from preview/player metrics.
        let canonicalPlan: SubtitleRenderPlan
        nonisolated(unsafe) let font: CTFont
        let alignment: CTTextAlignment
        let lineSpacing: CGFloat
        let maxTextWidth: CGFloat
        let textColor: CGColor
        let borderColor: CGColor
        let borderWidth: CGFloat
        let shadowColor: CGColor?
        let shadowOffset: CGSize
        let verticalOffset: CGFloat
        let bottomInset: CGFloat
        let backgroundColor: CGColor?
        let backgroundCornerRadius: CGFloat
        let backgroundMargin: CGFloat
        /// Additional authored vertical background size, scaled in the same
        /// coordinate space as the caption and split evenly above/below it.
        let backgroundExtraHeight: CGFloat
        let backgroundExtraWidth: CGFloat
        let backgroundFitFraction: CGFloat?
        let iconAlignmentMode: SubtitleIconAlignmentMode
        let avatarSize: CGFloat
        let renderWidth: CGFloat
        let renderHeight: CGFloat
        /// The container the presentation metrics were scaled against, kept so a
        /// prefix span can be scaled through the same functions as the caption.
        let metricsContainerWidth: CGFloat
        let metricsContainerHeight: CGFloat?
        /// Width used as the fullscreen reference for all scalable style
        /// metrics. Export uses the canonical 3840px width; the player passes
        /// the active scene's fullscreen video-content width so its raster
        /// scales down with the editor widget.
        let metricsReferenceWidth: CGFloat
        let renderResources: SubtitleVideoExportRenderResources?
    }

    /// Everything the CoreText passes need to draw one styled prefix span.
    private struct PrefixSpanPlan {
        let range: NSRange
        nonisolated(unsafe) let font: CTFont?
        let baselineOffset: CGFloat
        let textColor: CGColor?
        let boxColor: CGColor?
        let boxPaddingX: CGFloat
        let boxPaddingY: CGFloat
        let boxCornerRadius: CGFloat
        nonisolated(unsafe) let separatorFont: CTFont
        let separatorKern: CGFloat
    }

    private struct RenderedLineLayout {
        let line: SubtitleVideoExportRenderedLine
        nonisolated(unsafe) let strokeString: NSAttributedString
        nonisolated(unsafe) let shadowString: NSAttributedString?
        let textSize: CGSize
        let textTopOffset: CGFloat
        let avatarTopOffset: CGFloat
        let resolvedRowHeight: CGFloat
        let avatarImage: CGImage?
        let avatarSize: CGFloat
        let avatarGap: CGFloat
        let prefixSpan: PrefixSpanPlan?
        nonisolated(unsafe) let prefixBoxAttributes: [NSAttributedString.Key: Any]?
        /// EMPHDS1213: drawn over the stroke pass to thicken bold emphasis in
        /// a font that has no heavier face. nil when nothing needs it.
        nonisolated(unsafe) var syntheticBoldString: NSAttributedString? = nil

        nonisolated var avatarBlockWidth: CGFloat {
            avatarImage == nil ? 0 : avatarSize + avatarGap
        }

        nonisolated var rowWidth: CGFloat {
            avatarBlockWidth + textSize.width
        }

        nonisolated var rowHeight: CGFloat {
            resolvedRowHeight
        }
    }

    private nonisolated static func resolveRenderWidth(
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?,
        isPremiumActive: Bool
    ) throws -> Int {
        switch widthMode {
        case .matchLoadedVideo:
            guard let loadedVideoWidth, loadedVideoWidth > 0 else {
                throw SubtitleVideoExportValidationError.missingLoadedVideoWidth
            }
            let rawWidth = SubtitleExportFileNaming.even(clampedWidth(loadedVideoWidth))
            if !isPremiumActive && rawWidth > 1920 {
                return 1920
            }
            return rawWidth
        case .custom:
            guard let customWidth, customWidth >= 320 else {
                throw SubtitleVideoExportValidationError.invalidCustomWidth
            }
            return SubtitleExportFileNaming.even(clampedWidth(customWidth))
        }
    }

    private nonisolated static func render(
        plan: SubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        outputURL: URL,
        fileType: AVFileType,
        encoder: HardwareVideoEncoder,
        reportProgress: @escaping @Sendable (Double) async -> Void,
        reportActivity: @escaping @Sendable (SubtitleVideoExportActivity) async -> Void,
        emphasis: SubtitleEmphasis,
        decorOverlay: DecorExportOverlay? = nil
    ) async throws {
        logger.debug("render entry")
        try? FileManager.default.removeItem(at: outputURL)
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: fileType) else {
            throw SubtitleVideoExportRenderError.writerUnavailable()
        }
        guard let formatDescription = encoder.formatDescription else {
            throw SubtitleVideoExportRenderError.unsupportedVideoCodec()
        }

        let writerInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: formatDescription
        )
        writerInput.expectsMediaDataInRealTime = false
        // Pixels are already rendered in display orientation, so the hardware
        // HEVC-alpha MOV track must not carry another rotation or mirror transform.
        writerInput.transform = .identity
        guard writer.canAdd(writerInput) else {
            throw SubtitleVideoExportRenderError.writerInputUnavailable()
        }
        writer.add(writerInput)

        var pool: CVPixelBufferPool?
        var pixelBufferAttributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: plan.renderWidth,
            height: plan.renderHeight
        )
        pixelBufferAttributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        CVPixelBufferPoolCreate(
            kCFAllocatorDefault,
            nil,
            pixelBufferAttributes as CFDictionary,
            &pool
        )

        guard writer.startWriting() else {
            throw SubtitleVideoExportRenderError.writerUnavailable()
        }
        writer.startSession(atSourceTime: .zero)
        var writerCompleted = false
        defer {
            if !writerCompleted, writer.status == .writing {
                writerInput.markAsFinished()
                writer.cancelWriting()
            }
        }

        guard let pool else {
            writer.cancelWriting()
            throw SubtitleVideoExportRenderError.pixelBufferPoolUnavailable()
        }

        let renderStyle = makeRenderStyle(
            settings: settings,
            width: plan.renderWidth,
            height: plan.renderHeight,
            referenceHeight: CGFloat(plan.referenceVideoHeight),
            presentationReferenceWidth: plan.presentationReferenceWidth
        )
        // Decode each speaker avatar once for the whole export instead of once
        // per distinct cue that carries it (same token recurs across cues).
        let avatarImageCache = ExportAvatarImageCache()
        let compositionPlan = ExportOverlayCompositionPlan(
            canvasWidth: plan.renderWidth,
            canvasHeight: plan.renderHeight,
            fps: plan.fps,
            layers: cues.enumerated().map { index, cue in
                let renderedCue = SubtitleVideoExportRenderer.renderedCue(
                    for: cue.segment,
                    settings: settings,
                    emphasis: emphasis.spans(for: cue.segment.id)
                )
                return SubtitleExportOverlayAdapter.layer(
                    stableID: "subtitle-\(index)",
                    startFrame: cue.startFrame,
                    endFrameExclusive: cue.endFrameExclusive,
                    canvasFrame: CGRect(
                        x: 0,
                        y: 0,
                        width: CGFloat(plan.renderWidth),
                        height: CGFloat(plan.renderHeight)
                    ),
                    renderedCue: renderedCue,
                    includesBackground: settings.isBackgroundEnabled
                )
            }
        )
        let cueIndexByLayerID = Dictionary(
            uniqueKeysWithValues: cues.indices.map { ("subtitle-\($0)", $0) }
        )
        var activeCueSignature = ""
        var activeRenderedCue: SubtitleVideoExportRenderedCue?
        var lastReportedPercent = -1

        // The rendered pixel content only changes at cue/gap boundaries (tracked
        // by `activeCueSignature`; "" for no-subtitle frames). Rebuild the pixel
        // buffer once per content run and append it read-only for every frame that
        // shares the same content, instead of a per-frame memset + full-frame blit.
        // Each rebuild pulls a fresh buffer from the pool so an in-flight append of
        // the previous buffer is never mutated underneath the encoder.
        var cachedBuffer: CVPixelBuffer?
        var cachedBufferSignature: String?

        // Variable-frame-rate output: append a sample only when the visible
        // content changes (a cue/gap boundary). The appended frame persists until
        // the next appended sample, so a long run of identical frames costs a
        // single append + encode instead of thousands. A final sample is appended
        // after the loop so the track still spans the full source duration.
        var lastAppendedSignature: String?
        var appendedAnyFrame = false
        var lastAppendedFrame = -1

        // Thermal throttle state. The policy delay is a *sleep budget per
        // evaluation window*, not a per-event penalty: see the block below.
        var thermalPacer = ExportThermalPacer()

        let evaluationSchedule = SubtitleVideoExportEvaluationSchedule(
            boundaries: cues.flatMap { [$0.startFrame, $0.endFrameExclusive] },
            totalFrames: plan.totalFrames,
            animates: settings.speakerAvatarProjectConfiguration.normalized.speakerBehaviors
                .contains { $0.character != nil })
        let renderStarted = ProcessInfo.processInfo.systemUptime
        var evaluatedFrames = 0
        var encodedFrames = 0
        var rasterSeconds = 0.0
        let pipeline = VideoOutputSamplePipeline(encoder: encoder, input: writerInput, writer: writer,
            maximumQueuedFrames: VideoOutputSamplePipeline.frameLimit(width: plan.renderWidth, height: plan.renderHeight))
        var lastActivityPercent = -1
        await reportProgress(0)
        var frame = 0
        while frame < plan.totalFrames {
            evaluatedFrames += 1
            let activityPercent = Int(Double(frame) / Double(max(1, plan.totalFrames)) * 100)
            let reportsActivity = activityPercent != lastActivityPercent
            if reportsActivity {
                lastActivityPercent = activityPercent
                await reportActivity(.init(stage: .rasterizing, completedFrames: frame, totalFrames: plan.totalFrames))
            }
            if Task.isCancelled {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw SubtitleVideoExportRenderError.cancelled
            }

            let activeLayer = compositionPlan.activeLayers(at: frame).last
            if let activeLayer,
               let activeCueIndex = cueIndexByLayerID[activeLayer.stableID] {
                let renderedCue = renderedCue(
                    for: cues[activeCueIndex].segment,
                    settings: settings,
                    projectFrame: frame,
                    fps: plan.fps,
                    emphasis: emphasis.spans(for: cues[activeCueIndex].segment.id)
                )
                let layerSignature = [
                    renderedCue.renderSignature,
                    String(format: "%.3f,%.3f,%.3f,%.3f", activeLayer.canvasFrame.minX, activeLayer.canvasFrame.minY, activeLayer.canvasFrame.width, activeLayer.canvasFrame.height),
                    String(format: "%.4f", activeLayer.opacity)
                ].joined(separator: "|")
                if layerSignature != activeCueSignature {
                    activeRenderedCue = renderedCue
                    activeCueSignature = layerSignature
                }
            } else {
                activeCueSignature = ""
                activeRenderedCue = nil
            }
            // DECVID1214: the decoration on screen is part of what this frame
            // shows, so a change in it alone also appends a new frame.
            let decorKey = decorOverlay?.appearanceKey(atFrame: frame) ?? ""
            let contentSignature = SubtitleVideoExportDecorSchedule.contentSignature(
                cueSignature: activeCueSignature, decorKey: decorKey)

            if !appendedAnyFrame || lastAppendedSignature != contentSignature {
                if reportsActivity {
                    await reportActivity(.init(stage: .encoding, completedFrames: frame, totalFrames: plan.totalFrames))
                }
                try await pipeline.waitForCapacity()

                if cachedBuffer == nil || cachedBufferSignature != contentSignature {
                    // Drop our previous hold before allocation; the pipeline retains
                    // any still-pending immutable frame independently.
                    cachedBuffer = nil
                    let rasterStarted = ProcessInfo.processInfo.systemUptime
                    guard let pixelBuffer = SubtitleVideoExportRenderBuffers.makePixelBuffer(from: pool) else {
                        writerInput.markAsFinished()
                        writer.cancelWriting()
                        throw SubtitleVideoExportRenderError.pixelBufferCreationFailed()
                    }
                    guard try autoreleasepool(invoking: {
                        try drawOverlay(into: pixelBuffer, cue: activeRenderedCue, style: renderStyle,
                            avatarCache: avatarImageCache,
                            decorImage: decorKey.isEmpty ? nil : decorOverlay?.cgImage(atFrame: frame))
                    }) else {
                        writerInput.markAsFinished()
                        writer.cancelWriting()
                        throw SubtitleVideoExportRenderError.pixelBufferCreationFailed()
                    }
                    rasterSeconds += ProcessInfo.processInfo.systemUptime - rasterStarted
                    cachedBuffer = pixelBuffer
                    cachedBufferSignature = contentSignature
                }

                guard let pixelBuffer = cachedBuffer else {
                    writerInput.markAsFinished()
                    writer.cancelWriting()
                    throw SubtitleVideoExportRenderError.pixelBufferCreationFailed()
                }

                let presentationTime = FrameTimeQuantizer.cmTime(
                    for: frame,
                    fps: plan.fps
                )
                CVBufferSetAttachment(
                    pixelBuffer,
                    kCVImageBufferAlphaChannelModeKey,
                    kCVImageBufferAlphaChannelMode_PremultipliedAlpha,
                    .shouldPropagate
                )
                try pipeline.submit(pixelBuffer, at: presentationTime,
                    duration: FrameTimeQuantizer.cmTime(for: 1, fps: plan.fps),
                    completedTimelineFrames: evaluationSchedule.nextFrame(after: frame, hasVisibleCue: activeLayer != nil))
                try pipeline.drainAvailable()
                encodedFrames += 1
                lastAppendedSignature = contentSignature
                appendedAnyFrame = true
                lastAppendedFrame = frame

                // Thermal throttle (P1, ★always-120Hz / thermal-first invariant).
                // Appends are the sustained hardware-encoder work in this VFR
                // loop (they happen only on content change), so pace/pause right
                // after a real append — never on no-content frames, which do no
                // encoder work. The thermal source is the AdaptiveResourceGovernor
                // (one debounced signal, also driven by AISS_FORCE_RESOURCE_THERMAL
                // for device automation). This runs off the main actor (the
                // renderer is nonisolated on a background Task); the pause loop
                // stays cancellable and tears the writer down on cancel exactly
                // like the loop's other exits, so the export Task's cancel lever
                // still works while thermally paused.
                // The policy's delay is an *inter-frame* budget, which is the
                // right shape only when the loop does about that much work per
                // iteration. This loop is VFR: it can spend many frame steps
                // doing no encoder work at all and then append once, so paying
                // the delay on every append still compounds it into idle time
                // that buys no thermal recovery. It is spent at most once per
                // `delay * 2` of wall time — sleep for the delay, work for the
                // delay — which holds a 50% duty cycle instead. The burned
                // export path measured 3,747 s of pure throttle sleep on a
                // 6,585 s export while the device stayed at `.serious` from
                // the first sample to the last, so the fixed per-event delay
                // demonstrably does not cool the device.
                let thermalStartedAt = ProcessInfo.processInfo.systemUptime
                if let decision = thermalPacer.evaluateIfDue(at: thermalStartedAt),
                   case .pause = decision {
                    await reportActivity(.init(stage: .cooling, completedFrames: frame, totalFrames: plan.totalFrames))
                    while !ExportThermalThrottlePolicy.canResumeFromPause(
                        thermalState: AdaptiveResourceGovernor.shared.currentThermalState
                    ) {
                        if Task.isCancelled {
                            writerInput.markAsFinished()
                            writer.cancelWriting()
                            throw SubtitleVideoExportRenderError.cancelled
                        }
                        // 200ms cool-down poll — long enough to shed heat, short
                        // enough that a user cancel is honored promptly.
                        try await Task.sleep(nanoseconds: 200_000_000)
                    }
                    await reportActivity(.init(stage: .encoding, completedFrames: frame, totalFrames: plan.totalFrames))
                    thermalPacer.resumedFromPause(
                        at: ProcessInfo.processInfo.systemUptime,
                        after: decision
                    )
                }
                let thermalDelay = thermalPacer.takePendingDelay()
                if thermalDelay > 0 {
                    try await Task.sleep(
                        nanoseconds: UInt64(thermalDelay * 1_000_000_000)
                    )
                }
            }

            let nextFrame = SubtitleVideoExportDecorSchedule.nextFrame(
                after: frame,
                subtitleNextFrame: evaluationSchedule.nextFrame(after: frame, hasVisibleCue: activeLayer != nil),
                decorOverlay: decorOverlay)
            try pipeline.drainAvailable()
            let completedFrame = pipeline.metrics.submittedFrames == pipeline.metrics.writtenFrames
                ? nextFrame : min(nextFrame, pipeline.metrics.completedTimelineFrames)
            // Reserve 100% for successful writer finalization, including the final hold sample.
            let progress = min(0.99, Double(completedFrame) / Double(max(plan.totalFrames, 1)))
            let percent = Int((progress * 100).rounded(.down))
            if percent != lastReportedPercent {
                lastReportedPercent = percent
                await reportProgress(progress)
            }
            frame = nextFrame
        }

        await reportActivity(.init(stage: .finalizing, completedFrames: plan.totalFrames, totalFrames: plan.totalFrames))

        // The last content run only contributed a sample at its first frame, so
        // re-append it at the final frame time to make the track span the full
        // source duration instead of ending at the last content change.
        if plan.totalFrames > 0,
           appendedAnyFrame,
           lastAppendedFrame != plan.totalFrames - 1,
           let pixelBuffer = cachedBuffer {
            try await pipeline.waitForCapacity()
            try pipeline.submit(pixelBuffer,
                at: FrameTimeQuantizer.cmTime(for: plan.totalFrames - 1, fps: plan.fps),
                duration: FrameTimeQuantizer.cmTime(for: 1, fps: plan.fps),
                completedTimelineFrames: plan.totalFrames)
        }
        // Flush once and mux every accepted frame before fixing the track end.
        try await pipeline.finish()

        // Bound the session to the planned track duration. In VFR sparse-append a
        // held frame's duration is (next sample PTS − this PTS); the *last* sample
        // has no successor, so without an explicit session end AVAssetWriter gives
        // it the same long duration as the preceding held-frame run (e.g. a 150s→180s
        // no-subtitle stretch), inflating the container duration to ~210s even
        // though the last frame sits at ~180s (DEX-022). Ending the session at the
        // planned duration clamps the final sample to a single frame so the
        // container duration matches the source.
        if plan.totalFrames > 0, appendedAnyFrame {
            let endTime = FrameTimeQuantizer.cmTime(
                for: plan.totalFrames,
                fps: plan.fps
            )
            writer.endSession(atSourceTime: endTime)
        }
        let finalizationStarted = ProcessInfo.processInfo.systemUptime
        writerInput.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            let reason = writer.error?.localizedDescription ?? "Subtitle video finalize failed."
            throw SubtitleVideoExportRenderError.finalizeFailed(reason)
        }
        writerCompleted = true
        AutomationLogger.shared.log("subtitle_video_render_completed", fields: [
            "filename": .string(outputURL.lastPathComponent), "total_frames": .int(plan.totalFrames),
            "evaluated_frames": .int(evaluatedFrames), "encoded_content_frames": .int(encodedFrames),
            "raster_ms": .double(rasterSeconds * 1_000),
            "encode_ms": .double((pipeline.metrics.submitSeconds + pipeline.metrics.encoderWaitSeconds) * 1_000),
            "encode_submit_ms": .double(pipeline.metrics.submitSeconds * 1_000),
            "encoder_wait_ms": .double(pipeline.metrics.encoderWaitSeconds * 1_000),
            "writer_wait_ms": .double(pipeline.metrics.writerWaitSeconds * 1_000),
            "mux_ms": .double(pipeline.metrics.muxSeconds * 1_000),
            "encoder_finish_ms": .double(pipeline.metrics.finishSeconds * 1_000),
            "writer_finish_ms": .double((ProcessInfo.processInfo.systemUptime - finalizationStarted) * 1_000),
            "submitted_frames": .int(pipeline.metrics.submittedFrames),
            "written_frames": .int(pipeline.metrics.writtenFrames),
            "peak_queued_frames": .int(pipeline.metrics.peakQueuedFrames),
            "elapsed_ms": .double((ProcessInfo.processInfo.systemUptime - renderStarted) * 1_000)
        ])
        await reportProgress(1)
    }

    private nonisolated static func makeCues(
        from subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fps: Double
    ) -> [Cue] {
        subtitles
            .filter { !$0.isGap }
            .compactMap { segment -> Cue? in
                guard !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                guard let interval = SubtitleCueFrameSchedule.interval(
                    startSeconds: segment.start,
                    endSeconds: segment.end,
                    fps: fps
                ) else {
                    return nil
                }
                return Cue(
                    startFrame: interval.startFrame,
                    endFrameExclusive: interval.endFrameExclusive,
                    segment: segment
                )
            }
            .sorted {
                if $0.startFrame == $1.startFrame {
                    return $0.endFrameExclusive < $1.endFrameExclusive
                }
                return $0.startFrame < $1.startFrame
            }
    }

    nonisolated static func renderedText(for segment: SubtitleSegment, settings: SubtitleStyleSettings) -> String {
        renderedCue(for: segment, settings: settings).text
    }

    nonisolated static func renderedCue(
        for segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        projectFrame: Int? = nil,
        fps: Double = 30,
        renderResources: SubtitleVideoExportRenderResources? = nil,
        emphasis: [SubtitleEmphasisSpan]? = nil
    ) -> SubtitleVideoExportRenderedCue {
        let normalized = renderResources?.normalized(settings) ?? settings.normalized
        let emphasisSpans = emphasis ?? renderResources?.subtitleEmphasis.spans(for: segment.id) ?? []
        let baseText = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseText.isEmpty else {
            return SubtitleVideoExportRenderedCue(
                text: "",
                avatarToken: nil,
                avatarCropMode: nil,
                avatarShowsBorder: false,
                avatarBorderStyle: .none,
                speakerColorHex: nil
            )
        }
        let isArt = FeaturePhoneArtPolicy.isArt(segment.text)
        // Art rows are re-wrapped, so their words no longer sit on the line
        // the span names; text art keeps its own look.
        let lineEmphasis = isArt ? [] : emphasisSpans
        let renderedLines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: normalized,
            isPremiumActive: true,
            projectFrame: projectFrame,
            fps: fps
        ).map { line -> SubtitleVideoExportRenderedLine in
            let trimmedPrefix = line.prefixText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let trimmedText = isArt
                ? FeaturePhoneArtPolicy.trimmingLineEnd(line.text)
                : line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = trimmedPrefix.isEmpty ? trimmedText : "\(trimmedPrefix) \(trimmedText)"
            let spansOnLine = lineEmphasis.filter { $0.line == line.index }
            let trimmedAvatarToken = line.avatarToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return SubtitleVideoExportRenderedLine(
                lineIndex: line.index,
                text: text,
                avatarToken: trimmedAvatarToken.isEmpty ? nil : trimmedAvatarToken,
                avatarCropMode: trimmedAvatarToken.isEmpty ? nil : line.avatarCropMode,
                avatarShowsBorder: line.avatarShowsBorder ?? false,
                avatarBackgroundColorHex: trimmedAvatarToken.isEmpty ? nil : line.avatarBackgroundColorHex,
                avatarBorderStyle: line.avatarBorderStyle ?? .none,
                avatarBorderColorHex: trimmedAvatarToken.isEmpty ? nil : line.avatarBorderColorHex,
                speakerColorHex: line.speakerID.flatMap { normalized.speakerColorHex(forSpeakerID: $0) },
                textColorHex: line.textColorHex,
                prefixText: trimmedPrefix.isEmpty ? nil : trimmedPrefix,
                prefixStyle: trimmedPrefix.isEmpty
                    ? nil
                    : pinnedPrefixStyle(
                        SubtitlePrefixStylePresentation.resolve(
                            settings: normalized,
                            speakerID: line.speakerID
                        ),
                        settings: settings,
                        normalizedSettings: normalized,
                        speakerID: line.speakerID,
                        renderResources: renderResources
                    ),
                emphasis: spansOnLine
            )
        }
        let text = renderedLines.map(\.text).joined(separator: "\n")
        let firstDecoratedLine = renderedLines.first { $0.avatarToken != nil }
        return SubtitleVideoExportRenderedCue(
            text: text,
            avatarToken: firstDecoratedLine?.avatarToken,
            avatarCropMode: firstDecoratedLine?.avatarCropMode,
            avatarShowsBorder: firstDecoratedLine?.avatarShowsBorder ?? false,
            avatarBackgroundColorHex: firstDecoratedLine?.avatarBackgroundColorHex,
            avatarBorderStyle: firstDecoratedLine?.avatarBorderStyle ?? .none,
            avatarBorderColorHex: firstDecoratedLine?.avatarBorderColorHex,
            speakerColorHex: firstDecoratedLine?.speakerColorHex,
            textColorHex: firstDecoratedLine?.textColorHex ?? normalized.textColorHex,
            lines: renderedLines,
            isPreformattedArt: isArt
        )
    }

    private nonisolated static func pinnedPrefixStyle(
        _ resolved: ResolvedSubtitlePrefixStyle,
        settings: SubtitleStyleSettings,
        normalizedSettings: SubtitleStyleSettings,
        speakerID: String?,
        renderResources: SubtitleVideoExportRenderResources?
    ) -> ResolvedSubtitlePrefixStyle {
        guard let renderResources,
              let slot = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else {
            return resolved
        }
        let prefix = settings.speakerPrefixStyle(for: slot)
        let family = prefix.usesCustomFont
            ? SubtitleStyleFontCatalog.normalizedFamily(
                prefix.fontFamily,
                customSnapshot: renderResources.customFontSnapshot
            )
            : normalizedSettings.fontFamily
        return ResolvedSubtitlePrefixStyle(
            hasCustomFont: resolved.hasCustomFont,
            appliesResolvedFont: resolved.appliesResolvedFont,
            hasCustomTextColor: resolved.hasCustomTextColor,
            fontFamily: family,
            fontSize: resolved.fontSize,
            isBold: resolved.isBold,
            textColorHex: resolved.textColorHex,
            borderWidth: resolved.borderWidth,
            borderColorHex: resolved.borderColorHex,
            isShadowEnabled: resolved.isShadowEnabled,
            shadowColorHex: resolved.shadowColorHex,
            shadowOffsetX: resolved.shadowOffsetX,
            shadowOffsetY: resolved.shadowOffsetY,
            isBackgroundEnabled: resolved.isBackgroundEnabled,
            backgroundColorHex: resolved.backgroundColorHex,
            backgroundOpacityPercent: resolved.backgroundOpacityPercent,
            backgroundCornerRadius: resolved.backgroundCornerRadius,
            backgroundMargin: resolved.backgroundMargin,
            spacingAdjustmentPercent: resolved.spacingAdjustmentPercent
        )
    }

    /// Counts the physical text lines produced by the same CoreText style and
    /// width used by the Canvas/export rasterizer. This is diagnostic-only:
    /// it never changes caption text, timing, or export layout.
    nonisolated static func renderedLineCount(
        for segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        width: Int,
        height: Int,
        referenceHeight: CGFloat? = nil
    ) -> Int {
        let cue = renderedCue(for: segment, settings: settings)
        guard !cue.text.isEmpty else { return 0 }
        let style = makeRenderStyle(
            settings: settings.normalized,
            width: width,
            height: height,
            referenceHeight: referenceHeight
        )
        let paragraph = paragraphStyle(
            alignment: style.alignment,
            lineSpacing: style.lineSpacing
        )
        let attributes = baseAttributes(
            font: style.font,
            textColor: style.textColor,
            paragraphStyle: paragraph,
            strokeColor: nil,
            strokeWidth: 0
        )

        if !cue.lines.isEmpty {
            return cue.lines.reduce(into: 0) { count, line in
                let hasAvatar = line.avatarToken?.isEmpty == false
                let avatarSize = resolvedAvatarSize(hasAvatar: hasAvatar, style: style)
                let avatarGap = hasAvatar
                    ? SubtitleOverlayPresentationMetrics.roundedPixel(avatarSize * 0.22)
                    : 0
                let textWidth = max(24, style.maxTextWidth - avatarSize - avatarGap)
                count += physicalLineCount(
                    NSAttributedString(string: line.text, attributes: attributes),
                    maxWidth: textWidth
                )
            }
        }

        return physicalLineCount(
            NSAttributedString(string: cue.text, attributes: attributes),
            maxWidth: style.maxTextWidth
        )
    }

    nonisolated static func makeOverlayImage(
        text: String,
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings,
        referenceHeight: CGFloat? = nil
    ) throws -> CGImage {
        let normalized = settings.normalized
        let renderStyle = makeRenderStyle(
            settings: normalized,
            width: width,
            height: height,
            referenceHeight: referenceHeight
        )
        let cue = SubtitleVideoExportRenderedCue(
            text: text,
            avatarToken: nil,
            avatarCropMode: nil,
            avatarShowsBorder: false,
            speakerColorHex: nil
        )
        return try makeFrameImage(
            cue: cue,
            width: width,
            height: height,
            style: renderStyle
        )
    }

    nonisolated static func makeOverlayImage(
        cue: SubtitleVideoExportRenderedCue,
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings,
        referenceHeight: CGFloat? = nil
    ) throws -> CGImage {
        let normalized = settings.normalized
        let renderStyle = makeRenderStyle(
            settings: normalized,
            width: width,
            height: height,
            referenceHeight: referenceHeight
        )
        return try makeFrameImage(
            cue: cue,
            width: width,
            height: height,
            style: renderStyle
        )
    }

    nonisolated static func drawOverlay(into pixelBuffer: CVPixelBuffer,
        cue: SubtitleVideoExportRenderedCue?, settings: SubtitleStyleSettings) throws -> Bool {
        let width = CVPixelBufferGetWidth(pixelBuffer), height = CVPixelBufferGetHeight(pixelBuffer)
        return try drawOverlay(into: pixelBuffer, cue: cue,
            style: makeRenderStyle(settings: settings.normalized, width: width, height: height))
    }

    private nonisolated static func drawOverlay(into pixelBuffer: CVPixelBuffer,
        cue: SubtitleVideoExportRenderedCue?, style: RenderStyle,
        avatarCache: ExportAvatarImageCache? = nil,
        decorImage: CGImage? = nil) throws -> Bool {
        try SubtitleVideoExportRenderBuffers.drawPixelBuffer(pixelBuffer) { context in
            if let decorImage {
                // DECVID1214: decoration under the subtitles, as in the burned
                // export; the bitmap is full-canvas and upright.
                drawDecor(decorImage, into: context,
                    width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
            }
            if let cue {
                try drawFrame(cue: cue, context: context,
                    width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer),
                    style: style, avatarCache: avatarCache)
            }
        }
    }

    /// Draws the full-canvas decoration bitmap into an unflipped context.
    nonisolated static func drawDecor(_ image: CGImage, into context: CGContext, width: Int, height: Int) {
        context.saveGState()
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.restoreGState()
    }

    /// Still-image exports resolve the requested project frame through the
    /// same cue builder and raster path as live preview and both video export
    /// engines. Callers never need to duplicate avatar animation decisions.
    nonisolated static func makeOverlayImage(
        segment: SubtitleSegment,
        projectFrame: Int,
        fps: Double,
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings,
        referenceHeight: CGFloat? = nil
    ) throws -> CGImage {
        try makeOverlayImage(
            cue: renderedCue(
                for: segment,
                settings: settings,
                projectFrame: projectFrame,
                fps: fps
            ),
            width: width,
            height: height,
            settings: settings,
            referenceHeight: referenceHeight
        )
    }

    nonisolated static func makeOverlayFrame(
        cue: SubtitleVideoExportRenderedCue,
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings,
        referenceHeight: CGFloat? = nil,
        presentationReferenceWidth: CGFloat? = nil
    ) throws -> SubtitleVideoExportOverlayFrame {
        let renderStyle = makeRenderStyle(
            settings: settings.normalized,
            width: width,
            height: height,
            referenceHeight: referenceHeight,
            presentationReferenceWidth: presentationReferenceWidth
        )
        var regions: [SubtitleVideoExportAvatarRegion] = []
        let image = try makeFrameImage(
            cue: cue,
            width: width,
            height: height,
            style: renderStyle,
            avatarRegionCollector: { lineIndex, rect in
                regions.append(
                    SubtitleVideoExportAvatarRegion(
                        lineIndex: lineIndex,
                        rect: rect
                    )
                )
            }
        )
        return SubtitleVideoExportOverlayFrame(
            image: image,
            avatarRegions: regions
        )
    }

    /// Rasterizes overlay bitmaps for a batch of cues, computing the shared
    /// render style (font, metrics, colors — identical for every cue at a fixed
    /// size + style) and decoding speaker avatars ONCE for the whole batch
    /// instead of once per cue. Cues that share a `renderSignature` rasterize a
    /// single time and share the resulting immutable `CGImage`.
    ///
    /// The result is an array parallel to `cues` (`nil` where a cue failed to
    /// rasterize). Output is pixel-identical to calling `makeOverlayImage(cue:)`
    /// per cue — only the redundant per-cue font creation and avatar decoding are
    /// removed. Used by the burned-in renderer, whose overlays all share one size
    /// and style.
    nonisolated static func makeOverlayImages(
        cues: [SubtitleVideoExportRenderedCue],
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings,
        referenceHeight: CGFloat? = nil
    ) -> [CGImage?] {
        let normalized = settings.normalized
        let renderStyle = makeRenderStyle(
            settings: normalized,
            width: width,
            height: height,
            referenceHeight: referenceHeight
        )
        let avatarCache = ExportAvatarImageCache()
        var imagesBySignature: [String: CGImage?] = [:]
        return cues.map { cue in
            let signature = cue.renderSignature
            if let cached = imagesBySignature[signature] {
                return cached
            }
            let image = try? autoreleasepool {
                try makeFrameImage(
                    cue: cue,
                    width: width,
                    height: height,
                    style: renderStyle,
                    avatarCache: avatarCache
                )
            }
            imagesBySignature[signature] = image
            return image
        }
    }

    /// Rasterizes overlay bitmaps one cue at a time while reusing the shared render
    /// style (font, metrics — identical for every cue at a fixed size + style) and
    /// decoding speaker avatars ONCE for the whole export. Unlike
    /// `makeOverlayImages`, which materializes every distinct cue up front, this
    /// lets the burned-in compositor rasterize overlays ON DEMAND (behind its own
    /// LRU) so at most a bounded number of overlay bitmaps are ever resident.
    ///
    /// Output is pixel-identical to
    /// `makeOverlayImage(cue:width:height:settings:referenceHeight:)`. Safe to call
    /// concurrently from the CoreImage filter handler: the render style is
    /// immutable once built and the mutable avatar cache is guarded by a lock, so
    /// `@unchecked Sendable` marks that the lock — not the compiler — enforces the
    /// invariant.
    nonisolated final class OnDemandOverlayImageRenderer: @unchecked Sendable {
        private let width: Int
        private let height: Int
        private let style: RenderStyle
        private let renderResources: SubtitleVideoExportRenderResources?
        // Decode each speaker avatar once for the whole export (the same token
        // recurs across cues); guarded by `lock` because renders may overlap.
        private let avatarCache = ExportAvatarImageCache()
        private let lock = NSLock()

        nonisolated init(
            width: Int,
            height: Int,
            settings: SubtitleStyleSettings,
            referenceHeight: CGFloat? = nil,
            presentationReferenceWidth: CGFloat? = nil,
            renderResources: SubtitleVideoExportRenderResources? = nil
        ) {
            self.width = width
            self.height = height
            self.renderResources = renderResources
            self.style = SubtitleVideoExportRenderer.makeRenderStyle(
                settings: renderResources?.normalized(settings) ?? settings.normalized,
                width: width,
                height: height,
                referenceHeight: referenceHeight,
                presentationReferenceWidth: presentationReferenceWidth,
                renderResources: renderResources
            )
        }

        /// Rasterizes `cue` into an overlay bitmap, or `nil` when rendering fails.
        /// The whole render is serialized on `lock`: the avatar cache is the only
        /// mutable shared state (CoreText/CoreGraphics rendering otherwise uses a
        /// fresh per-call bitmap context), so a single lock keeps it race-free.
        nonisolated func image(for cue: SubtitleVideoExportRenderedCue) -> CGImage? {
            lock.lock()
            defer { lock.unlock() }
            return try? autoreleasepool {
                try SubtitleVideoExportRenderer.makeFrameImage(
                    cue: cue,
                    width: width,
                    height: height,
                    style: style,
                    avatarCache: avatarCache
                )
            }
        }
    }

    private nonisolated static func makeRenderStyle(
        settings: SubtitleStyleSettings,
        width: Int,
        height: Int,
        referenceHeight: CGFloat? = nil,
        presentationReferenceWidth: CGFloat? = nil,
        renderResources: SubtitleVideoExportRenderResources? = nil
    ) -> RenderStyle {
        let normalized = renderResources?.normalized(settings) ?? settings.normalized
        let sourceContainerWidth = CGFloat(width)
        let sourceContainerHeight = referenceHeight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let metricsReferenceWidth = presentationReferenceWidth.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        } ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
        let metricsContainerWidth = sourceContainerWidth
        let metricsContainerHeight = sourceContainerHeight
        let sharedRenderPlan = SubtitleOverlayPresentationMetrics.renderPlan(
            settings: normalized,
            containerWidth: metricsContainerWidth,
            containerHeight: metricsContainerHeight ?? CGFloat(height),
            referenceWidth: metricsReferenceWidth,
            surface: .subtitleVideo,
            includesSpeakerDecoration: true
        )
        let fontSize = sharedRenderPlan.fontSize
        let font = makeFont(
            family: normalized.fontFamily,
            size: fontSize,
            isBold: normalized.isBold,
            fileURL: renderResources?.fontURL(for: normalized.fontFamily)
        )
        return RenderStyle(
            canonicalPlan: sharedRenderPlan,
            font: font,
            alignment: textAlignment(for: normalized.alignment),
            lineSpacing: sharedRenderPlan.lineSpacing,
            maxTextWidth: CGFloat(width) * 0.92,
            textColor: color(from: normalized.textColorHex, alpha: 1),
            borderColor: color(from: normalized.borderColorHex, alpha: 1),
            borderWidth: sharedRenderPlan.borderWidth,
            shadowColor: normalized.isShadowEnabled
                ? color(from: normalized.shadowColorHex, alpha: 0.78)
                : nil,
            shadowOffset: sharedRenderPlan.shadowOffset,
            verticalOffset: sharedRenderPlan.verticalOffset,
            bottomInset: sharedRenderPlan.bottomRasterMargin,
            backgroundColor: normalized.isBackgroundEnabled
                ? color(
                    from: normalized.backgroundColorHex,
                    alpha: CGFloat(normalized.backgroundOpacityPercent) / 100.0
                )
                : nil,
            backgroundCornerRadius: sharedRenderPlan.backgroundCornerRadius,
            backgroundMargin: sharedRenderPlan.backgroundMargin,
            backgroundExtraHeight: sharedRenderPlan.backgroundHeight,
            backgroundExtraWidth: sharedRenderPlan.backgroundExtraWidth,
            backgroundFitFraction: normalized.backgroundWidthMode == .fit
                ? normalized.backgroundFitFraction
                : nil,
            iconAlignmentMode: normalized.iconAlignmentMode,
            avatarSize: sharedRenderPlan.avatarSize,
            renderWidth: CGFloat(width),
            renderHeight: CGFloat(height),
            metricsContainerWidth: metricsContainerWidth,
            metricsContainerHeight: metricsContainerHeight,
            metricsReferenceWidth: metricsReferenceWidth,
            renderResources: renderResources
        )
    }

    /// Resolves the styled prefix span for one rendered line.
    ///
    /// Returns `nil` only when the line has no prefix or resolved prefix style.
    private nonisolated static func prefixSpanPlan(
        for line: SubtitleVideoExportRenderedLine,
        style: RenderStyle
    ) -> PrefixSpanPlan? {
        guard
            let prefixText = line.prefixText,
            !prefixText.isEmpty,
            let prefixStyle = line.prefixStyle
        else {
            return nil
        }
        let prefixLength = (prefixText as NSString).length
        guard prefixLength > 0, (line.text as NSString).length >= prefixLength else {
            return nil
        }
        let font: CTFont?
        if prefixStyle.appliesResolvedFont {
            let size = SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: prefixStyle.fontSize,
                containerWidth: style.metricsContainerWidth,
                containerHeight: style.metricsContainerHeight,
                referenceWidth: style.metricsReferenceWidth
            )
            font = makeFont(
                family: prefixStyle.fontFamily,
                size: size,
                isBold: prefixStyle.isBold,
                fileURL: style.renderResources?.fontURL(for: prefixStyle.fontFamily)
            )
        } else {
            font = nil
        }
        let baselineOffset: CGFloat
        if let font {
            let bodyCenter = (CTFontGetAscent(style.font) - CTFontGetDescent(style.font)) / 2
            let prefixCenter = (CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
            baselineOffset = SubtitleOverlayPresentationMetrics.roundedPixel(
                bodyCenter - prefixCenter
            )
        } else {
            baselineOffset = 0
        }

        let boxColor = prefixStyle.isBackgroundEnabled
            ? color(
                from: prefixStyle.backgroundColorHex,
                alpha: CGFloat(prefixStyle.backgroundOpacityPercent) / 100.0
            )
            : nil
        let scaledMargin = SubtitleOverlayPresentationMetrics.backgroundMargin(
            baseMargin: prefixStyle.backgroundMargin,
            containerWidth: style.metricsContainerWidth,
            containerHeight: style.metricsContainerHeight,
            referenceWidth: style.metricsReferenceWidth
        )
        let separatorFont = boxColor == nil ? (font ?? style.font) : style.font
        var spaceCharacter: UniChar = 32
        var spaceGlyph: CGGlyph = 0
        CTFontGetGlyphsForCharacters(separatorFont, &spaceCharacter, &spaceGlyph, 1)
        var spaceAdvance = CGSize.zero
        CTFontGetAdvancesForGlyphs(separatorFont, .horizontal, &spaceGlyph, &spaceAdvance, 1)
        let inlineSpacing = SubtitleOverlayPresentationMetrics.roundedPixel(
            8 * SubtitleOverlayPresentationMetrics.presentationScale(
                containerWidth: style.metricsContainerWidth,
                containerHeight: style.metricsContainerHeight,
                referenceWidth: style.metricsReferenceWidth
            )
        )
        let currentGap = inlineSpacing + (boxColor == nil ? spaceAdvance.width : 0)
        let targetGap = SubtitleOverlayPresentationMetrics.roundedPixel(
            currentGap * SubtitlePrefixStylePresentation.gapScale(
                adjustmentPercent: prefixStyle.spacingAdjustmentPercent
            )
        )
        return PrefixSpanPlan(
            range: NSRange(location: 0, length: prefixLength),
            font: font,
            baselineOffset: baselineOffset,
            textColor: color(from: prefixStyle.textColorHex, alpha: 1),
            boxColor: boxColor,
            boxPaddingX: boxColor == nil
                ? 0
                : SubtitleOverlayPresentationMetrics.roundedPixel(scaledMargin * 0.42),
            boxPaddingY: boxColor == nil
                ? 0
                : SubtitleOverlayPresentationMetrics.roundedPixel(scaledMargin * 0.2),
            boxCornerRadius: boxColor == nil
                ? 0
                : SubtitleOverlayPresentationMetrics.roundedPixel(
                    SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                        baseCornerRadius: prefixStyle.backgroundCornerRadius,
                        containerWidth: style.metricsContainerWidth,
                        containerHeight: style.metricsContainerHeight,
                        referenceWidth: style.metricsReferenceWidth
                    ) * 0.6
                ),
            separatorFont: separatorFont,
            separatorKern: SubtitleOverlayPresentationMetrics.roundedPixel(
                targetGap - spaceAdvance.width
            )
        )
    }

    /// Applies a prefix span to one CoreText pass.
    ///
    /// `appliesTextColor` is false for the stroke/shadow passes, whose colors are
    /// owned by the caption's border and shadow.
    private nonisolated static func attributedLineString(
        text: String,
        attributes: [NSAttributedString.Key: Any],
        prefixSpan: PrefixSpanPlan?,
        appliesTextColor: Bool
    ) -> NSAttributedString {
        guard let prefixSpan else {
            return NSAttributedString(string: text, attributes: attributes)
        }
        let string = NSMutableAttributedString(string: text, attributes: attributes)
        if let font = prefixSpan.font {
            string.addAttribute(
                NSAttributedString.Key(kCTFontAttributeName as String),
                value: font,
                range: prefixSpan.range
            )
        }
        if prefixSpan.baselineOffset != 0 {
            string.addAttribute(
                NSAttributedString.Key(kCTBaselineOffsetAttributeName as String),
                value: prefixSpan.baselineOffset,
                range: prefixSpan.range
            )
        }
        if appliesTextColor, let textColor = prefixSpan.textColor {
            string.addAttribute(
                NSAttributedString.Key(kCTForegroundColorAttributeName as String),
                value: textColor,
                range: prefixSpan.range
            )
        }
        // The background box needs room on both sides. Widening the advance of
        // the prefix's last glyph reserves it inside the same measured line, so
        // the body text never lands under the box.
        if prefixSpan.boxColor != nil, prefixSpan.range.length > 0 {
            string.addAttribute(
                NSAttributedString.Key(kCTKernAttributeName as String),
                value: prefixSpan.boxPaddingX * 2,
                range: NSRange(
                    location: prefixSpan.range.length - 1,
                    length: 1
                )
            )
        }
        let separatorLocation = prefixSpan.range.location + prefixSpan.range.length
        if separatorLocation < string.length {
            string.addAttribute(
                NSAttributedString.Key(kCTFontAttributeName as String),
                value: prefixSpan.separatorFont,
                range: NSRange(location: separatorLocation, length: 1)
            )
        }
        if prefixSpan.separatorKern != 0, separatorLocation < string.length {
            string.addAttribute(
                NSAttributedString.Key(kCTKernAttributeName as String),
                value: prefixSpan.separatorKern,
                range: NSRange(location: separatorLocation, length: 1)
            )
        }
        return string
    }

    /// EMPHDS1213: bold, italic, underline and colour on the emphasised words
    /// of one line, applied to every pass (fill, stroke, shadow) so outline
    /// and shadow follow the emphasised glyphs. The shadow pass keeps its own
    /// colour. A font without an italic face is slanted instead; bold takes
    /// the next heavier face, or is thickened by `syntheticBoldOverlay` when
    /// the family has none (Apple SD Gothic Neo Bold, the default, on iOS).
    nonisolated static func emphasized(
        _ string: NSAttributedString,
        line: SubtitleVideoExportRenderedLine,
        appliesTextColor: Bool
    ) -> NSAttributedString {
        guard !line.emphasis.isEmpty else { return string }
        let result = NSMutableAttributedString(attributedString: string)
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        var stylesByRange: [NSRange: (styles: Set<SubtitleEmphasisStyle>, colorHex: String?)] = [:]
        for span in line.emphasis {
            guard let range = span.range(inLine: line.text) else { continue }
            let nsRange = NSRange(range, in: line.text)
            guard nsRange.location != NSNotFound,
                  NSMaxRange(nsRange) <= result.length else { continue }
            var entry = stylesByRange[nsRange] ?? ([], nil)
            entry.styles.insert(span.style)
            if span.style == .color { entry.colorHex = span.colorHex }
            stylesByRange[nsRange] = entry
        }
        for (range, entry) in stylesByRange {
            if entry.styles.contains(.bold) || entry.styles.contains(.italic) {
                result.enumerateAttribute(fontKey, in: range) { value, subrange, _ in
                    guard let value, CFGetTypeID(value as CFTypeRef) == CTFontGetTypeID() else { return }
                    let font = value as! CTFont
                    let bold = entry.styles.contains(.bold)
                    let styled = emphasizedFont(font, bold: bold, italic: entry.styles.contains(.italic))
                    result.addAttribute(fontKey, value: styled, range: subrange)
                    if bold, weight(of: styled) <= weight(of: font) + 0.01 {
                        result.addAttribute(syntheticBoldKey, value: true, range: subrange)
                    }
                }
            }
            if entry.styles.contains(.underline) {
                result.addAttribute(
                    NSAttributedString.Key(kCTUnderlineStyleAttributeName as String),
                    value: NSNumber(value: CTUnderlineStyle.single.rawValue),
                    range: range
                )
            }
            if appliesTextColor, let hex = entry.colorHex {
                result.addAttribute(
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String),
                    value: color(from: hex, alpha: 1),
                    range: range
                )
            }
        }
        return result
    }

    nonisolated static let syntheticBoldKey = NSAttributedString.Key("TaptionSyntheticBold")

    /// The same line with every glyph clear except the bold-emphasised words
    /// that found no heavier face; those are outlined in their own colour,
    /// which thickens them when drawn over the normal pass. The layout is the
    /// line's own, so the glyphs land exactly on top.
    nonisolated static func syntheticBoldOverlay(_ string: NSAttributedString) -> NSAttributedString? {
        var marked: [NSRange] = []
        string.enumerateAttribute(syntheticBoldKey, in: NSRange(location: 0, length: string.length)) { value, range, _ in
            if (value as? Bool) == true { marked.append(range) }
        }
        guard !marked.isEmpty else { return nil }
        let whole = NSRange(location: 0, length: string.length)
        let foregroundKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let strokeColorKey = NSAttributedString.Key(kCTStrokeColorAttributeName as String)
        let strokeWidthKey = NSAttributedString.Key(kCTStrokeWidthAttributeName as String)
        let overlay = NSMutableAttributedString(attributedString: string)
        overlay.removeAttribute(strokeColorKey, range: whole)
        overlay.removeAttribute(strokeWidthKey, range: whole)
        overlay.removeAttribute(NSAttributedString.Key(kCTUnderlineStyleAttributeName as String), range: whole)
        overlay.addAttribute(foregroundKey, value: CGColor(gray: 0, alpha: 0), range: whole)
        for range in marked {
            string.enumerateAttribute(foregroundKey, in: range) { value, subrange, _ in
                guard let value, CFGetTypeID(value as CFTypeRef) == CGColor.typeID else { return }
                let color = value as! CGColor
                overlay.addAttribute(foregroundKey, value: color, range: subrange)
                overlay.addAttribute(strokeColorKey, value: color, range: subrange)
                overlay.addAttribute(strokeWidthKey, value: -4.0, range: subrange)
            }
        }
        return overlay
    }

    nonisolated static func emphasizedFont(_ font: CTFont, bold: Bool, italic: Bool) -> CTFont {
        let size = CTFontGetSize(font)
        // The default caption is already bold: bold emphasis then steps to a
        // heavier face of the same family, or it would not show at all.
        if bold, CTFontGetSymbolicTraits(font).contains(.traitBold) {
            let heavier = heavierFont(font) ?? font
            return italic ? emphasizedFont(heavier, bold: false, italic: true) : heavier
        }
        var wanted: CTFontSymbolicTraits = []
        if bold { wanted.insert(.traitBold) }
        if italic { wanted.insert(.traitItalic) }
        if let exact = CTFontCreateCopyWithSymbolicTraits(font, size, nil, wanted, wanted) {
            return exact
        }
        var base = font
        if bold, let bolded = CTFontCreateCopyWithSymbolicTraits(font, size, nil, .traitBold, .traitBold) {
            base = bolded
        }
        guard italic else { return base }
        var slant = CGAffineTransform(a: 1, b: 0, c: 0.21, d: 1, tx: 0, ty: 0)
        return CTFontCreateCopyWithAttributes(base, size, &slant, nil)
    }

    private nonisolated static func weight(of font: CTFont) -> CGFloat {
        let traits = CTFontCopyTraits(font) as NSDictionary
        return (traits[kCTFontWeightTrait] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    }

    /// The next heavier face of `font`'s family, or nil when it has none.
    nonisolated static func heavierFont(_ font: CTFont) -> CTFont? {
        let family = CTFontCopyFamilyName(font) as String
        let current = weight(of: font)
        let size = CTFontGetSize(font)
        for target in [0.56, 0.62] where CGFloat(target) > current {
            let descriptor = CTFontDescriptorCreateWithAttributes([
                kCTFontFamilyNameAttribute: family,
                kCTFontTraitsAttribute: [kCTFontWeightTrait: target]
            ] as CFDictionary)
            let candidate = CTFontCreateWithFontDescriptor(descriptor, size, nil)
            if CTFontCopyFamilyName(candidate) as String == family, weight(of: candidate) > current + 0.01 {
                return candidate
            }
        }
        return nil
    }

    /// The rounded box behind a styled prefix span, in render coordinates.
    private nonisolated static func prefixBoxRect(
        prefixSpan: PrefixSpanPlan,
        prefixText: String,
        attributes: [NSAttributedString.Key: Any],
        textRect: CGRect
    ) -> CGRect? {
        guard prefixSpan.boxColor != nil else { return nil }
        let measured = attributedSize(
            attributedLineString(
                text: prefixText,
                attributes: attributes,
                prefixSpan: PrefixSpanPlan(
                    range: NSRange(location: 0, length: (prefixText as NSString).length),
                    font: prefixSpan.font,
                    baselineOffset: prefixSpan.baselineOffset,
                    textColor: prefixSpan.textColor,
                    boxColor: nil,
                    boxPaddingX: 0,
                    boxPaddingY: 0,
                    boxCornerRadius: 0,
                    separatorFont: prefixSpan.separatorFont,
                    separatorKern: 0
                ),
                appliesTextColor: true
            ),
            maxWidth: max(24, textRect.width)
        )
        guard measured.width > 0 else { return nil }
        return CGRect(
            x: textRect.minX - prefixSpan.boxPaddingX,
            y: textRect.minY - prefixSpan.boxPaddingY,
            width: measured.width + prefixSpan.boxPaddingX * 2,
            height: textRect.height + prefixSpan.boxPaddingY * 2
        ).integral
    }

    private nonisolated static func drawPrefixBox(
        _ rect: CGRect,
        prefixSpan: PrefixSpanPlan,
        style: RenderStyle,
        context: CGContext
    ) {
        guard
            let boxColor = prefixSpan.boxColor,
            let visibleRect = visibleRenderRect(rect, style: style)
        else {
            return
        }
        context.saveGState()
        context.setFillColor(boxColor)
        context.addPath(
            CGPath(
                roundedRect: visibleRect,
                cornerWidth: prefixSpan.boxCornerRadius,
                cornerHeight: prefixSpan.boxCornerRadius,
                transform: nil
            )
        )
        context.fillPath()
        context.restoreGState()
    }

    private nonisolated static func makeFrameImage(
        cue: SubtitleVideoExportRenderedCue,
        width: Int,
        height: Int,
        style: RenderStyle,
        avatarCache: ExportAvatarImageCache? = nil,
        avatarRegionCollector: ((Int, CGRect) -> Void)? = nil
    ) throws -> CGImage {
        guard let context = SubtitleVideoExportRenderBuffers.bitmapContext(width: width, height: height) else {
            throw SubtitleVideoExportRenderError.pixelBufferCreationFailed()
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        try drawFrame(cue: cue, context: context, width: width, height: height, style: style,
            avatarCache: avatarCache, avatarRegionCollector: avatarRegionCollector)
        guard let image = context.makeImage() else { throw SubtitleVideoExportRenderError.pixelBufferCreationFailed() }
        return image
    }

    /// ARTWRP1209: maps wrapped art rows back to rendered lines. Only the first
    /// row of each source line keeps its avatar and speaker prefix; continuation
    /// rows carry the text and colors alone, so one line never draws its avatar
    /// or prefix span twice.
    nonisolated static func artRenderedLines(
        rows: [FeaturePhoneArtFont.Row],
        sourceLines: [SubtitleVideoExportRenderedLine]
    ) -> [SubtitleVideoExportRenderedLine] {
        var seenSourceLines = Set<Int>()
        return rows.enumerated().map { row, piece -> SubtitleVideoExportRenderedLine in
            let source = sourceLines[piece.sourceLine]
            let isFirstRow = seenSourceLines.insert(piece.sourceLine).inserted
            return SubtitleVideoExportRenderedLine(
                lineIndex: row,
                text: piece.text,
                avatarToken: isFirstRow ? source.avatarToken : nil,
                avatarCropMode: isFirstRow ? source.avatarCropMode : nil,
                avatarShowsBorder: isFirstRow ? source.avatarShowsBorder : false,
                avatarBackgroundColorHex: isFirstRow ? source.avatarBackgroundColorHex : nil,
                avatarBorderStyle: isFirstRow ? source.avatarBorderStyle : .default,
                avatarBorderColorHex: isFirstRow ? source.avatarBorderColorHex : nil,
                speakerColorHex: source.speakerColorHex,
                textColorHex: source.textColorHex,
                prefixText: isFirstRow ? source.prefixText : nil,
                prefixStyle: isFirstRow ? source.prefixStyle : nil
            )
        }
    }

    private nonisolated static func drawFrame(cue: SubtitleVideoExportRenderedCue, context: CGContext,
        width: Int, height: Int, style: RenderStyle, avatarCache: ExportAvatarImageCache? = nil,
        avatarRegionCollector: ((Int, CGRect) -> Void)? = nil) throws {
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        let canonicalPlan = style.canonicalPlan

        // ARTWRP1209: an art caption's ordinary lines wrap into more rows.
        let artLayout = cue.isPreformattedArt && !cue.lines.isEmpty
            ? FeaturePhoneArtFont.fittedLayout(
                lines: cue.lines.map(\.text),
                artLineIndices: FeaturePhoneArtPolicy.artLineIndices(in: cue.lines.map(\.text)),
                baseSize: CTFontGetSize(style.font),
                maxWidth: style.maxTextWidth,
                maxHeight: style.renderHeight * 0.8,
                lineSpacing: max(0, canonicalPlan.lineSpacing)
            )
            : nil
        let font = artLayout?.font ?? style.font
        let frameLines = artLayout.map { artRenderedLines(rows: $0.rows, sourceLines: cue.lines) } ?? cue.lines
        // An art's rows share one left edge; the block follows the alignment.
        let rowAlignment: CTTextAlignment = cue.isPreformattedArt ? .left : style.alignment
        let paragraphStyle = paragraphStyle(
            alignment: rowAlignment,
            lineSpacing: style.lineSpacing
        )
        let fillAttributes = baseAttributes(
            font: font,
            textColor: style.textColor,
            paragraphStyle: paragraphStyle,
            strokeColor: nil,
            strokeWidth: 0
        )
        let strokeAttributes = baseAttributes(
            font: font,
            textColor: style.textColor,
            paragraphStyle: paragraphStyle,
            strokeColor: style.borderWidth > 0 ? style.borderColor : nil,
            strokeWidth: style.borderWidth > 0 ? -style.borderWidth : 0
        )
        let shadowAttributes = style.shadowColor.map {
            baseAttributes(
                font: font,
                textColor: $0,
                paragraphStyle: paragraphStyle,
                strokeColor: nil,
                strokeWidth: 0
            )
        }

        if !frameLines.isEmpty {
            try drawFrameLines(
                lines: frameLines,
                context: context,
                style: style,
                fillAttributes: fillAttributes,
                strokeAttributes: strokeAttributes,
                shadowAttributes: shadowAttributes,
                rowAlignment: rowAlignment,
                avatarCache: avatarCache,
                avatarRegionCollector: avatarRegionCollector
            )
            return
        }

        let cueFillAttributes = attributes(
            fillAttributes,
            replacingTextColorWith: cue.textColorHex
        )
        let cueStrokeAttributes = attributes(
            strokeAttributes,
            replacingTextColorWith: cue.textColorHex
        )
        let fillString = NSAttributedString(string: cue.text, attributes: cueFillAttributes)
        let fitBackgroundWidth = resolvedFitBackgroundWidth(for: style)
        let marginX = canonicalPlan.backgroundMargin
        let avatarImage = exportAvatarImage(
            for: cue.avatarToken,
            cache: avatarCache,
            renderResources: style.renderResources
        )
        let avatarSize = resolvedAvatarSize(hasAvatar: avatarImage != nil, style: style)
        let avatarGap = avatarImage == nil
            ? 0
            : SubtitleOverlayPresentationMetrics.roundedPixel(avatarSize * 0.22)
        let avatarBlockWidth = avatarImage == nil ? 0 : avatarSize + avatarGap
        let textMeasurementWidth = max(24, style.maxTextWidth - avatarBlockWidth)
        let textSize = attributedSize(fillString, maxWidth: textMeasurementWidth)
        let textWidth = fitBackgroundWidth == nil
            ? min(textMeasurementWidth, textSize.width)
            : min(textMeasurementWidth, textSize.width)
        let contentWidth = min(style.maxTextWidth, avatarBlockWidth + textWidth)
        let baselineFromTop = firstTextBaselineFromTop(fillString, in: textSize)
        let baselineMetrics = SubtitleVideoExportBaselineRowMetrics.resolve(
            textHeight: textSize.height,
            firstBaselineFromTop: baselineFromTop,
            avatarSize: avatarImage == nil ? 0 : avatarSize
        )
        let contentHeight = baselineMetrics.rowHeight
        let x: CGFloat
        if fitBackgroundWidth != nil {
            x = (style.renderWidth - contentWidth) / 2
        } else {
            switch style.alignment {
            case .left:
                x = SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: style.renderWidth,
                    containerHeight: style.renderHeight
                )
            case .right:
                x = style.renderWidth - contentWidth - SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: style.renderWidth,
                    containerHeight: style.renderHeight
                )
            default:
                x = (style.renderWidth - contentWidth) / 2
            }
        }
        let resolvedBackgroundMargin = style.backgroundColor == nil
            ? 0
            : canonicalPlan.backgroundMargin + canonicalPlan.backgroundHeight
        let y = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: style.renderHeight,
            textHeight: contentHeight,
            backgroundMargin: resolvedBackgroundMargin,
            verticalOffset: style.verticalOffset + style.bottomInset
        )
        let contentX = max(0, x)

        let textRect = CGRect(
            x: contentX + avatarBlockWidth,
            y: y + baselineMetrics.textTopOffset,
            width: textWidth,
            height: textSize.height
        ).integral
        let avatarRect = CGRect(
            x: contentX,
            y: y + baselineMetrics.avatarTopOffset,
            width: avatarSize,
            height: avatarSize
        ).integral
        let contentRect = CGRect(
            x: contentX,
            y: y,
            width: contentWidth,
            height: contentHeight
        ).integral

        if let backgroundColor = style.backgroundColor {
            let marginY = max(4, SubtitleOverlayPresentationMetrics.roundedPixel(canonicalPlan.backgroundMargin / 2))
            let extraInsetY = canonicalPlan.backgroundHeight / 2
            let rawBackgroundRect: CGRect
            if let fitBackgroundWidth {
                rawBackgroundRect = CGRect(
                    x: max(0, (style.renderWidth - fitBackgroundWidth) / 2),
                    y: y - marginY - extraInsetY,
                    width: min(style.renderWidth, fitBackgroundWidth),
                    height: textRect.height + marginY * 2 + canonicalPlan.backgroundHeight
                )
            } else {
                let extraInsetX = canonicalPlan.backgroundExtraWidth / 2
                let backgroundMinX = max(0, contentRect.minX - marginX - extraInsetX)
                let backgroundMaxX = min(style.renderWidth, contentRect.maxX + marginX + extraInsetX)
                rawBackgroundRect = CGRect(
                    x: backgroundMinX,
                    y: y - marginY - extraInsetY,
                    width: max(0, backgroundMaxX - backgroundMinX),
                    height: contentRect.height + marginY * 2 + canonicalPlan.backgroundHeight
                )
            }
            if let backgroundRect = visibleRenderRect(rawBackgroundRect, style: style) {
                context.saveGState()
                context.setFillColor(backgroundColor)
                let path = CGPath(
                    roundedRect: backgroundRect,
                    cornerWidth: canonicalPlan.backgroundCornerRadius,
                    cornerHeight: canonicalPlan.backgroundCornerRadius,
                    transform: nil
                )
                context.addPath(path)
                context.fillPath()
                context.restoreGState()
            }
        }

        if let avatarImage {
            avatarRegionCollector?(0, avatarRect)
            drawAvatarImage(
                avatarImage,
                in: avatarRect,
                cropMode: cue.avatarCropMode ?? .circle,
                borderStyle: cue.avatarShowsBorder ? cue.avatarBorderStyle : .none,
                backgroundColor: avatarBackgroundColor(cue.avatarBackgroundColorHex),
                borderColor: color(
                    from: cue.avatarBorderColorHex ?? cue.speakerColorHex ?? "#FFFFFF",
                    alpha: 1
                ),
                squareCornerRadius: style.canonicalPlan.backgroundCornerRadius,
                context: context
            )
        }

        if let shadowAttributes {
            context.saveGState()
            context.translateBy(x: style.shadowOffset.width, y: style.shadowOffset.height)
            drawAttributedString(
                NSAttributedString(string: cue.text, attributes: shadowAttributes),
                in: textRect,
                context: context
            )
            context.restoreGState()
        }

        drawAttributedString(
            NSAttributedString(string: cue.text, attributes: cueStrokeAttributes),
            in: textRect,
            context: context
        )


    }

    private nonisolated static func drawFrameLines(
        lines: [SubtitleVideoExportRenderedLine],
        context: CGContext,
        style: RenderStyle,
        fillAttributes: [NSAttributedString.Key: Any],
        strokeAttributes: [NSAttributedString.Key: Any],
        shadowAttributes: [NSAttributedString.Key: Any]?,
        rowAlignment: CTTextAlignment,
        avatarCache: ExportAvatarImageCache? = nil,
        avatarRegionCollector: ((Int, CGRect) -> Void)? = nil
    ) throws {
        let layouts = lines
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { line -> RenderedLineLayout in
                let avatarImage = exportAvatarImage(
                    for: line.avatarToken,
                    cache: avatarCache,
                    renderResources: style.renderResources
                )
                let avatarSize = resolvedAvatarSize(hasAvatar: avatarImage != nil, style: style)
                let avatarGap = avatarImage == nil
                    ? 0
                    : SubtitleOverlayPresentationMetrics.roundedPixel(avatarSize * 0.22)
                let textMeasurementWidth = max(24, style.maxTextWidth - (avatarSize + avatarGap))
                let prefixSpan = prefixSpanPlan(for: line, style: style)
                let lineFillAttributes = attributes(
                    fillAttributes,
                    replacingTextColorWith: line.textColorHex
                )
                let lineStrokeAttributes = attributes(
                    strokeAttributes,
                    replacingTextColorWith: line.textColorHex
                )
                let fillString = emphasized(
                    attributedLineString(
                        text: line.text,
                        attributes: lineFillAttributes,
                        prefixSpan: prefixSpan,
                        appliesTextColor: true
                    ),
                    line: line,
                    appliesTextColor: true
                )
                let textSize = attributedSize(fillString, maxWidth: textMeasurementWidth)
                let baselineFromTop = firstTextBaselineFromTop(fillString, in: textSize)
                let baselineMetrics = SubtitleVideoExportBaselineRowMetrics.resolve(
                    textHeight: textSize.height,
                    firstBaselineFromTop: baselineFromTop,
                    avatarSize: avatarImage == nil ? 0 : avatarSize
                )
                var layout = RenderedLineLayout(
                    line: line,
                    strokeString: emphasized(
                        attributedLineString(
                            text: line.text,
                            attributes: lineStrokeAttributes,
                            prefixSpan: prefixSpan,
                            appliesTextColor: true
                        ),
                        line: line,
                        appliesTextColor: true
                    ),
                    shadowString: shadowAttributes.map {
                        emphasized(
                            attributedLineString(
                                text: line.text,
                                attributes: $0,
                                prefixSpan: prefixSpan,
                                appliesTextColor: false
                            ),
                            line: line,
                            appliesTextColor: false
                        )
                    },
                    textSize: textSize,
                    textTopOffset: baselineMetrics.textTopOffset,
                    avatarTopOffset: baselineMetrics.avatarTopOffset,
                    resolvedRowHeight: baselineMetrics.rowHeight,
                    avatarImage: avatarImage,
                    avatarSize: avatarSize,
                    avatarGap: avatarGap,
                    prefixSpan: prefixSpan,
                    prefixBoxAttributes: prefixSpan == nil ? nil : lineFillAttributes
                )
                layout.syntheticBoldString = syntheticBoldOverlay(layout.strokeString)
                return layout
            }
        guard !layouts.isEmpty else { return }

        let fitBackgroundWidth = resolvedFitBackgroundWidth(for: style)
        let canonicalPlan = style.canonicalPlan
        let contentWidth = min(style.maxTextWidth, layouts.map(\.rowWidth).max() ?? 24)
        let lineSpacing = max(0, canonicalPlan.lineSpacing)
        let contentHeight = layouts.reduce(CGFloat(0)) { partial, layout in
            partial + layout.rowHeight
        } + lineSpacing * CGFloat(max(0, layouts.count - 1))
        let x = resolvedContentX(contentWidth: contentWidth, fitBackgroundWidth: fitBackgroundWidth, style: style)
        let resolvedBackgroundMargin = style.backgroundColor == nil
            ? 0
            : canonicalPlan.backgroundMargin + canonicalPlan.backgroundHeight
        let y = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: style.renderHeight,
            textHeight: contentHeight,
            backgroundMargin: resolvedBackgroundMargin,
            verticalOffset: style.verticalOffset + style.bottomInset
        )
        let contentX = max(0, x)

        if let backgroundColor = style.backgroundColor {
            let marginY = max(4, SubtitleOverlayPresentationMetrics.roundedPixel(canonicalPlan.backgroundMargin / 2))
            let extraInsetY = canonicalPlan.backgroundHeight / 2
            let rawBackgroundRect: CGRect
            if let fitBackgroundWidth {
                rawBackgroundRect = CGRect(
                    x: max(0, (style.renderWidth - fitBackgroundWidth) / 2),
                    y: y - marginY - extraInsetY,
                    width: min(style.renderWidth, fitBackgroundWidth),
                    height: contentHeight + marginY * 2 + canonicalPlan.backgroundHeight
                )
            } else {
                let extraInsetX = canonicalPlan.backgroundExtraWidth / 2
                let backgroundMinX = max(0, contentX - canonicalPlan.backgroundMargin - extraInsetX)
                let backgroundMaxX = min(style.renderWidth, contentX + contentWidth + canonicalPlan.backgroundMargin + extraInsetX)
                rawBackgroundRect = CGRect(
                    x: backgroundMinX,
                    y: y - marginY - extraInsetY,
                    width: max(0, backgroundMaxX - backgroundMinX),
                    height: contentHeight + marginY * 2 + canonicalPlan.backgroundHeight
                )
            }
            if let backgroundRect = visibleRenderRect(rawBackgroundRect, style: style) {
                context.saveGState()
                context.setFillColor(backgroundColor)
                let path = CGPath(
                    roundedRect: backgroundRect,
                    cornerWidth: canonicalPlan.backgroundCornerRadius,
                    cornerHeight: canonicalPlan.backgroundCornerRadius,
                    transform: nil
                )
                context.addPath(path)
                context.fillPath()
                context.restoreGState()
            }
        }

        var currentY = y
        for layout in layouts {
            let rowX: CGFloat
            if style.iconAlignmentMode == .longestLine, layout.avatarImage != nil {
                rowX = contentX
            } else {
                rowX = contentX + alignedOffset(
                    containerWidth: contentWidth,
                    contentWidth: layout.rowWidth,
                    alignment: rowAlignment
                )
            }
            let rowY = currentY
            let avatarRect = CGRect(
                x: rowX,
                y: rowY + layout.avatarTopOffset,
                width: layout.avatarSize,
                height: layout.avatarSize
            ).integral
            let textRect = CGRect(
                x: rowX + layout.avatarBlockWidth,
                y: rowY + layout.textTopOffset,
                width: layout.textSize.width,
                height: layout.textSize.height
            ).integral

            if let avatarImage = layout.avatarImage {
                avatarRegionCollector?(layout.line.lineIndex, avatarRect)
                drawAvatarImage(
                    avatarImage,
                    in: avatarRect,
                    cropMode: layout.line.avatarCropMode ?? .circle,
                    borderStyle: layout.line.avatarShowsBorder
                        ? layout.line.avatarBorderStyle
                        : .none,
                    backgroundColor: avatarBackgroundColor(layout.line.avatarBackgroundColorHex),
                    borderColor: color(
                        from: layout.line.avatarBorderColorHex
                            ?? layout.line.speakerColorHex
                            ?? "#FFFFFF",
                        alpha: 1
                    ),
                    squareCornerRadius: style.canonicalPlan.backgroundCornerRadius,
                    context: context
                )
            }

            // Behind the glyphs, so the styled prefix reads as a chip.
            if let prefixSpan = layout.prefixSpan,
               let prefixText = layout.line.prefixText,
               let prefixBoxAttributes = layout.prefixBoxAttributes,
               let boxRect = prefixBoxRect(
                   prefixSpan: prefixSpan,
                   prefixText: prefixText,
                   attributes: prefixBoxAttributes,
                   textRect: textRect
               ) {
                drawPrefixBox(boxRect, prefixSpan: prefixSpan, style: style, context: context)
            }

            if let shadowString = layout.shadowString {
                context.saveGState()
                context.translateBy(x: style.shadowOffset.width, y: style.shadowOffset.height)
                drawAttributedString(shadowString, in: textRect, context: context)
                context.restoreGState()
            }

            drawAttributedString(layout.strokeString, in: textRect, context: context)
            if let syntheticBoldString = layout.syntheticBoldString {
                drawAttributedString(syntheticBoldString, in: textRect, context: context)
            }
            currentY += layout.rowHeight + lineSpacing
        }


    }

    /// Keeps drawing geometry free to move outside the video while clipping
    /// only the pixels that actually intersect the current raster strip.
    private nonisolated static func visibleRenderRect(
        _ rect: CGRect,
        style: RenderStyle
    ) -> CGRect? {
        let renderBounds = CGRect(
            x: 0,
            y: 0,
            width: style.renderWidth,
            height: style.renderHeight
        )
        let visibleRect = rect.intersection(renderBounds)
        guard !visibleRect.isNull, !visibleRect.isEmpty else { return nil }
        return visibleRect.integral
    }

    private nonisolated static func exportAvatarImage(
        for token: String?,
        cache: ExportAvatarImageCache? = nil,
        renderResources: SubtitleVideoExportRenderResources? = nil
    ) -> CGImage? {
        guard let token else { return nil }
        guard let cache else {
            return decodeAvatarImage(for: token, renderResources: renderResources)
        }
        return cache.image(for: token, decode: {
            decodeAvatarImage(for: $0, renderResources: renderResources)
        })
    }

    private nonisolated static func decodeAvatarImage(
        for token: String,
        renderResources: SubtitleVideoExportRenderResources?
    ) -> CGImage? {
        if let renderResources {
            return renderResources.avatarImage(for: token)
        }
        return SpeakerAvatarCatalog.resolvedRasterCGImage(for: token)
    }

    private nonisolated static func drawAvatarImage(
        _ image: CGImage,
        in rect: CGRect,
        cropMode: SpeakerAvatarCropMode,
        borderStyle: SpeakerAvatarBorderStyle,
        backgroundColor: CGColor?,
        borderColor: CGColor,
        squareCornerRadius: CGFloat,
        context: CGContext
    ) {
        guard rect.width > 0, rect.height > 0 else { return }
        let normalizedBorderStyle = borderStyle.normalized
        let resolvedCornerRadius = backgroundColor == nil
            ? 0
            : min(
                min(rect.width / 2, rect.height / 2),
                max(0, squareCornerRadius)
            )
        let avatarPath: CGPath? = {
            switch cropMode {
            case .none:
                return nil
            case .circle:
                return CGPath(ellipseIn: rect, transform: nil)
            case .original:
                return CGPath(
                    roundedRect: rect,
                    cornerWidth: resolvedCornerRadius,
                    cornerHeight: resolvedCornerRadius,
                    transform: nil
                )
            }
        }()

        context.saveGState()
        if let avatarPath {
            context.addPath(avatarPath)
            context.clip()
        }
        if cropMode != .none, let backgroundColor, let avatarPath {
            context.setFillColor(backgroundColor)
            context.addPath(avatarPath)
            context.fillPath()
        }
        // `makeFrameImage` establishes top-left layout coordinates for the
        // whole subtitle raster. Core Graphics image pixels otherwise inherit
        // that vertical reflection even though CoreText is corrected locally,
        // which made only the speaker avatar appear upside down in the player
        // preview and export. Reflect inside the resolved avatar rect so its
        // position and clipping stay unchanged while its pixels are upright.
        switch cropMode {
        case .none:
            drawUprightAvatarPixels(
                image,
                in: aspectFitRect(for: image, in: rect),
                reflectedWithin: rect,
                context: context
            )
        case .circle:
            drawUprightAvatarPixels(
                image,
                in: aspectFillRect(for: image, in: rect),
                reflectedWithin: rect,
                context: context
            )
        case .original:
            drawUprightAvatarPixels(
                image,
                in: aspectFitRect(for: image, in: rect),
                reflectedWithin: rect,
                context: context
            )
        }
        context.restoreGState()

        guard cropMode != .none, normalizedBorderStyle.isVisible else { return }
        context.saveGState()
        context.setStrokeColor(borderColor)
        let lineWidth = max(
            1,
            rect.width * CGFloat(normalizedBorderStyle.width) / 44.0
        )
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        switch normalizedBorderStyle.lineStyle {
        case .none, .solid:
            context.setLineDash(phase: 0, lengths: [])
        case .dashed:
            context.setLineDash(
                phase: 0,
                lengths: [lineWidth * 3, lineWidth * 2]
            )
        case .dotted:
            context.setLineDash(
                phase: 0,
                lengths: [0, lineWidth * 2.2]
            )
        }
        let borderRect = rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
        switch cropMode {
        case .none:
            return
        case .circle:
            context.strokeEllipse(in: borderRect)
        case .original:
            let borderCornerRadius = max(0, resolvedCornerRadius - lineWidth / 2)
            context.addPath(
                CGPath(
                    roundedRect: borderRect,
                    cornerWidth: borderCornerRadius,
                    cornerHeight: borderCornerRadius,
                    transform: nil
                )
            )
            context.strokePath()
        }
        context.restoreGState()
    }

    private nonisolated static func attributes(
        _ base: [NSAttributedString.Key: Any],
        replacingTextColorWith hex: String
    ) -> [NSAttributedString.Key: Any] {
        var copy = base
        copy[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color(
            from: hex,
            alpha: 1
        )
        return copy
    }

    private nonisolated static func avatarBackgroundColor(_ hex: String?) -> CGColor? {
        guard var raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        return UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        ).cgColor
    }

    /// Reflects the top-left overlay context only inside the avatar rect. Kept
    /// as a narrow test seam so an asymmetric raster can prove that
    /// preview/export no longer turns the avatar upside down.
    static func drawUprightAvatarPixels(
        _ image: CGImage,
        in rect: CGRect,
        reflectedWithin avatarRect: CGRect,
        context: CGContext
    ) {
        context.saveGState()
        context.translateBy(x: 0, y: avatarRect.minY + avatarRect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: rect)
        context.restoreGState()
    }

    private nonisolated static func aspectFillRect(for image: CGImage, in bounds: CGRect) -> CGRect {
        let imageSize = CGSize(width: image.width, height: image.height)
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - drawSize.width / 2,
            y: bounds.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
    }

    private nonisolated static func aspectFitRect(for image: CGImage, in bounds: CGRect) -> CGRect {
        let imageSize = CGSize(width: image.width, height: image.height)
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - drawSize.width / 2,
            y: bounds.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
    }

    private nonisolated static func resolvedFitBackgroundWidth(for style: RenderStyle) -> CGFloat? {
        guard
            style.backgroundColor != nil,
            let fitFraction = style.backgroundFitFraction
        else {
            return nil
        }
        return max(24, min(style.renderWidth, style.renderWidth * fitFraction))
    }

    private nonisolated static func resolvedContentX(
        contentWidth: CGFloat,
        fitBackgroundWidth: CGFloat?,
        style: RenderStyle
    ) -> CGFloat {
        if fitBackgroundWidth != nil {
            return (style.renderWidth - contentWidth) / 2
        }
        switch style.alignment {
        case .left:
            return SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                containerWidth: style.renderWidth,
                containerHeight: style.renderHeight
            )
        case .right:
            return style.renderWidth - contentWidth - SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                containerWidth: style.renderWidth,
                containerHeight: style.renderHeight
            )
        default:
            return (style.renderWidth - contentWidth) / 2
        }
    }

    private nonisolated static func alignedOffset(
        containerWidth: CGFloat,
        contentWidth: CGFloat,
        alignment: CTTextAlignment
    ) -> CGFloat {
        let available = max(0, containerWidth - contentWidth)
        switch alignment {
        case .right:
            return available
        case .center:
            return available / 2
        default:
            return 0
        }
    }

    private nonisolated static func drawAttributedString(
        _ string: NSAttributedString,
        in rect: CGRect,
        context: CGContext
    ) {
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let path = CGPath(rect: rect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: string.length), path, nil)
        // The export canvas uses top-left layout coordinates, while CoreText
        // draws glyphs in a bottom-left text space. Reflect only inside the
        // resolved text rect: this makes glyphs upright without moving the
        // subtitle, background, avatar, or alpha raster to the opposite edge.
        context.saveGState()
        context.translateBy(x: 0, y: rect.minY + rect.maxY)
        context.scaleBy(x: 1, y: -1)
        CTFrameDraw(frame, context)
        context.restoreGState()
    }

    private nonisolated static func attributedSize(
        _ string: NSAttributedString,
        maxWidth: CGFloat
    ) -> CGSize {
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: string.length),
            nil,
            CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            nil
        )
        return CGSize(
            width: ceil(min(maxWidth, suggested.width)),
            height: ceil(suggested.height)
        )
    }

    /// Returns the first typographic baseline measured from the top of the
    /// rendered CoreText box. Avatar bottoms use this exact baseline in preview
    /// and export so Korean, Latin, and mixed-script captions stay aligned.
    private nonisolated static func firstTextBaselineFromTop(
        _ string: NSAttributedString,
        in textSize: CGSize
    ) -> CGFloat {
        guard string.length > 0, textSize.width > 0, textSize.height > 0 else {
            return textSize.height
        }

        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let path = CGPath(
            rect: CGRect(origin: .zero, size: textSize),
            transform: nil
        )
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: string.length),
            path,
            nil
        )
        let lines = CTFrameGetLines(frame)
        let lineCount = CFArrayGetCount(lines)
        guard lineCount > 0 else { return textSize.height }

        var origins = [CGPoint](repeating: .zero, count: lineCount)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        let baselineFromTop = textSize.height - origins[0].y
        return min(textSize.height, max(0, baselineFromTop))
    }

    /// The avatar is intentionally larger than the caption font and shares the
    /// text row's visual center. This matches the player reference where the
    /// avatar fills the requested outer circle instead of floating above the
    /// Korean text line on its typographic baseline.
    private nonisolated static func resolvedAvatarSize(
        hasAvatar: Bool,
        style: RenderStyle
    ) -> CGFloat {
        guard hasAvatar else { return 0 }
        return SubtitleOverlayPresentationMetrics.roundedPixel(
            min(style.canonicalPlan.avatarSize, style.renderHeight * 0.42),
            minimum: 1
        )
    }

    private nonisolated static func physicalLineCount(
        _ string: NSAttributedString,
        maxWidth: CGFloat
    ) -> Int {
        guard string.length > 0, maxWidth > 0 else { return 0 }
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let path = CGPath(
            rect: CGRect(
                x: 0,
                y: 0,
                width: maxWidth,
                height: CGFloat.greatestFiniteMagnitude.squareRoot()
            ),
            transform: nil
        )
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: string.length),
            path,
            nil
        )
        return CFArrayGetCount(CTFrameGetLines(frame))
    }

    private nonisolated static func paragraphStyle(
        alignment: CTTextAlignment,
        lineSpacing: CGFloat
    ) -> CTParagraphStyle {
        var alignmentValue = alignment
        var lineSpacingValue = lineSpacing
        return withUnsafePointer(to: &alignmentValue) { alignmentPointer in
            withUnsafePointer(to: &lineSpacingValue) { lineSpacingPointer in
                var settings = [
                    CTParagraphStyleSetting(
                        spec: .alignment,
                        valueSize: MemoryLayout<CTTextAlignment>.size,
                        value: alignmentPointer
                    ),
                    CTParagraphStyleSetting(
                        spec: .lineSpacingAdjustment,
                        valueSize: MemoryLayout<CGFloat>.size,
                        value: lineSpacingPointer
                    )
                ]
                return CTParagraphStyleCreate(&settings, settings.count)
            }
        }
    }

    private nonisolated static func baseAttributes(
        font: CTFont,
        textColor: CGColor,
        paragraphStyle: CTParagraphStyle,
        strokeColor: CGColor?,
        strokeWidth: CGFloat
    ) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): textColor,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraphStyle
        ]
        if let strokeColor, strokeWidth != 0 {
            attributes[NSAttributedString.Key(kCTStrokeColorAttributeName as String)] = strokeColor
            attributes[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = strokeWidth
        }
        return attributes
    }

    private nonisolated static func makeFont(
        family: String,
        size: CGFloat,
        isBold: Bool,
        fileURL: URL? = nil
    ) -> CTFont {
        if let fileURL,
           let provider = CGDataProvider(url: fileURL as CFURL),
           let graphicsFont = CGFont(provider) {
            let pinnedFont = CTFontCreateWithGraphicsFont(graphicsFont, size, nil, nil)
            guard isBold else { return pinnedFont }
            return CTFontCreateCopyWithSymbolicTraits(
                pinnedFont,
                size,
                nil,
                .boldTrait,
                .boldTrait
            ) ?? pinnedFont
        }
        if family == "System" {
            let type: CTFontUIFontType = isBold ? .emphasizedSystem : .system
            return CTFontCreateUIFontForLanguage(type, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        }
        let base = CTFontCreateWithName(
            SubtitleStyleFontCatalog.presentationFontName(
                for: family,
                isBold: isBold
            ) as CFString,
            size,
            nil
        )
        guard isBold else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, .boldTrait, .boldTrait) ?? base
    }

    private nonisolated static func textAlignment(for alignment: SubtitleStyleAlignment) -> CTTextAlignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .left
        case .right:
            return .right
        }
    }

    private nonisolated static func color(from hex: String, alpha: CGFloat) -> CGColor {
        let normalized = SubtitleStyleSettings.normalizedHex(hex, fallback: "#FFFFFF")
        let raw = normalized.dropFirst()
        let value = Int(raw, radix: 16) ?? 0xFFFFFF
        let red = CGFloat((value >> 16) & 0xFF) / 255.0
        let green = CGFloat((value >> 8) & 0xFF) / 255.0
        let blue = CGFloat(value & 0xFF) / 255.0
        return CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    private nonisolated static func clampedWidth(_ width: Int) -> Int {
        min(max(width, 320), 7680)
    }
}


/// DECVID1214: how the transparent subtitle video's sparse frame loop takes
/// the decoration into account.
nonisolated enum SubtitleVideoExportDecorSchedule {
    /// What a frame shows: the subtitle signature and the decoration key.
    static func contentSignature(cueSignature: String, decorKey: String) -> String {
        decorKey.isEmpty ? cueSignature : cueSignature + "\u{1F}decor:" + decorKey
    }

    /// The next frame to evaluate: the subtitle schedule's, or earlier when
    /// the decoration changes first.
    static func nextFrame(after frame: Int, subtitleNextFrame: Int, decorOverlay: DecorExportOverlay?) -> Int {
        guard let decorOverlay else { return subtitleNextFrame }
        return max(frame + 1, min(subtitleNextFrame, decorOverlay.nextChangeFrame(after: frame)))
    }
}
