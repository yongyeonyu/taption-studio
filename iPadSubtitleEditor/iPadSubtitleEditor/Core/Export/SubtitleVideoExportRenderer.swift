import AVFoundation
import CoreGraphics
import CoreText
import CoreVideo
import Foundation

enum SubtitleVideoExportWidthMode: String, CaseIterable, Sendable {
    case matchLoadedVideo = "match_loaded_video"
    case custom
}

struct SubtitleVideoExportPlan: Equatable, Sendable {
    let widthMode: SubtitleVideoExportWidthMode
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let fps: Double
    let duration: TimeInterval
    let totalFrames: Int
    let outputFilename: String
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
    case writerUnavailable
    case writerInputUnavailable
    case unsupportedVideoCodec
    case pixelBufferPoolUnavailable
    case pixelBufferCreationFailed
    case appendFailed
    case finalizeFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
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
        case .finalizeFailed(let reason):
            return reason
        case .cancelled:
            return AppUIStrings.subtitleVideoExportCancelledMessage
        }
    }
}

enum SubtitleVideoExportRenderer {
    nonisolated static let freeRenderWidthLimit = 1920

    nonisolated static func overlayRenderHeight(
        settings: SubtitleStyleSettings,
        width: Int
    ) -> Int {
        SubtitleOverlayPresentationMetrics.overlayRenderHeight(
            settings: settings,
            containerWidth: CGFloat(width)
        )
    }

    nonisolated static func requiresPremium(
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?
    ) -> Bool {
        guard let resolvedWidth = try? resolveRenderWidth(
            widthMode: widthMode,
            customWidth: customWidth,
            loadedVideoWidth: loadedVideoWidth
        ) else {
            return false
        }
        return resolvedWidth > freeRenderWidthLimit
    }

    nonisolated static func makePlan(
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?,
        sourceDisplayName: String?,
        fallbackBaseName: String,
        fps: Double
    ) throws -> SubtitleVideoExportPlan {
        let normalizedSubtitles = subtitles.filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !normalizedSubtitles.isEmpty else {
            throw SubtitleVideoExportValidationError.noSubtitles
        }

        let resolvedWidth = try resolveRenderWidth(
            widthMode: widthMode,
            customWidth: customWidth,
            loadedVideoWidth: loadedVideoWidth
        )

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let renderHeight = overlayRenderHeight(
            settings: settings.normalized,
            width: resolvedWidth
        )
        let duration = max((normalizedSubtitles.map(\.end).max() ?? 0) + 0.5, 0.5)
        let totalFrames = max(1, FrameClockSync.frame(for: duration, fps: normalizedFPS, mode: .ceil))
        let baseName = sanitizedStem(
            sourceDisplayName.map {
                URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent
            } ?? fallbackBaseName
        )

        return SubtitleVideoExportPlan(
            widthMode: widthMode,
            outputFormat: outputFormat,
            renderWidth: resolvedWidth,
            renderHeight: renderHeight,
            fps: normalizedFPS,
            duration: duration,
            totalFrames: totalFrames,
            outputFilename: "\(baseName)_자막.\(outputFormat.rawValue)"
        )
    }

    nonisolated static func renderSync(
        plan: SubtitleVideoExportPlan,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> URL {
        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "subtitle-video-export"
        )
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        let cues = makeCues(from: subtitles, settings: settings, fps: plan.fps)
        do {
            try await render(
                plan: plan,
                cues: cues,
                settings: settings.normalized,
                outputURL: outputURL,
                fileType: fileType(for: plan.outputFormat),
                outputSettings: preferredWriterOutputSettings(
                    format: plan.outputFormat,
                    size: CGSize(width: plan.renderWidth, height: plan.renderHeight)
                ),
                reportProgress: reportProgress
            )
            return outputURL
        } catch let error as SubtitleVideoExportRenderError {
            if error == .cancelled || plan.outputFormat == .mp4 {
                throw error
            }
            try await render(
                plan: plan,
                cues: cues,
                settings: settings.normalized,
                outputURL: outputURL,
                fileType: fileType(for: plan.outputFormat),
                outputSettings: fallbackWriterOutputSettings(
                    format: plan.outputFormat,
                    size: CGSize(width: plan.renderWidth, height: plan.renderHeight)
                ),
                reportProgress: reportProgress
            )
            return outputURL
        }
    }

