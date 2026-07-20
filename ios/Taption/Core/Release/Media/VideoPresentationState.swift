import CoreGraphics
import Foundation

struct VideoInfoDetailRow: Equatable, Identifiable {
    let id: String
    let title: String
    let value: String
}

struct VideoInfoDetailSection: Equatable, Identifiable {
    let id: String
    let title: String
    let rows: [VideoInfoDetailRow]
}

nonisolated enum VideoCanvasResolutionPreset: String, CaseIterable, Codable, Equatable, Identifiable, Sendable {
    case source
    case sd480
    case hd720
    case fullHD1080
    case qhd1440
    case uhd4K
    case socialVertical1080x1920
    case square1080
    case ultrawide2560x1080
    case custom

    var id: String { rawValue }

    nonisolated static let menuPresets: [VideoCanvasResolutionPreset] = [
        .source,
        .sd480,
        .hd720,
        .fullHD1080,
        .qhd1440,
        .uhd4K,
        .custom
    ]

    @MainActor var title: String {
        switch self {
        case .source: return AppUIStrings.videoCanvasResolutionSourceTitle
        case .sd480: return "SD 480p"
        case .hd720: return "HD 720p"
        case .fullHD1080: return "Full HD 1080p"
        case .qhd1440: return "QHD 1440p"
        case .uhd4K: return "4K UHD"
        case .socialVertical1080x1920: return "Social 1080x1920"
        case .square1080: return "Square 1080x1080"
        case .ultrawide2560x1080: return "Ultrawide 2560x1080"
        case .custom: return AppUIStrings.videoCanvasCustomTitle
        }
    }

    nonisolated func size(sourceSize: CGSize, customWidth: Int, customHeight: Int) -> CGSize {
        switch self {
        case .source:
            return sourceSize
        case .sd480:
            return CGSize(width: 854, height: 480)
        case .hd720:
            return CGSize(width: 1280, height: 720)
        case .fullHD1080:
            return CGSize(width: 1920, height: 1080)
        case .qhd1440:
            return CGSize(width: 2560, height: 1440)
        case .uhd4K:
            return CGSize(width: 3840, height: 2160)
        case .socialVertical1080x1920:
            return CGSize(width: 1080, height: 1920)
        case .square1080:
            return CGSize(width: 1080, height: 1080)
        case .ultrawide2560x1080:
            return CGSize(width: 2560, height: 1080)
        case .custom:
            return CGSize(width: max(1, customWidth), height: max(1, customHeight))
        }
    }
}

nonisolated enum VideoCanvasAspectRatioPreset: String, CaseIterable, Codable, Equatable, Identifiable, Sendable {
    case source
    case ratio16x9
    case ratio9x16
    case ratio1x1
    case ratio4x3
    case ratio21x9
    case custom

    var id: String { rawValue }

    @MainActor var title: String {
        switch self {
        case .source: return AppUIStrings.videoCanvasAspectSourceTitle
        case .ratio16x9: return "16:9"
        case .ratio9x16: return "9:16"
        case .ratio1x1: return "1:1"
        case .ratio4x3: return "4:3"
        case .ratio21x9: return "21:9"
        case .custom: return AppUIStrings.videoCanvasCustomTitle
        }
    }

    nonisolated func ratio(sourceSize: CGSize, customWidth: Int, customHeight: Int) -> CGFloat? {
        switch self {
        case .source:
            guard sourceSize.width > 0, sourceSize.height > 0 else { return nil }
            return sourceSize.width / sourceSize.height
        case .ratio16x9:
            return 16 / 9
        case .ratio9x16:
            return 9 / 16
        case .ratio1x1:
            return 1
        case .ratio4x3:
            return 4 / 3
        case .ratio21x9:
            return 21 / 9
        case .custom:
            return CGFloat(max(1, customWidth)) / CGFloat(max(1, customHeight))
        }
    }
}

