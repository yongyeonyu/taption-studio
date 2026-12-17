import CoreGraphics
import Foundation
import TaptionFileSupportKit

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

/// Stable diagnostic projection of the exact rows rendered by the video-info
/// popup. Logging this projection instead of rebuilding fields from
/// `videoState.details` keeps a reopened project's visible card and device log
/// on the same resolved metadata snapshot.
struct VideoInfoDiagnosticSnapshot: Equatable {
    struct DisplayedRow: Codable, Equatable {
        let sectionID: String
        let rowID: String
        let value: String
    }

    let displayedRows: [DisplayedRow]

    init(sections: [VideoInfoDetailSection]) {
        displayedRows = sections.flatMap { section in
            section.rows.map { row in
                DisplayedRow(
                    sectionID: section.id,
                    rowID: row.id,
                    value: row.value
                )
            }
        }
    }

    var encodedDisplayedRows: String {
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        guard let data = try? encoder.encode(displayedRows),
              let value = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return value
    }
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
        size(
            sourceSize: sourceSize,
            customWidth: customWidth,
            customHeight: customHeight,
            aspectRatio: nil
        )
    }

    nonisolated func size(
        sourceSize: CGSize,
        customWidth: Int,
        customHeight: Int,
        aspectRatio: CGFloat?
    ) -> CGSize {
        if let aspectRatio,
           aspectRatio.isFinite,
           aspectRatio > 0,
           self != .source,
           self != .custom,
           let standard = standardSize(for: aspectRatio) {
            return standard
        }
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

    /// Returns a standard canvas size for the selected aspect ratio. Keeping
    /// this mapping here makes the resolution slider deterministic and keeps
    /// the preview/export paths on the same output dimensions.
    private nonisolated func standardSize(for aspectRatio: CGFloat) -> CGSize? {
        let landscape16x9: [CGSize] = [
            CGSize(width: 854, height: 480),
            CGSize(width: 1280, height: 720),
            CGSize(width: 1920, height: 1080),
            CGSize(width: 2560, height: 1440),
            CGSize(width: 3840, height: 2160)
        ]
        let portrait9x16: [CGSize] = landscape16x9.map { CGSize(width: $0.height, height: $0.width) }
        let square1x1: [CGSize] = [480, 720, 1080, 1440, 2160].map {
            CGSize(width: CGFloat($0), height: CGFloat($0))
        }
        let landscape4x3: [CGSize] = [
            CGSize(width: 640, height: 480),
            CGSize(width: 960, height: 720),
            CGSize(width: 1440, height: 1080),
            CGSize(width: 1920, height: 1440),
            CGSize(width: 2880, height: 2160)
        ]
        let ultrawide21x9: [CGSize] = [
            CGSize(width: 1120, height: 480),
            CGSize(width: 1680, height: 720),
            CGSize(width: 2520, height: 1080),
            CGSize(width: 3360, height: 1440),
            CGSize(width: 5040, height: 2160)
        ]
        let levels: [CGSize]
        if abs(aspectRatio - (16.0 / 9.0)) < 0.01 {
            levels = landscape16x9
        } else if abs(aspectRatio - (9.0 / 16.0)) < 0.01 {
            levels = portrait9x16
        } else if abs(aspectRatio - 1) < 0.01 {
            levels = square1x1
        } else if abs(aspectRatio - (4.0 / 3.0)) < 0.01 {
            levels = landscape4x3
        } else if abs(aspectRatio - (21.0 / 9.0)) < 0.01 {
            levels = ultrawide21x9
        } else {
            return nil
        }
        switch self {
        case .sd480: return levels[0]
        case .hd720: return levels[1]
        case .fullHD1080: return levels[2]
        case .qhd1440: return levels[3]
        case .uhd4K: return levels[4]
        default: return nil
        }
    }
}