    private struct Cue {
        let startFrame: Int
        let endFrameExclusive: Int
        let text: String

        nonisolated func contains(_ frame: Int) -> Bool {
            frame >= startFrame && frame < endFrameExclusive
        }
    }

    private struct RenderStyle {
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
        let backgroundColor: CGColor?
        let backgroundCornerRadius: CGFloat
        let backgroundMargin: CGFloat
        let backgroundExtraWidth: CGFloat
        let backgroundFitFraction: CGFloat?
        let renderWidth: CGFloat
        let renderHeight: CGFloat
    }

    private nonisolated static func resolveRenderWidth(
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        loadedVideoWidth: Int?
    ) throws -> Int {
        switch widthMode {
        case .matchLoadedVideo:
            guard let loadedVideoWidth, loadedVideoWidth > 0 else {
                throw SubtitleVideoExportValidationError.missingLoadedVideoWidth
            }
            return even(clampedWidth(loadedVideoWidth))
        case .custom:
            guard let customWidth, customWidth >= 320 else {
                throw SubtitleVideoExportValidationError.invalidCustomWidth
            }
            return even(clampedWidth(customWidth))
        }
    }

    private nonisolated static func render(
        plan: SubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        outputURL: URL,
        fileType: AVFileType,
        outputSettings: [String: Any],
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: fileType) else {
            throw SubtitleVideoExportRenderError.writerUnavailable
        }
        guard writer.canApply(outputSettings: outputSettings, forMediaType: .video) else {
            throw SubtitleVideoExportRenderError.unsupportedVideoCodec
        }

        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw SubtitleVideoExportRenderError.writerInputUnavailable
        }
        writer.add(writerInput)

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: pixelBufferAttributes(
                width: plan.renderWidth,
                height: plan.renderHeight
            )
        )

        guard writer.startWriting() else {
            throw SubtitleVideoExportRenderError.writerUnavailable
        }
        writer.startSession(atSourceTime: .zero)

        guard let pool = adaptor.pixelBufferPool else {
            writer.cancelWriting()
            throw SubtitleVideoExportRenderError.pixelBufferPoolUnavailable
        }

        let renderStyle = makeRenderStyle(
            settings: settings,
            width: plan.renderWidth,
            height: plan.renderHeight
        )
        let preferredTimescale = CMTimeScale(max(600, Int32((plan.fps * 100).rounded())))
        var activeCueIndex = 0
        var activeCueSignature = ""
        var activeCueImage: CGImage?
        var lastReportedPercent = -1

        await reportProgress(0)

        for frame in 0..<plan.totalFrames {
            if Task.isCancelled {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw SubtitleVideoExportRenderError.cancelled
            }

            while activeCueIndex < cues.count && frame >= cues[activeCueIndex].endFrameExclusive {
                activeCueIndex += 1
                activeCueSignature = ""
                activeCueImage = nil
            }

            if activeCueIndex < cues.count, cues[activeCueIndex].contains(frame) {
                let cueText = cues[activeCueIndex].text
                if cueText != activeCueSignature {
                    activeCueImage = try makeFrameImage(
                        text: cueText,
                        width: plan.renderWidth,
                        height: plan.renderHeight,
                        style: renderStyle
                    )
                    activeCueSignature = cueText
                }
            } else {
                activeCueSignature = ""
                activeCueImage = nil
            }

            try await waitUntilReadyForMoreMediaData(writerInput)

            guard let pixelBuffer = makePixelBuffer(from: pool) else {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw SubtitleVideoExportRenderError.pixelBufferCreationFailed
            }
            guard clearPixelBuffer(pixelBuffer, image: activeCueImage) else {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw SubtitleVideoExportRenderError.pixelBufferCreationFailed
            }

            let presentationTime = CMTime(
                seconds: Double(frame) / plan.fps,
                preferredTimescale: preferredTimescale
            )
            guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw SubtitleVideoExportRenderError.appendFailed
            }

            let progress = Double(frame + 1) / Double(max(plan.totalFrames, 1))
            let percent = Int((progress * 100).rounded(.down))
            if percent != lastReportedPercent {
                lastReportedPercent = percent
                await reportProgress(progress)
            }
        }

        writerInput.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            let reason = writer.error?.localizedDescription ?? "Subtitle video finalize failed."
            throw SubtitleVideoExportRenderError.finalizeFailed(reason)
        }
        await reportProgress(1)
    }

    private nonisolated static func waitUntilReadyForMoreMediaData(
        _ writerInput: AVAssetWriterInput
    ) async throws {
        while !writerInput.isReadyForMoreMediaData {
            if Task.isCancelled {
                throw SubtitleVideoExportRenderError.cancelled
            }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    private nonisolated static func makeCues(
        from subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fps: Double
    ) -> [Cue] {
        subtitles
            .filter { !$0.isGap }
            .compactMap { segment -> Cue? in
                let text = renderedText(for: segment, settings: settings)
                guard !text.isEmpty else { return nil }
                let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .floor)
                let endFrameExclusive = max(startFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .ceil))
                return Cue(
                    startFrame: startFrame,
                    endFrameExclusive: endFrameExclusive,
                    text: text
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
        let normalized = settings.normalized
        let prefix: String
        switch SpeakerPresentation.normalizedID(segment.speaker) {
        case "00":
            prefix = normalized.speakerS1Prefix
        case "01":
            prefix = normalized.speakerS2Prefix
        case "02":
            prefix = normalized.speakerS3Prefix
        default:
            prefix = ""
        }
        let baseText = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseText.isEmpty else { return "" }
        let trimmedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedPrefix.isEmpty ? baseText : "\(trimmedPrefix) \(baseText)"
    }

    nonisolated static func makeOverlayImage(
        text: String,
        width: Int,
        height: Int,
        settings: SubtitleStyleSettings
    ) throws -> CGImage {
        let normalized = settings.normalized
        let renderStyle = makeRenderStyle(
            settings: normalized,
            width: width,
            height: height
        )
        return try makeFrameImage(
            text: text,
            width: width,
            height: height,
            style: renderStyle
        )
    }

    private nonisolated static func makeRenderStyle(
        settings: SubtitleStyleSettings,
        width: Int,
        height: Int
    ) -> RenderStyle {
        let normalized = settings.normalized
        let containerWidth = CGFloat(width)
        let fontSize = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: normalized.fontSize,
            containerWidth: containerWidth
        )
        let font = makeFont(family: normalized.fontFamily, size: fontSize, isBold: normalized.isBold)
        return RenderStyle(
            font: font,
            alignment: textAlignment(for: normalized.alignment),
            lineSpacing: SubtitleOverlayPresentationMetrics.lineSpacing(
                baseLineSpacing: normalized.lineSpacing,
                containerWidth: containerWidth
            ),
            maxTextWidth: CGFloat(width) * 0.92,
            textColor: color(from: normalized.textColorHex, alpha: 1),
            borderColor: color(from: normalized.borderColorHex, alpha: 1),
            borderWidth: SubtitleOverlayPresentationMetrics.borderWidth(
                baseBorderWidth: normalized.borderWidth,
                containerWidth: containerWidth
            ),
            shadowColor: normalized.isShadowEnabled
                ? color(from: normalized.shadowColorHex, alpha: 0.78)
                : nil,
            shadowOffset: CGSize(
                width: SubtitleOverlayPresentationMetrics.shadowOffset(
                    baseOffset: normalized.shadowOffsetX,
                    containerWidth: containerWidth
                ),
                height: SubtitleOverlayPresentationMetrics.shadowOffset(
                    baseOffset: normalized.shadowOffsetY,
                    containerWidth: containerWidth
                )
            ),
            verticalOffset: SubtitleOverlayPresentationMetrics.verticalOffset(
                baseOffset: normalized.verticalOffset,
                containerWidth: containerWidth,
                containerHeight: CGFloat(height)
            ),
            backgroundColor: normalized.isBackgroundEnabled
                ? color(
                    from: normalized.backgroundColorHex,
                    alpha: CGFloat(normalized.backgroundOpacityPercent) / 100.0
                )
                : nil,
            backgroundCornerRadius: SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                baseCornerRadius: normalized.backgroundCornerRadius,
                containerWidth: containerWidth
            ),
            backgroundMargin: SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: normalized.backgroundMargin,
                containerWidth: containerWidth
            ),
            backgroundExtraWidth: normalized.backgroundWidthMode == .manual
                ? SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                    baseWidth: normalized.backgroundWidth,
                    containerWidth: containerWidth
                )
                : 0,
            backgroundFitFraction: normalized.backgroundWidthMode == .fit
                ? normalized.backgroundFitFraction
                : nil,
            renderWidth: CGFloat(width),
            renderHeight: CGFloat(height)
        )
    }

    private nonisolated static func makeFrameImage(
        text: String,
        width: Int,
        height: Int,
        style: RenderStyle
    ) throws -> CGImage {
        guard let context = bitmapContext(width: width, height: height) else {
            throw SubtitleVideoExportRenderError.pixelBufferCreationFailed
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        let paragraphStyle = paragraphStyle(
            alignment: style.alignment,
            lineSpacing: style.lineSpacing
        )
        let fillAttributes = baseAttributes(
            font: style.font,
            textColor: style.textColor,
            paragraphStyle: paragraphStyle,
            strokeColor: nil,
            strokeWidth: 0
        )
        let strokeAttributes = baseAttributes(
            font: style.font,
            textColor: style.textColor,
            paragraphStyle: paragraphStyle,
            strokeColor: style.borderWidth > 0 ? style.borderColor : nil,
            strokeWidth: style.borderWidth > 0 ? -style.borderWidth : 0
        )
        let shadowAttributes = style.shadowColor.map {
            baseAttributes(
                font: style.font,
                textColor: $0,
                paragraphStyle: paragraphStyle,
                strokeColor: nil,
                strokeWidth: 0
            )
        }

        let fillString = NSAttributedString(string: text, attributes: fillAttributes)
        let fitBackgroundWidth = resolvedFitBackgroundWidth(for: style)
        let marginX = style.backgroundMargin
        let textMeasurementWidth = style.maxTextWidth
        let textSize = attributedSize(fillString, maxWidth: textMeasurementWidth)
        let textWidth = fitBackgroundWidth == nil
            ? min(style.maxTextWidth, textSize.width)
            : min(style.maxTextWidth, textSize.width)
        let x: CGFloat
        if fitBackgroundWidth != nil {
            x = (style.renderWidth - textWidth) / 2
        } else {
            switch style.alignment {
            case .left:
                x = SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: style.renderWidth
                )
            case .right:
                x = style.renderWidth - textWidth - SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: style.renderWidth
                )
            default:
                x = (style.renderWidth - textWidth) / 2
            }
        }
        let resolvedBackgroundMargin = style.backgroundColor == nil ? 0 : style.backgroundMargin
        let y = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: style.renderHeight,
            textHeight: textSize.height,
            backgroundMargin: resolvedBackgroundMargin,
            verticalOffset: style.verticalOffset
        )

        let textRect = CGRect(
            x: max(0, x),
            y: y,
            width: textWidth,
            height: textSize.height
        ).integral

        if let backgroundColor = style.backgroundColor {
            context.saveGState()
            context.setFillColor(backgroundColor)
            let marginY = max(4, style.backgroundMargin / 2)
            let backgroundRect: CGRect
            if let fitBackgroundWidth {
                backgroundRect = CGRect(
                    x: max(0, (style.renderWidth - fitBackgroundWidth) / 2),
                    y: max(0, y - marginY),
                    width: min(style.renderWidth, fitBackgroundWidth),
                    height: min(style.renderHeight - max(0, y - marginY), textRect.height + marginY * 2)
                ).integral
            } else {
                let extraInsetX = style.backgroundExtraWidth / 2
                let backgroundMinX = max(0, textRect.minX - marginX - extraInsetX)
                let backgroundMaxX = min(style.renderWidth, textRect.maxX + marginX + extraInsetX)
                backgroundRect = CGRect(
                    x: backgroundMinX,
                    y: max(0, y - marginY),
                    width: max(0, backgroundMaxX - backgroundMinX),
                    height: min(style.renderHeight - max(0, y - marginY), textRect.height + marginY * 2)
                ).integral
            }
            let path = CGPath(
                roundedRect: backgroundRect,
                cornerWidth: style.backgroundCornerRadius,
                cornerHeight: style.backgroundCornerRadius,
                transform: nil
            )
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }

        if let shadowAttributes {
            context.saveGState()
            context.translateBy(x: style.shadowOffset.width, y: style.shadowOffset.height)
            drawAttributedString(
                NSAttributedString(string: text, attributes: shadowAttributes),
                in: textRect,
                context: context
            )
            context.restoreGState()
        }

        drawAttributedString(
            NSAttributedString(string: text, attributes: strokeAttributes),
            in: textRect,
            context: context
        )

        guard let image = context.makeImage() else {
            throw SubtitleVideoExportRenderError.pixelBufferCreationFailed
        }
        return image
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

    private nonisolated static func drawAttributedString(
        _ string: NSAttributedString,
        in rect: CGRect,
        context: CGContext
    ) {
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let path = CGPath(rect: rect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: string.length), path, nil)
        CTFrameDraw(frame, context)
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
        isBold: Bool
    ) -> CTFont {
        if family == "System" {
            let type: CTFontUIFontType = isBold ? .emphasizedSystem : .system
            return CTFontCreateUIFontForLanguage(type, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        }
        let base = CTFontCreateWithName(family as CFString, size, nil)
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

    private nonisolated static func pixelBufferAttributes(width: Int, height: Int) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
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

    private nonisolated static func preferredWriterOutputSettings(
        format: EditorInterfaceSettings.VideoExportFormat,
        size: CGSize
    ) -> [String: Any] {
        switch format {
        case .mp4:
            return [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        case .mov:
            return [
                AVVideoCodecKey: AVVideoCodecType.hevcWithAlpha,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        }
    }

    private nonisolated static func fallbackWriterOutputSettings(
        format: EditorInterfaceSettings.VideoExportFormat,
        size: CGSize
    ) -> [String: Any] {
        switch format {
        case .mp4:
            return [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        case .mov:
            return [
                AVVideoCodecKey: AVVideoCodecType.proRes4444,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        }
    }

    private nonisolated static func makePixelBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
        guard status == kCVReturnSuccess else { return nil }
        return pixelBuffer
    }

    private nonisolated static func clearPixelBuffer(_ pixelBuffer: CVPixelBuffer, image: CGImage?) -> Bool {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return false
        }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard let context = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else {
            return false
        }

        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        if let image {
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return true
    }

    private nonisolated static func bitmapContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    private nonisolated static func clampedWidth(_ width: Int) -> Int {
        min(max(width, 320), 7680)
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