nonisolated enum VideoCanvasFitMethod: String, CaseIterable, Codable, Equatable, Identifiable, Sendable {
    case fit
    case fill
    case stretch
    case actual
    case custom

    var id: String { rawValue }

    @MainActor var title: String {
        switch self {
        case .fit: return AppUIStrings.videoCanvasFitTitle
        case .fill: return AppUIStrings.videoCanvasFillTitle
        case .stretch: return AppUIStrings.videoCanvasStretchTitle
        case .actual: return AppUIStrings.videoCanvasActualTitle
        case .custom: return AppUIStrings.videoCanvasCustomTitle
        }
    }
}

nonisolated struct VideoCanvasDisplaySettings: Codable, Equatable, Sendable {
    var resolutionPreset: VideoCanvasResolutionPreset
    var aspectRatioPreset: VideoCanvasAspectRatioPreset
    var fitMethod: VideoCanvasFitMethod
    var customWidth: Int
    var customHeight: Int
    var customAspectWidth: Int
    var customAspectHeight: Int
    var linkedScale: Double
    var scaleX: Double
    var scaleY: Double
    var positionX: Double
    var positionY: Double

    static let `default` = VideoCanvasDisplaySettings()

    init(
        resolutionPreset: VideoCanvasResolutionPreset = .source,
        aspectRatioPreset: VideoCanvasAspectRatioPreset = .source,
        fitMethod: VideoCanvasFitMethod = .fit,
        customWidth: Int = 1920,
        customHeight: Int = 1080,
        customAspectWidth: Int = 16,
        customAspectHeight: Int = 9,
        linkedScale: Double = 1,
        scaleX: Double = 1,
        scaleY: Double = 1,
        positionX: Double = 0,
        positionY: Double = 0
    ) {
        self.resolutionPreset = resolutionPreset
        self.aspectRatioPreset = aspectRatioPreset
        self.fitMethod = fitMethod
        self.customWidth = max(1, customWidth)
        self.customHeight = max(1, customHeight)
        self.customAspectWidth = max(1, customAspectWidth)
        self.customAspectHeight = max(1, customAspectHeight)
        self.linkedScale = Self.clampedScale(linkedScale)
        self.scaleX = Self.clampedScale(scaleX)
        self.scaleY = Self.clampedScale(scaleY)
        self.positionX = Self.clampedPosition(positionX)
        self.positionY = Self.clampedPosition(positionY)
    }

    init(projectManifestDictionary dictionary: [String: Any]) {
        self.init(
            resolutionPreset: VideoCanvasResolutionPreset(rawValue: Self.string(dictionary["resolution_preset"])) ?? .source,
            aspectRatioPreset: VideoCanvasAspectRatioPreset(rawValue: Self.string(dictionary["aspect_ratio_preset"])) ?? .source,
            fitMethod: VideoCanvasFitMethod(rawValue: Self.string(dictionary["fit_method"])) ?? .fit,
            customWidth: Self.int(dictionary["custom_width"], default: 1920),
            customHeight: Self.int(dictionary["custom_height"], default: 1080),
            customAspectWidth: Self.int(dictionary["custom_aspect_width"], default: 16),
            customAspectHeight: Self.int(dictionary["custom_aspect_height"], default: 9),
            linkedScale: Self.double(dictionary["linked_scale"], default: 1),
            scaleX: Self.double(dictionary["scale_x"], default: 1),
            scaleY: Self.double(dictionary["scale_y"], default: 1),
            positionX: Self.double(dictionary["position_x"], default: 0),
            positionY: Self.double(dictionary["position_y"], default: 0)
        )
    }

    nonisolated var projectManifestDictionary: [String: Any] {
        [
            "resolution_preset": resolutionPreset.rawValue,
            "aspect_ratio_preset": aspectRatioPreset.rawValue,
            "fit_method": fitMethod.rawValue,
            "custom_width": customWidth,
            "custom_height": customHeight,
            "custom_aspect_width": customAspectWidth,
            "custom_aspect_height": customAspectHeight,
            "linked_scale": linkedScale,
            "scale_x": scaleX,
            "scale_y": scaleY,
            "position_x": positionX,
            "position_y": positionY
        ]
    }

    @MainActor var summaryText: String {
        "\(resolutionPreset.title) / \(aspectRatioPreset.title) / \(fitMethod.title)"
    }

    nonisolated var appliesCustomSourceTransform: Bool {
        fitMethod == .custom || fitMethod == .fill
    }

    nonisolated var effectiveScaleX: CGFloat {
        CGFloat(appliesCustomSourceTransform ? linkedScale * scaleX : 1)
    }

    nonisolated var effectiveScaleY: CGFloat {
        CGFloat(appliesCustomSourceTransform ? linkedScale * scaleY : 1)
    }

    nonisolated var effectivePosition: CGPoint {
        guard appliesCustomSourceTransform else { return .zero }
        return CGPoint(x: positionX, y: positionY)
    }

    nonisolated var isCustomAdjustIdentity: Bool {
        linkedScale == 1 && scaleX == 1 && scaleY == 1 && positionX == 0 && positionY == 0
    }

    mutating func resetCustomAdjust() {
        linkedScale = 1
        scaleX = 1
        scaleY = 1
        positionX = 0
        positionY = 0
    }

    nonisolated func canvasSize(sourceSize: CGSize) -> CGSize {
        let source = sourceSize.width > 0 && sourceSize.height > 0
            ? sourceSize
            : CGSize(width: 1920, height: 1080)
        var size = resolutionPreset.size(
            sourceSize: source,
            customWidth: customWidth,
            customHeight: customHeight
        )
        if aspectRatioPreset != .source,
           let ratio = aspectRatioPreset.ratio(
               sourceSize: source,
               customWidth: customAspectWidth,
               customHeight: customAspectHeight
           ),
           ratio.isFinite,
           ratio > 0,
           size.width > 0,
           size.height > 0 {
            let area = max(size.width * size.height, 1)
            let height = sqrt(area / ratio)
            size = CGSize(width: height * ratio, height: height)
        }
        return CGSize(width: max(1, size.width), height: max(1, size.height))
    }

    static func clampedScale(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(4, max(0.1, (value * 100).rounded() / 100))
    }

    static func clampedPosition(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(2000, max(-2000, (value * 10).rounded() / 10))
    }

    private static func string(_ value: Any?) -> String {
        (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func int(_ value: Any?, default defaultValue: Int) -> Int {
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double.rounded()) }
        if let string = value as? String, let int = Int(string) { return int }
        return defaultValue
    }

    private static func double(_ value: Any?, default defaultValue: Double) -> Double {
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        if let string = value as? String, let double = Double(string) { return double }
        return defaultValue
    }
}