nonisolated struct VideoCanvasResolutionOption: Equatable, Identifiable, Sendable {
    let preset: VideoCanvasResolutionPreset
    let size: CGSize

    var id: String {
        "\(preset.rawValue)-\(Int(size.width.rounded()))x\(Int(size.height.rounded()))"
    }

    var dimensionsText: String {
        "\(Int(size.width.rounded())) × \(Int(size.height.rounded()))"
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
    /// Picture offset as a fraction of the canvas frame width (+ right).
    /// CANVENC1201: one unit for iPad, iPhone and the exported file.
    var positionX: Double
    /// Picture offset as a fraction of the canvas frame height (+ down).
    var positionY: Double

    static let `default` = VideoCanvasDisplaySettings()

    /// Position keys carry `Ratio` so values written by earlier builds, which
    /// stored container points under `positionX`/`positionY`, are not read as
    /// fractions; those decode as centred (owner decision, CANVENC1201).
    private enum CodingKeys: String, CodingKey {
        case resolutionPreset, aspectRatioPreset, fitMethod
        case customWidth, customHeight, customAspectWidth, customAspectHeight
        case linkedScale, scaleX, scaleY
        case positionX = "positionXRatio"
        case positionY = "positionYRatio"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = VideoCanvasDisplaySettings()
        self.init(
            resolutionPreset: try container.decodeIfPresent(VideoCanvasResolutionPreset.self, forKey: .resolutionPreset) ?? fallback.resolutionPreset,
            aspectRatioPreset: try container.decodeIfPresent(VideoCanvasAspectRatioPreset.self, forKey: .aspectRatioPreset) ?? fallback.aspectRatioPreset,
            fitMethod: try container.decodeIfPresent(VideoCanvasFitMethod.self, forKey: .fitMethod) ?? fallback.fitMethod,
            customWidth: try container.decodeIfPresent(Int.self, forKey: .customWidth) ?? fallback.customWidth,
            customHeight: try container.decodeIfPresent(Int.self, forKey: .customHeight) ?? fallback.customHeight,
            customAspectWidth: try container.decodeIfPresent(Int.self, forKey: .customAspectWidth) ?? fallback.customAspectWidth,
            customAspectHeight: try container.decodeIfPresent(Int.self, forKey: .customAspectHeight) ?? fallback.customAspectHeight,
            linkedScale: try container.decodeIfPresent(Double.self, forKey: .linkedScale) ?? fallback.linkedScale,
            scaleX: try container.decodeIfPresent(Double.self, forKey: .scaleX) ?? fallback.scaleX,
            scaleY: try container.decodeIfPresent(Double.self, forKey: .scaleY) ?? fallback.scaleY,
            positionX: try container.decodeIfPresent(Double.self, forKey: .positionX) ?? 0,
            positionY: try container.decodeIfPresent(Double.self, forKey: .positionY) ?? 0
        )
    }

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
            // Earlier builds wrote container points under `position_x`; only
            // the canvas-fraction keys are read, so those projects centre.
            positionX: Self.double(dictionary["position_x_ratio"], default: 0),
            positionY: Self.double(dictionary["position_y_ratio"], default: 0)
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
            "position_x_ratio": positionX,
            "position_y_ratio": positionY
        ]
    }

    @MainActor var summaryText: String {
        "\(resolutionPreset.title) / \(aspectRatioPreset.title) / \(fitMethod.title)"
    }

    /// True when the canvas shows the source as it is: source resolution,
    /// source aspect and fit. Anything else changes the rendered output.
    nonisolated var isSourcePresentation: Bool {
        resolutionPreset == .source && aspectRatioPreset == .source && fitMethod == .fit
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

    /// Restores the currently edited video canvas to the source presentation.
    /// Custom dimensions remain available as dormant user presets, but none of
    /// them participates in preview or export after this reset.
    mutating func resetToSourcePresentation() {
        resolutionPreset = .source
        aspectRatioPreset = .source
        fitMethod = .fit
        resetCustomAdjust()
    }

    nonisolated func canvasSize(sourceSize: CGSize) -> CGSize {
        let source = sourceSize.width > 0 && sourceSize.height > 0
            ? sourceSize
            : CGSize(width: 1920, height: 1080)
        let ratio = aspectRatioPreset.ratio(
            sourceSize: source,
            customWidth: customAspectWidth,
            customHeight: customAspectHeight
        )
        var size = resolutionPreset.size(
            sourceSize: source,
            customWidth: customWidth,
            customHeight: customHeight,
            aspectRatio: ratio
        )
        // Explicit custom pixels are authoritative unless a different aspect
        // is requested. A standard level with Source must retain the original
        // aspect even when the source is outside the preset table.
        let preserveAspect = aspectRatioPreset != .source ||
            [.sd480, .hd720, .fullHD1080, .qhd1440, .uhd4K].contains(resolutionPreset)
        if preserveAspect,
           let ratio,
           ratio.isFinite,
           ratio > 0,
           size.width > 0,
           size.height > 0 {
            // Keep the selected resolution's pixel area while changing only
            // its aspect ratio. Standard presets already use the exact
            // dimensions for that ratio; custom presets retain their area.
            let area = max(size.width * size.height, 1)
            let height = sqrt(area / ratio)
            size = CGSize(width: height * ratio, height: height)
        }
        // Use the same pixel grid in the menu, preview guide and both writers.
        func even(_ value: CGFloat) -> CGFloat { max(2, (value / 2).rounded() * 2) }
        return CGSize(width: even(size.width), height: even(size.height))
    }

    nonisolated func resolutionOptions(sourceSize: CGSize) -> [VideoCanvasResolutionOption] {
        VideoCanvasResolutionPreset.menuPresets.map { preset in
            var candidate = self
            candidate.resolutionPreset = preset
            return VideoCanvasResolutionOption(
                preset: preset,
                size: candidate.canvasSize(sourceSize: sourceSize)
            )
        }
    }

    static func clampedScale(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(4, max(0.1, (value * 100).rounded() / 100))
    }

    /// Canvas fractions, at most two canvas frames either way, kept to
    /// 1/10,000 so a stored project reproduces the same pixel on any device.
    static func clampedPosition(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(2, max(-2, (value * 10_000).rounded() / 10_000))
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
    /// CANVENC1201: the one conversion from the stored canvas fraction to an
    /// offset inside a canvas frame of `frameSize` (+Y down). The preview
    /// passes its on-screen guide; the export passes its render size.
    nonisolated static func positionOffset(
        settings: VideoCanvasDisplaySettings,
        frameSize: CGSize
    ) -> CGPoint {
        let fraction = settings.effectivePosition
        guard frameSize.width.isFinite, frameSize.height.isFinite else { return .zero }
        return CGPoint(x: fraction.x * frameSize.width, y: fraction.y * frameSize.height)
    }

    /// Inverse of `positionOffset`: an on-screen offset back to the stored
    /// canvas fraction.
    nonisolated static func positionFraction(
        offset: CGPoint,
        frameSize: CGSize
    ) -> CGPoint {
        guard frameSize.width > 0, frameSize.height > 0,
              frameSize.width.isFinite, frameSize.height.isFinite else { return .zero }
        return CGPoint(x: offset.x / frameSize.width, y: offset.y / frameSize.height)
    }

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
        let offset = positionOffset(settings: settings, frameSize: guideRect.size)
        return CGRect(
            x: baseRect.midX - scaledSize.width / 2 + offset.x,
            y: baseRect.midY - scaledSize.height / 2 + offset.y,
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
        let canvasFrame = SubtitleOverlayPresentationMetrics.aspectFitRect(contentSize: canvasSize, in: containerRect)
        let offset = positionOffset(settings: settings, frameSize: canvasFrame.size)
        return CGRect(
            x: baseRect.midX - scaledSize.width / 2 + offset.x,
            y: baseRect.midY - scaledSize.height / 2 + offset.y,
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

    nonisolated static func contentIsSmallerThanContainer(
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
        return contentRect.width < containerRect.width - tolerance
            || contentRect.height < containerRect.height - tolerance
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
            horizontal: abs(contentRect.width - containerRect.width) > tolerance,
            vertical: abs(contentRect.height - containerRect.height) > tolerance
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
        // Oversized content moves behind the frame until its edge reaches the
        // frame edge. Undersized content moves inside the frame by the same
        // geometric allowance, which enables fine placement without letting
        // the video leave the exported canvas.
        let maxX = abs(centeredRect.width - guideRect.width) / 2
        let maxY = abs(centeredRect.height - guideRect.height) / 2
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
            infoRow(
                id: "file",
                title: AppUIStrings.videoInfoFileTitle,
                sourceName.isEmpty ? .unknown : .known(sourceName)
            ),
            infoRow(id: "file_size", title: AppUIStrings.videoInfoFileSizeTitle, resolved(fileSizeDetailText)),
            infoRow(id: "container", title: AppUIStrings.videoInfoContainerTitle, resolved(details.container)),
            infoRow(id: "created", title: AppUIStrings.videoInfoCreatedTitle, carried(details.createdDate)),
            infoRow(id: "imported", title: AppUIStrings.videoInfoImportedTitle, carried(details.importedDate)),
            infoRow(id: "modified", title: AppUIStrings.videoInfoModifiedTitle, carried(details.modifiedDate))
        ].compactMap { $0 }

        let timeRows: [VideoInfoDetailRow] = [
            infoRow(id: "recorded", title: AppUIStrings.videoInfoRecordedTitle, carried(details.recordedDate)),
            infoRow(id: "duration", title: AppUIStrings.videoInfoDurationTitle, .known(durationDetailText)),
            infoRow(
                id: "frames",
                title: AppUIStrings.videoInfoFramesTitle,
                timelinePosition.totalFrames > 0 ? .known("\(timelinePosition.totalFrames)") : .undeclared
            ),
            infoRow(
                id: "current",
                title: AppUIStrings.videoInfoCurrentTitle,
                timelinePosition.totalFrames > 0 ? .known("\(timeText) | \(frameText)") : .undeclared
            )
        ].compactMap { $0 }

        let videoRows: [VideoInfoDetailRow] = [
            infoRow(id: "resolution", title: AppUIStrings.videoInfoResolutionTitle, .known(resolutionDetailText)),
            infoRow(id: "fps", title: AppUIStrings.videoInfoFPSTitle, .known(fpsDetailText)),
            infoRow(id: "camera", title: AppUIStrings.videoInfoCameraTitle, carried(details.cameraSummary)),
            infoRow(id: "location", title: AppUIStrings.videoInfoLocationTitle, carried(details.locationSummary)),
            infoRow(
                id: "codec",
                title: AppUIStrings.videoInfoCodecTitle,
                details.codec.map { VideoInfoRowFill.known($0) }
                    ?? (details.isAwaitingSupplement ? .loading : .unknown)
            ),
            infoRow(id: "bitrate", title: AppUIStrings.videoInfoVideoBitrateTitle, resolved(bitrateDetailText)),
            infoRow(id: "pixel_format", title: AppUIStrings.videoInfoPixelFormatTitle, resolved(details.pixelFormat)),
            infoRow(id: "chroma", title: AppUIStrings.videoInfoChromaTitle, resolved(details.chromaSubsampling)),
            infoRow(
                id: "color_primaries",
                title: AppUIStrings.videoInfoColorPrimariesTitle,
                resolved(details.colorPrimaries)
            ),
            infoRow(id: "transfer", title: AppUIStrings.videoInfoTransferTitle, resolved(details.transferFunction)),
            infoRow(id: "ycbcr", title: AppUIStrings.videoInfoYCbCrMatrixTitle, resolved(details.yCbCrMatrix)),
            infoRow(id: "hdr", title: AppUIStrings.videoInfoHDRTitle, resolved(details.hdrSummary))
        ].compactMap { $0 }

        let audioRows: [VideoInfoDetailRow] = [
            infoRow(id: "audio", title: AppUIStrings.videoInfoAudioTitle, resolved(details.audioSummary)),
            infoRow(id: "audio_format", title: AppUIStrings.videoInfoAudioFormatTitle, audioFill(details.audioFormat)),
            infoRow(
                id: "audio_sample_rate",
                title: AppUIStrings.videoInfoAudioSampleRateTitle,
                audioFill(audioSampleRateDetailText)
            ),
            infoRow(
                id: "audio_bit_depth",
                title: AppUIStrings.videoInfoAudioBitDepthTitle,
                // Compressed audio (AAC, Opus, MP3…) has no PCM bit depth at
                // all, so the row is dropped instead of claiming the file is
                // missing information; PCM/ALAC sources still fill it.
                audioBitDepthDetailText.map { VideoInfoRowFill.known($0) }
                    ?? (details.isAwaitingSupplement ? .loading : .inapplicable)
            ),
            infoRow(
                id: "audio_channels",
                title: AppUIStrings.videoInfoAudioChannelsTitle,
                audioFill(audioChannelsDetailText)
            ),
            infoRow(
                id: "audio_bitrate",
                title: AppUIStrings.videoInfoAudioBitrateTitle,
                audioFill(audioBitrateDetailText)
            )
        ].compactMap { $0 }

        return [
            VideoInfoDetailSection(id: "file", title: AppUIStrings.videoInfoFileSectionTitle, rows: fileRows),
            VideoInfoDetailSection(id: "time", title: AppUIStrings.videoInfoTimeSectionTitle, rows: timeRows),
            VideoInfoDetailSection(id: "video", title: AppUIStrings.videoInfoVideoSectionTitle, rows: videoRows),
            VideoInfoDetailSection(id: "audio", title: AppUIStrings.videoInfoAudioSectionTitle, rows: audioRows)
        ].filter { !$0.rows.isEmpty }
    }

    /// Row information architecture (owner, build 38 — "정보없음이 너무 많이 뜬다").
    /// Every 영상 정보 row resolves into exactly one of these:
    ///
    /// - `known`: the value the file states;
    /// - `loading`: stage-1 metadata is on screen and the staged supplement is
    ///   still running, so the row says "Checking…" instead of accusing the file;
    /// - `inapplicable`: the field cannot exist for this source (no audio track,
    ///   compressed audio has no PCM bit depth, no camera/GPS/recording
    ///   provenance in the container) — the row is dropped, not printed empty;
    /// - `undeclared`/`unknown`: the field applies and the finished load found
    ///   nothing, which is the only case that still prints 정보없음.
    private enum VideoInfoRowFill {
        case known(String)
        case loading
        case undeclared
        case unknown
        case inapplicable
    }

    private func infoRow(id: String, title: String, _ fill: VideoInfoRowFill) -> VideoInfoDetailRow? {
        switch fill {
        case .known(let value):
            return VideoInfoDetailRow(id: id, title: title, value: value)
        case .loading:
            return VideoInfoDetailRow(id: id, title: title, value: AppUIStrings.videoInfoCheckingValue)
        case .undeclared:
            return VideoInfoDetailRow(id: id, title: title, value: AppUIStrings.videoInfoUnavailableValue)
        case .unknown:
            return VideoInfoDetailRow(id: id, title: title, value: AppUIStrings.videoInfoUnknownValue)
        case .inapplicable:
            return nil
        }
    }

    /// Technical field the container is expected to declare.
    private func resolved(_ value: String?) -> VideoInfoRowFill {
        if let value, !value.isEmpty {
            return .known(value)
        }
        return details.isAwaitingSupplement ? .loading : .undeclared
    }

    /// Optional provenance the file either carries or never had.
    private func carried(_ value: String?) -> VideoInfoRowFill {
        guard let value, !value.isEmpty else { return .inapplicable }
        return .known(value)
    }

    /// Per-field audio row: dropped entirely when the source has no audio track
    /// (the 오디오 요약 row already says so once).
    private func audioFill(_ value: String?) -> VideoInfoRowFill {
        if details.audioTrackCount == 0 {
            return .inapplicable
        }
        return resolved(value)
    }

    var videoInfoDetailRows: [VideoInfoDetailRow] {
        videoInfoDetailSections.flatMap(\.rows)
    }

    func multiclipVideoInfoDetailSections(
        for clips: [AISSProjectMappedClip],
        sourceMetadata: [String: VideoInfoSourceMetadataEntry] = [:]
    ) -> [VideoInfoDetailSection] {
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
            let key = Self.usedVideoSourceKey(for: clip)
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
        guard orderedKeys.count > 1 else {
            return wholeStateVideoInfoDetailSections(
                sourceKey: orderedKeys.first,
                sourceMetadata: sourceMetadata
            )
        }
        return orderedKeys.compactMap { key in
            guard let video = usedVideosByKey[key] else { return nil }
            let clip = video.representative
            let title = nonEmpty(clip.displayName)
                ?? clip.sourceURL?.lastPathComponent
                ?? AppUIStrings.videoInfoUnknownValue
            return VideoInfoDetailSection(
                id: "used_video_\(clip.id)",
                title: title,
                rows: usedVideoInfoRows(
                    for: video.representative,
                    pieceCount: video.pieceCount,
                    usedSeconds: video.usedSeconds,
                    usedFrames: video.usedFrames,
                    sourceMetadata: sourceMetadata[key]
                )
            )
        }
    }

    func videoInfoDiagnosticSnapshot(
        for clips: [AISSProjectMappedClip],
        sourceMetadata: [String: VideoInfoSourceMetadataEntry] = [:]
    ) -> VideoInfoDiagnosticSnapshot {
        VideoInfoDiagnosticSnapshot(
            sections: multiclipVideoInfoDetailSections(
                for: clips,
                sourceMetadata: sourceMetadata
            )
        )
    }

    /// Single-source sections, filled from the popup's own source read when the
    /// presentation itself carries nothing.
    ///
    /// Owner (build 39, device): a reopened project attaches runtime media
    /// without running the media-open metadata sweep, so `details` stays
    /// `.empty` and every technical row accused the file ("알 수 없음" /
    /// "정보 없음"). A presentation that already carries a read — including the
    /// in-flight stage-1 snapshot — is never overridden here.
    private func wholeStateVideoInfoDetailSections(
        sourceKey: String?,
        sourceMetadata: [String: VideoInfoSourceMetadataEntry]
    ) -> [VideoInfoDetailSection] {
        guard hasUnreadSourceDetails,
              let sourceKey,
              let entry = sourceMetadata[sourceKey] else {
            return videoInfoDetailSections
        }
        var resolved = self
        switch entry {
        case .loading:
            var pending = VideoFileExtendedMetadata.empty
            pending.isAwaitingSupplement = true
            resolved.details = pending
        case .loaded(let loadedDetails):
            resolved.details = loadedDetails
        case .unavailable:
            // The source itself cannot be read; keep the honest empty rows
            // rather than pretending a load is still running forever.
            return videoInfoDetailSections
        }
        return resolved.videoInfoDetailSections
    }

    /// True when nothing has ever been read for this presentation. Distinct from
    /// "the read finished and found nothing": the stage-1 snapshot already sets
    /// `isAwaitingSupplement`, so it is not unread.
    var hasUnreadSourceDetails: Bool {
        details == .empty
    }

    /// Identity the popup dedupes used videos by, shared with the per-source
    /// metadata loader so a loaded entry lands on the right section.
    nonisolated static func usedVideoSourceKey(for clip: AISSProjectMappedClip) -> String {
        clip.sourceURL?.standardizedFileURL.path ?? clip.displayName
    }

    /// Distinct sources the 영상 정보 popup reads metadata for, in timeline
    /// order. A single-source timeline is included: it renders the whole-state
    /// sections, and those rows are exactly the ones a reopened project left
    /// empty. Photos-backed clips keep their `ph://` URL here; the store loads
    /// them through the runtime asset the editor already resolved.
    func usedVideoSourceReferences(
        for clips: [AISSProjectMappedClip]
    ) -> [VideoInfoUsedSourceReference] {
        var orderedReferences: [VideoInfoUsedSourceReference] = []
        var seenKeys: Set<String> = []
        for clip in clips where clip.kind == .video && clip.timelineEndFrame > clip.timelineStartFrame {
            let key = Self.usedVideoSourceKey(for: clip)
            guard seenKeys.insert(key).inserted else { continue }
            orderedReferences.append(VideoInfoUsedSourceReference(key: key, url: clip.sourceURL))
        }
        // A single source whose metadata the presentation already carries (the
        // media-open sweep ran) needs no second read.
        if orderedReferences.count <= 1, !hasUnreadSourceDetails {
            return []
        }
        return orderedReferences
    }

    private func usedVideoInfoRows(
        for clip: AISSProjectMappedClip,
        pieceCount: Int,
        usedSeconds: Double,
        usedFrames: Int,
        sourceMetadata: VideoInfoSourceMetadataEntry?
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
        ] + usedVideoSourceMetadataRows(for: clip, sourceMetadata: sourceMetadata)
    }

    /// Container, codec, bit rate, file size and audio for one used source.
    /// A multi-source timeline used to drop these rows entirely (the project
    /// clip model carries no codec), so the popup lost exactly the facts it
    /// shows for a single-source timeline. The popup loads them per source and
    /// the rows read "Checking…" until that load lands.
    private func usedVideoSourceMetadataRows(
        for clip: AISSProjectMappedClip,
        sourceMetadata: VideoInfoSourceMetadataEntry?
    ) -> [VideoInfoDetailRow] {
        guard let sourceMetadata else { return [] }
        let details: VideoFileExtendedMetadata?
        switch sourceMetadata {
        case .loading:
            details = nil
        case .loaded(let loadedDetails):
            details = loadedDetails
        case .unavailable:
            // Nothing can be read for this source; the section keeps the clip
            // facts it already showed instead of six empty rows.
            return []
        }
        // The stage-1 snapshot is a partial answer: codec and container are
        // real, the supplement-owned rows are still in flight.
        let isAwaitingLoad = details?.isAwaitingSupplement ?? true

        func row(id: String, title: String, value: String?) -> VideoInfoDetailRow? {
            if let value, !value.isEmpty {
                return VideoInfoDetailRow(id: "used_video_\(clip.id)_\(id)", title: title, value: value)
            }
            guard isAwaitingLoad else { return nil }
            return VideoInfoDetailRow(
                id: "used_video_\(clip.id)_\(id)",
                title: title,
                value: AppUIStrings.videoInfoCheckingValue
            )
        }

        return [
            row(id: "file_size", title: AppUIStrings.videoInfoFileSizeTitle, value: Self.fileSizeText(details?.fileSizeBytes)),
            row(id: "container", title: AppUIStrings.videoInfoContainerTitle, value: details?.container),
            row(id: "codec", title: AppUIStrings.videoInfoCodecTitle, value: details?.codec),
            row(
                id: "bitrate",
                title: AppUIStrings.videoInfoVideoBitrateTitle,
                value: details?.bitrate.flatMap { $0 > 0 ? Self.bitrateText($0) : nil }
            ),
            row(id: "audio", title: AppUIStrings.videoInfoAudioTitle, value: details?.audioSummary)
        ].compactMap { $0 }
    }

    private var timelinePosition: TimelinePlayerPosition {
        TimelinePlayerSync.position(
            currentFrame: currentFrame,
            duration: duration,
            totalFrames: totalFrames,
            fps: fps
        )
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

    private var bitrateDetailText: String? {
        guard let bitrate = details.bitrate, bitrate > 0 else {
            return nil
        }
        return Self.bitrateText(bitrate)
    }

    private static func bitrateText(_ bitrate: Int) -> String {
        if bitrate >= 1_000_000 {
            return String(format: "%.2f Mbps", Double(bitrate) / 1_000_000)
        }
        if bitrate >= 1_000 {
            return String(format: "%.0f kbps", Double(bitrate) / 1_000)
        }
        return "\(bitrate) bps"
    }

    private var fileSizeDetailText: String? {
        Self.fileSizeText(details.fileSizeBytes)
    }

    private static func fileSizeText(_ fileSizeBytes: Int64?) -> String? {
        guard let fileSizeBytes, fileSizeBytes > 0 else {
            return nil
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

    private var audioSampleRateDetailText: String? {
        guard let sampleRate = details.audioSampleRate, sampleRate > 0 else {
            return nil
        }
        return String(format: "%.1f kHz", sampleRate / 1000)
    }

    private var audioBitDepthDetailText: String? {
        guard let bitDepth = details.audioBitDepth, bitDepth > 0 else {
            return nil
        }
        return "\(bitDepth)-bit"
    }

    private var audioChannelsDetailText: String? {
        guard let channels = details.audioChannels, channels > 0 else {
            return nil
        }
        return "\(channels) ch"
    }

    private var audioBitrateDetailText: String? {
        guard let bitrate = details.audioBitrate, bitrate > 0 else {
            return nil
        }
        return Self.bitrateText(bitrate)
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