enum VideoCanvasDisplayLayout {
    nonisolated static func guideRect(
        sourceSize: CGSize,
        containerRect: CGRect,
        settings: VideoCanvasDisplaySettings
    ) -> CGRect {
        let canvasSize = settings.canvasSize(sourceSize: sourceSize)
        return SubtitleOverlayPresentationMetrics.aspectFitRect(contentSize: canvasSize, in: containerRect)
    }

    nonisolated static func adjustedSourceRect(
        sourceSize: CGSize,
        guideRect: CGRect,
        settings: VideoCanvasDisplaySettings
    ) -> CGRect {
        let source = sourceSize.width > 0 && sourceSize.height > 0
            ? sourceSize
            : CGSize(width: 1920, height: 1080)
        let baseRect: CGRect
        switch settings.fitMethod {
        case .fit, .actual, .custom:
            baseRect = SubtitleOverlayPresentationMetrics.aspectFitRect(contentSize: source, in: guideRect)
        case .fill:
            baseRect = aspectFillRect(contentSize: source, in: guideRect)
        case .stretch:
            baseRect = guideRect
        }

        guard settings.appliesCustomSourceTransform else { return baseRect }
        let scaleX = settings.effectiveScaleX
        let scaleY = settings.effectiveScaleY
        let scaledSize = CGSize(width: baseRect.width * scaleX, height: baseRect.height * scaleY)
        return CGRect(
            x: baseRect.midX - scaledSize.width / 2 + settings.effectivePosition.x,
            y: baseRect.midY - scaledSize.height / 2 + settings.effectivePosition.y,
            width: scaledSize.width,
            height: scaledSize.height
        )
    }

    nonisolated static func contentRect(
        sourceSize: CGSize,
        containerRect: CGRect,
        settings: VideoCanvasDisplaySettings
    ) -> CGRect {
        let canvasSize = settings.canvasSize(sourceSize: sourceSize)
        let baseRect: CGRect
        switch settings.fitMethod {
        case .fit, .actual, .custom:
            baseRect = SubtitleOverlayPresentationMetrics.aspectFitRect(contentSize: canvasSize, in: containerRect)
        case .fill:
            baseRect = aspectFillRect(contentSize: canvasSize, in: containerRect)
        case .stretch:
            baseRect = containerRect
        }

        guard settings.appliesCustomSourceTransform else { return baseRect }
        let scaleX = settings.effectiveScaleX
        let scaleY = settings.effectiveScaleY
        let scaledSize = CGSize(width: baseRect.width * scaleX, height: baseRect.height * scaleY)
        return CGRect(
            x: baseRect.midX - scaledSize.width / 2 + settings.effectivePosition.x,
            y: baseRect.midY - scaledSize.height / 2 + settings.effectivePosition.y,
            width: scaledSize.width,
            height: scaledSize.height
        )
    }

    nonisolated static func contentOverflowsContainer(
        contentRect: CGRect,
        containerRect: CGRect,
        tolerance: CGFloat = 0.5
    ) -> Bool {
        guard contentRect.width.isFinite,
              contentRect.height.isFinite,
              containerRect.width.isFinite,
              containerRect.height.isFinite,
              contentRect.width > 0,
              contentRect.height > 0,
              containerRect.width > 0,
              containerRect.height > 0 else {
            return false
        }
        return contentRect.minX < containerRect.minX - tolerance
            || contentRect.minY < containerRect.minY - tolerance
            || contentRect.maxX > containerRect.maxX + tolerance
            || contentRect.maxY > containerRect.maxY + tolerance
    }

    nonisolated static func movableAxes(
        contentRect: CGRect,
        containerRect: CGRect,
        tolerance: CGFloat = 0.5
    ) -> (horizontal: Bool, vertical: Bool) {
        guard contentRect.width.isFinite,
              contentRect.height.isFinite,
              containerRect.width.isFinite,
              containerRect.height.isFinite,
              contentRect.width > 0,
              contentRect.height > 0,
              containerRect.width > 0,
              containerRect.height > 0 else {
            return (false, false)
        }
        return (
            horizontal: contentRect.width > containerRect.width + tolerance,
            vertical: contentRect.height > containerRect.height + tolerance
        )
    }

    nonisolated static func clampedSourcePosition(
        _ position: CGPoint,
        sourceSize: CGSize,
        guideRect: CGRect,
        settings: VideoCanvasDisplaySettings
    ) -> CGPoint {
        var centeredSettings = settings
        centeredSettings.positionX = 0
        centeredSettings.positionY = 0
        let centeredRect = adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guideRect,
            settings: centeredSettings
        )
        let maxX = max(0, (centeredRect.width - guideRect.width) / 2)
        let maxY = max(0, (centeredRect.height - guideRect.height) / 2)
        return CGPoint(
            x: min(max(position.x, -maxX), maxX),
            y: min(max(position.y, -maxY), maxY)
        )
    }

    private nonisolated static func aspectFillRect(contentSize: CGSize, in bounds: CGRect) -> CGRect {
        guard bounds.width.isFinite,
              bounds.height.isFinite,
              bounds.width > 0,
              bounds.height > 0 else {
            return .zero
        }
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0 else {
            return bounds
        }
        let scale = max(bounds.width / contentSize.width, bounds.height / contentSize.height)
        let filledSize = CGSize(width: contentSize.width * scale, height: contentSize.height * scale)
        return CGRect(
            x: bounds.midX - filledSize.width / 2,
            y: bounds.midY - filledSize.height / 2,
            width: filledSize.width,
            height: filledSize.height
        )
    }
}

struct VideoPresentationState: Equatable {
    var currentTime: TimeInterval
    var duration: TimeInterval
    var currentFrame: Int
    var totalFrames: Int
    var fps: Double
    var resolution: CGSize
    var sourceName: String
    var details: VideoFileExtendedMetadata = .empty
    var sourceTimecode: VideoSourceTimecode? = nil

    var normalizedFPS: Double {
        FrameClockSync.normalizeFPS(fps)
    }

    var currentFrameTime: TimeInterval {
        timelinePosition.currentTime
    }

    var durationFrameTime: TimeInterval {
        timelinePosition.duration
    }

    static let empty = VideoPresentationState(
        currentTime: 0,
        duration: 0,
        currentFrame: 0,
        totalFrames: 0,
        fps: 30,
        resolution: .zero,
        sourceName: ""
    )

    static let preview = VideoPresentationState(
        currentTime: 666,
        duration: 1450,
        currentFrame: 39953,
        totalFrames: 86929,
        fps: 59.94,
        resolution: CGSize(width: 3840, height: 2160),
        sourceName: "TINIPING.mov"
    )

    var timeText: String {
        timelinePosition.timeText
    }

    var frameText: String {
        timelinePosition.frameText
    }

    var sourceInfoText: String {
        if duration == 0 && resolution == .zero {
            return AppUIStrings.loadingVideoInfoMessage
        }
        let width = max(Int(resolution.width.rounded()), 0)
        let height = max(Int(resolution.height.rounded()), 0)
        let fpsText = fps.cleanFPS
        guard width > 0, height > 0 else {
            return fpsText.isEmpty ? AppUIStrings.loadingVideoInfoMessage : "\(fpsText)fps"
        }
        return "\(width)x\(height) | \(fpsText)fps"
    }

    var videoInfoDetailSections: [VideoInfoDetailSection] {
        let fileRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "file",
                title: AppUIStrings.videoInfoFileTitle,
                value: sourceName.isEmpty ? AppUIStrings.videoInfoUnknownValue : sourceName
            ),
            VideoInfoDetailRow(
                id: "file_size",
                title: AppUIStrings.videoInfoFileSizeTitle,
                value: fileSizeDetailText
            ),
            VideoInfoDetailRow(
                id: "container",
                title: AppUIStrings.videoInfoContainerTitle,
                value: details.container ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "created",
                title: AppUIStrings.videoInfoCreatedTitle,
                value: details.createdDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "imported",
                title: AppUIStrings.videoInfoImportedTitle,
                value: details.importedDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "modified",
                title: AppUIStrings.videoInfoModifiedTitle,
                value: details.modifiedDate ?? AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let timeRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "recorded",
                title: AppUIStrings.videoInfoRecordedTitle,
                value: details.recordedDate ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "duration",
                title: AppUIStrings.videoInfoDurationTitle,
                value: durationDetailText
            ),
            VideoInfoDetailRow(
                id: "frames",
                title: AppUIStrings.videoInfoFramesTitle,
                value: timelinePosition.totalFrames > 0 ? "\(timelinePosition.totalFrames)" : AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "current",
                title: AppUIStrings.videoInfoCurrentTitle,
                value: timelinePosition.totalFrames > 0 ? "\(timeText) | \(frameText)" : AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let videoRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "resolution",
                title: AppUIStrings.videoInfoResolutionTitle,
                value: resolutionDetailText
            ),
            VideoInfoDetailRow(
                id: "fps",
                title: AppUIStrings.videoInfoFPSTitle,
                value: fpsDetailText
            ),
            VideoInfoDetailRow(
                id: "camera",
                title: AppUIStrings.videoInfoCameraTitle,
                value: details.cameraSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "location",
                title: AppUIStrings.videoInfoLocationTitle,
                value: details.locationSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "codec",
                title: AppUIStrings.videoInfoCodecTitle,
                value: details.codec ?? AppUIStrings.videoInfoUnknownValue
            ),
            VideoInfoDetailRow(
                id: "bitrate",
                title: AppUIStrings.videoInfoVideoBitrateTitle,
                value: bitrateDetailText
            ),
            VideoInfoDetailRow(
                id: "pixel_format",
                title: AppUIStrings.videoInfoPixelFormatTitle,
                value: details.pixelFormat ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "chroma",
                title: AppUIStrings.videoInfoChromaTitle,
                value: details.chromaSubsampling ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "color_primaries",
                title: AppUIStrings.videoInfoColorPrimariesTitle,
                value: details.colorPrimaries ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "transfer",
                title: AppUIStrings.videoInfoTransferTitle,
                value: details.transferFunction ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "ycbcr",
                title: AppUIStrings.videoInfoYCbCrMatrixTitle,
                value: details.yCbCrMatrix ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "hdr",
                title: AppUIStrings.videoInfoHDRTitle,
                value: details.hdrSummary ?? AppUIStrings.videoInfoUnavailableValue
            )
        ]

        let audioRows: [VideoInfoDetailRow] = [
            VideoInfoDetailRow(
                id: "audio",
                title: AppUIStrings.videoInfoAudioTitle,
                value: details.audioSummary ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "audio_format",
                title: AppUIStrings.videoInfoAudioFormatTitle,
                value: details.audioFormat ?? AppUIStrings.videoInfoUnavailableValue
            ),
            VideoInfoDetailRow(
                id: "audio_sample_rate",
                title: AppUIStrings.videoInfoAudioSampleRateTitle,
                value: audioSampleRateDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_bit_depth",
                title: AppUIStrings.videoInfoAudioBitDepthTitle,
                value: audioBitDepthDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_channels",
                title: AppUIStrings.videoInfoAudioChannelsTitle,
                value: audioChannelsDetailText
            ),
            VideoInfoDetailRow(
                id: "audio_bitrate",
                title: AppUIStrings.videoInfoAudioBitrateTitle,
                value: audioBitrateDetailText
            )
        ]

        return [
            VideoInfoDetailSection(id: "file", title: AppUIStrings.videoInfoFileSectionTitle, rows: fileRows),
            VideoInfoDetailSection(id: "time", title: AppUIStrings.videoInfoTimeSectionTitle, rows: timeRows),
            VideoInfoDetailSection(id: "video", title: AppUIStrings.videoInfoVideoSectionTitle, rows: videoRows),
            VideoInfoDetailSection(id: "audio", title: AppUIStrings.videoInfoAudioSectionTitle, rows: audioRows)
        ]
    }

    var videoInfoDetailRows: [VideoInfoDetailRow] {
        videoInfoDetailSections.flatMap(\.rows)
    }

    func multiclipVideoInfoDetailSections(for clips: [AISSProjectMappedClip]) -> [VideoInfoDetailSection] {
        let orderedVideoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
                    if lhs.timelineStartFrame == rhs.timelineStartFrame {
                        return lhs.order < rhs.order
                    }
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.timelineTrackOrder < rhs.timelineTrackOrder
            }
        // Owner: the popup lists the videos actually used, not every timeline
        // piece — one source split into five clips used to render five
        // near-identical "Clip N" sections. Dedupe by source identity and
        // aggregate the per-piece usage.
        struct UsedVideo {
            let representative: AISSProjectMappedClip
            var pieceCount: Int
            var usedSeconds: Double
            var usedFrames: Int
        }
        var orderedKeys: [String] = []
        var usedVideosByKey: [String: UsedVideo] = [:]
        for clip in orderedVideoClips {
            let key = clip.sourceURL?.standardizedFileURL.path ?? clip.displayName
            let pieceSeconds = max(0, clip.timelineEnd - clip.timelineStart)
            let pieceFrames = max(0, clip.timelineEndFrame - clip.timelineStartFrame)
            if var existing = usedVideosByKey[key] {
                existing.pieceCount += 1
                existing.usedSeconds += pieceSeconds
                existing.usedFrames += pieceFrames
                usedVideosByKey[key] = existing
            } else {
                orderedKeys.append(key)
                usedVideosByKey[key] = UsedVideo(
                    representative: clip,
                    pieceCount: 1,
                    usedSeconds: pieceSeconds,
                    usedFrames: pieceFrames
                )
            }
        }
        guard orderedKeys.count > 1 else { return videoInfoDetailSections }
        return orderedKeys.compactMap { key in
            guard let video = usedVideosByKey[key] else { return nil }
            let clip = video.representative
            let title = nonEmpty(clip.displayName)
                ?? clip.sourceURL?.lastPathComponent
                ?? AppUIStrings.videoInfoUnknownValue
            return VideoInfoDetailSection(
                id: "used_video_\(clip.id)",
                title: title,
                rows: usedVideoInfoRows(for: video.representative, pieceCount: video.pieceCount, usedSeconds: video.usedSeconds, usedFrames: video.usedFrames)
            )
        }
    }

    private func usedVideoInfoRows(
        for clip: AISSProjectMappedClip,
        pieceCount: Int,
        usedSeconds: Double,
        usedFrames: Int
    ) -> [VideoInfoDetailRow] {
        [
            VideoInfoDetailRow(
                id: "used_video_\(clip.id)_file",
                title: AppUIStrings.videoInfoFileTitle,
                value: nonEmpty(clip.displayName) ?? clip.sourceURL?.lastPathComponent ?? AppUIStrings.videoInfoUnknownValue
            ),
            VideoInfoDetailRow(
                id: "used_video_\(clip.id)_used_duration",
                title: AppUIStrings.videoInfoClipDurationTitle,
                value: durationText(
                    seconds: usedSeconds,
                    frameCount: usedFrames,
                    fps: normalizedFPS
                ) + (pieceCount > 1 ? " (\(pieceCount))" : "")
            ),
            VideoInfoDetailRow(
                id: "used_video_\(clip.id)_source_duration",
                title: AppUIStrings.videoInfoSourceDurationTitle,
                value: durationText(
                    seconds: clip.sourceDuration,
                    frameCount: clip.sourceFrameCount,
                    fps: clip.fps
                )
            ),
            VideoInfoDetailRow(
                id: "used_video_\(clip.id)_resolution",
                title: AppUIStrings.videoInfoResolutionTitle,
                value: resolutionText(clip.sourceSize)
            ),
            VideoInfoDetailRow(
                id: "used_video_\(clip.id)_fps",
                title: AppUIStrings.videoInfoFPSTitle,
                value: fpsText(clip.fps)
            )
        ]
    }

    private var timelinePosition: TimelinePlayerPosition {
        TimelinePlayerSync.position(
            currentFrame: currentFrame,
            duration: duration,
            totalFrames: totalFrames,
            fps: fps
        )
    }

    private func frameRangeText(startFrame: Int, endFrame: Int, fps: Double) -> String {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let start = max(0, startFrame)
        let end = max(start, endFrame)
        let startClock = FrameClockSync.clockText(frame: start, fps: normalizedFPS)
        let endClock = FrameClockSync.clockText(frame: end, fps: normalizedFPS)
        return "\(startClock) | F \(start) - \(endClock) | F \(end)"
    }

    private func durationText(seconds: TimeInterval, frameCount: Int, fps: Double) -> String {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedSeconds = seconds.isFinite && seconds > 0
            ? seconds
            : FrameClockSync.time(for: max(0, frameCount), fps: normalizedFPS)
        guard resolvedSeconds > 0 || frameCount > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        let clock = durationClockText(seconds: resolvedSeconds)
        return String(format: "%@ (%.1fs)", clock, resolvedSeconds)
    }

    private func durationClockText(seconds: TimeInterval) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func resolutionText(_ size: CGSize?) -> String {
        guard let size else { return AppUIStrings.videoInfoUnavailableValue }
        let width = max(Int(size.width.rounded()), 0)
        let height = max(Int(size.height.rounded()), 0)
        guard width > 0, height > 0 else { return AppUIStrings.videoInfoUnavailableValue }
        return "\(width)x\(height)"
    }

    private func fpsText(_ fps: Double) -> String {
        let fpsText = fps.cleanFPS
        return fpsText.isEmpty ? AppUIStrings.videoInfoUnavailableValue : "\(fpsText) fps"
    }

    private func nonEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var resolutionDetailText: String {
        let width = max(Int(resolution.width.rounded()), 0)
        let height = max(Int(resolution.height.rounded()), 0)
        guard width > 0, height > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(width)x\(height)"
    }

    private var fpsDetailText: String {
        let fpsText = fps.cleanFPS
        return fpsText.isEmpty ? AppUIStrings.videoInfoUnavailableValue : "\(fpsText) fps"
    }

    private var durationDetailText: String {
        let resolvedTotalFrames = timelinePosition.totalFrames
        guard resolvedTotalFrames > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        let seconds = duration.isFinite && duration > 0
            ? duration
            : FrameClockSync.time(for: resolvedTotalFrames, fps: normalizedFPS)
        let clock = durationClockText(seconds: seconds)
        return String(format: "%@ (%.1fs)", clock, seconds)
    }

    private var bitrateDetailText: String {
        guard let bitrate = details.bitrate, bitrate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if bitrate >= 1_000_000 {
            return String(format: "%.2f Mbps", Double(bitrate) / 1_000_000)
        }
        if bitrate >= 1_000 {
            return String(format: "%.0f kbps", Double(bitrate) / 1_000)
        }
        return "\(bitrate) bps"
    }

    private var fileSizeDetailText: String {
        guard let fileSizeBytes = details.fileSizeBytes, fileSizeBytes > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if fileSizeBytes >= 1_000_000_000 {
            return String(format: "%.2f GB", Double(fileSizeBytes) / 1_000_000_000)
        }
        if fileSizeBytes >= 1_000_000 {
            return String(format: "%.2f MB", Double(fileSizeBytes) / 1_000_000)
        }
        if fileSizeBytes >= 1_000 {
            return String(format: "%.0f KB", Double(fileSizeBytes) / 1_000)
        }
        return "\(fileSizeBytes) bytes"
    }

    private var audioSampleRateDetailText: String {
        guard let sampleRate = details.audioSampleRate, sampleRate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return String(format: "%.1f kHz", sampleRate / 1000)
    }

    private var audioBitDepthDetailText: String {
        guard let bitDepth = details.audioBitDepth, bitDepth > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(bitDepth)-bit"
    }

    private var audioChannelsDetailText: String {
        guard let channels = details.audioChannels, channels > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        return "\(channels) ch"
    }

    private var audioBitrateDetailText: String {
        guard let bitrate = details.audioBitrate, bitrate > 0 else {
            return AppUIStrings.videoInfoUnavailableValue
        }
        if bitrate >= 1_000_000 {
            return String(format: "%.2f Mbps", Double(bitrate) / 1_000_000)
        }
        if bitrate >= 1_000 {
            return String(format: "%.0f kbps", Double(bitrate) / 1_000)
        }
        return "\(bitrate) bps"
    }
}

private extension Double {
    var cleanFPS: String {
        if self == 0 {
            return ""
        }
        if abs(self.rounded() - self) < 0.001 {
            return String(format: "%.0f", self)
        }
        return String(format: "%.2f", self)
    }
}
