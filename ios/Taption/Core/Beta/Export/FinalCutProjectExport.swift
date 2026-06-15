import Foundation

nonisolated struct FinalCutProjectExportVideo: Equatable, Sendable {
    let fileURL: URL?
    let displayName: String
    let duration: TimeInterval
    let fps: Double
    let width: Int
    let height: Int
    let sourceTimecode: VideoSourceTimecode?

    nonisolated init(
        fileURL: URL,
        displayName: String? = nil,
        duration: TimeInterval,
        fps: Double,
        width: Int,
        height: Int,
        sourceTimecode: VideoSourceTimecode? = nil
    ) {
        self.fileURL = fileURL.standardizedFileURL
        let trimmedName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.displayName = trimmedName.isEmpty ? fileURL.lastPathComponent : trimmedName
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.fps = FrameClockSync.normalizeFPS(fps)
        self.width = max(2, width)
        self.height = max(2, height)
        self.sourceTimecode = sourceTimecode
    }

    nonisolated init(
        displayName: String,
        duration: TimeInterval,
        fps: Double,
        width: Int,
        height: Int,
        sourceTimecode: VideoSourceTimecode? = nil
    ) {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.fileURL = nil
        self.displayName = trimmedName.isEmpty ? "taption Video" : trimmedName
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.fps = FrameClockSync.normalizeFPS(fps)
        self.width = max(2, width)
        self.height = max(2, height)
        self.sourceTimecode = sourceTimecode
    }
}

nonisolated enum FinalCutProjectExportVideoMode: String, CaseIterable, Equatable, Sendable {
    case ipad
    case macbook
    case excludeVideo

    nonisolated var includesVideoReference: Bool {
        self == .ipad || self == .macbook
    }
}

nonisolated enum FinalCutProjectExportMediaReferenceMode: Equatable, Sendable {
    case absolute
    case relativeToFCPXML
}

enum FinalCutProjectExportError: LocalizedError, Equatable {
    case missingFilesVideoReference
    case noSubtitles
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingFilesVideoReference:
            return AppUIStrings.fcpxmlExportNoVideoMessage
        case .noSubtitles:
            return AppUIStrings.fcpxmlExportNoSubtitleMessage
        case .writeFailed(let reason):
            return AppUIStrings.fcpxmlExportFailed(reason)
        }
    }
}

nonisolated enum FinalCutProjectExport {
    nonisolated static let fileExtension = "fcpxml"

    nonisolated static func resolvedVideo(
        fileURL: URL,
        displayName: String? = nil,
        fallbackDuration: TimeInterval,
        fallbackFPS: Double,
        fallbackWidth: Int,
        fallbackHeight: Int,
        fallbackSourceTimecode: VideoSourceTimecode? = nil,
        metadataLoader: @escaping @Sendable (URL) async -> VideoFileMetadata = { url in
            await VideoFileMetadata.load(from: url)
        }
    ) async -> FinalCutProjectExportVideo {
        let metadata = await metadataLoader(fileURL)
        let fallbackResolution = CGSize(width: fallbackWidth, height: fallbackHeight)
        let resolvedDuration = metadata.duration > 0 ? metadata.duration : fallbackDuration
        let resolvedFPS = metadata.fps > 0 ? metadata.fps : fallbackFPS
        let resolvedResolution = metadata.resolution == .zero ? fallbackResolution : metadata.resolution
        let resolvedWidth = max(Int(resolvedResolution.width.rounded()), 2)
        let resolvedHeight = max(Int(resolvedResolution.height.rounded()), 2)

        return FinalCutProjectExportVideo(
            fileURL: fileURL,
            displayName: displayName,
            duration: resolvedDuration,
            fps: resolvedFPS,
            width: resolvedWidth,
            height: resolvedHeight,
            sourceTimecode: metadata.sourceTimecode ?? fallbackSourceTimecode
        )
    }

    nonisolated static func defaultFilename(videoURL: URL?, srtURL: URL?) -> String {
        let candidates = [
            videoURL?.deletingPathExtension().lastPathComponent,
            srtURL?.deletingPathExtension().lastPathComponent,
            "taption_project"
        ]
        let stem = candidates
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "taption_project"
        return "\(stem)_final_cut.\(fileExtension)"
    }

    nonisolated static func defaultSidecarFilename(videoURL: URL?, srtURL: URL?) -> String {
        let candidates = [
            videoURL?.deletingPathExtension().lastPathComponent,
            srtURL?.deletingPathExtension().lastPathComponent,
            "taption_project"
        ]
        let stem = candidates
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "taption_project"
        return "\(stem)_final_cut.srt"
    }

    nonisolated static func makeXML(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        srtSidecarURL: URL,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode = .absolute,
        projectName: String? = nil,
        styleSettings: SubtitleStyleSettings = .desktopDefault
    ) throws -> String {
        if videoMode.includesVideoReference, video.fileURL == nil {
            throw FinalCutProjectExportError.missingFilesVideoReference
        }

        let renderableSubtitles = subtitles
            .filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted {
                if $0.start == $1.start {
                    return $0.index < $1.index
                }
                return $0.start < $1.start
            }
        guard !renderableSubtitles.isEmpty else {
            throw FinalCutProjectExportError.noSubtitles
        }

        let timebase = FinalCutProjectTimebase(fps: video.fps)
        let captionPlacements = captionPlacements(
            for: renderableSubtitles,
            fps: video.fps
        )
        let maxSubtitleFrame = captionPlacements.map(\.endFrame).max() ?? 0
        let videoDurationFrames = FrameClockSync.frame(for: video.duration, fps: video.fps, mode: .ceil)
        let assetDurationFrames = max(1, videoDurationFrames)
        let sequenceDurationFrames = max(assetDurationFrames, maxSubtitleFrame)
        let assetDuration = timebase.timeString(frame: assetDurationFrames)
        let sequenceDuration = timebase.timeString(frame: sequenceDurationFrames)
        let frameDuration = timebase.frameDurationString
        let sourceStart = video.sourceTimecode.map { timebase.timeString(frame: $0.startFrame) } ?? "0s"
        let sourceTimecodeAttribute = video.sourceTimecode.map {
            #" tcFormat="\#(xmlAttribute($0.format.rawValue))""#
        } ?? ""
        let safeProjectName = projectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedProjectName = safeProjectName?.isEmpty == false
            ? safeProjectName!
            : (video.fileURL?.deletingPathExtension().lastPathComponent ?? video.displayName)

        // Styling Calculations
        let fontName = resolvedFontName(for: styleSettings)
        let fontSize = Int((Double(styleSettings.fontSize) * 1.3333333).rounded())
        let fontColor = rgbaString(styleSettings.textColorHex, alpha: 1.0)
        let boldVal = styleSettings.isBold ? "1" : "0"
        let alignment = styleSettings.alignment.rawValue

        var strokeAttributes = ""
        if styleSettings.borderWidth > 0 {
            let strokeColor = rgbaString(styleSettings.borderColorHex, alpha: 1.0)
            let strokeWidth = String(format: "%.1f", Double(styleSettings.borderWidth) * 1.3333333)
            strokeAttributes = #" strokeColor="\#(strokeColor)" strokeWidth="\#(strokeWidth)""#
        }

        var lines: [String] = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<!DOCTYPE fcpxml>"#,
            #"<fcpxml version="1.10">"#,
            #"  <resources>"#,
            #"    <format id="r1" name="\#(fcpxmlFormatName(for: video))" frameDuration="\#(frameDuration)" width="\#(video.width)" height="\#(video.height)"/>"#,
            #"    <effect id="r3" name="Basic Title" uid=".../Titles.localized/Bumper:Opener.localized/Basic Title.localized/Basic Title.moti"/>"#,
            #"    <text-style-def id="ts1">"#,
            #"      <text-style font="\#(fontName)" fontSize="\#(fontSize)" fontColor="\#(fontColor)"\#(strokeAttributes) alignment="\#(alignment)" bold="\#(boldVal)"/>"#,
            #"    </text-style-def>"#
        ]

        if let fileURL = video.fileURL, videoMode.includesVideoReference {
            let mediaReference = mediaReferenceString(
                for: fileURL,
                mode: mediaReferenceMode
            )
            lines.append(contentsOf: [
                #"    <asset id="r2" name="\#(xmlAttribute(video.displayName))" uid="\#(xmlAttribute(mediaReference))" start="\#(sourceStart)" duration="\#(assetDuration)" hasVideo="1" hasAudio="1" format="r1">"#,
                #"      <media-rep kind="original-media" src="\#(xmlAttribute(mediaReference))"/>"#,
                #"    </asset>"#
            ])
        }

        lines.append(contentsOf: [
            #"  </resources>"#,
            #"  <!-- SRT sidecar: \#(xmlCommentSafe(srtSidecarURL.absoluteString)) -->"#,
            #"  <library>"#,
            #"    <event name="taption">"#,
            #"      <project name="\#(xmlAttribute(resolvedProjectName))">"#,
            #"        <sequence duration="\#(sequenceDuration)" format="r1" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="48k">"#,
            #"          <spine>"#,
        ])

        if videoMode.includesVideoReference {
            lines.append(
                #"            <asset-clip ref="r2" name="\#(xmlAttribute(video.displayName))" offset="0s" start="\#(sourceStart)" duration="\#(assetDuration)"\#(sourceTimecodeAttribute)>"#
            )
        } else {
            lines.append(
                #"            <gap name="taption Captions" offset="0s" start="0s" duration="\#(sequenceDuration)">"#
            )
        }

        let calibratedY = -400.0 + (Double(styleSettings.verticalOffset) * 1.5)
        let calibratedYStr = String(format: "%.3f", calibratedY)

        for placement in captionPlacements {
            lines.append(contentsOf: [
                #"            <title ref="r3" lane="\#(placement.lane)" offset="\#(timebase.timeString(frame: placement.startFrame))" duration="\#(timebase.timeString(frame: placement.endFrame - placement.startFrame))" name="\#(xmlAttribute(placement.subtitle.text))">"#,
                #"              <param name="Position" key="9999/999166631/999166633/1/100/101" value="0 \#(calibratedYStr)"/>"#,
                #"              <text>"#,
                #"                <text-style ref="ts1">\#(xmlText(placement.subtitle.text))</text-style>"#,
                #"              </text>"#,
                #"            </title>"#
            ])
        }

        lines.append(contentsOf: [
            videoMode.includesVideoReference ? #"            </asset-clip>"# : #"            </gap>"#,
            #"          </spine>"#,
            #"        </sequence>"#,
            #"      </project>"#,
            #"    </event>"#,
            #"  </library>"#,
            #"</fcpxml>"#
        ])
        return lines.joined(separator: "\n") + "\n"
    }

    nonisolated static func writeTemporaryXML(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        srtSidecarURL: URL,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode = .absolute,
        styleSettings: SubtitleStyleSettings = .desktopDefault,
        fileManager: FileManager = .default
    ) throws -> URL {
        let filename = defaultFilename(videoURL: video.fileURL, srtURL: srtSidecarURL)
        let outputURL = fileManager.temporaryDirectory.appendingPathComponent(filename)
        do {
            if fileManager.fileExists(atPath: outputURL.path) {
                try fileManager.removeItem(at: outputURL)
            }
            let xml = try makeXML(
                video: video,
                subtitles: subtitles,
                srtSidecarURL: srtSidecarURL,
                videoMode: videoMode,
                mediaReferenceMode: mediaReferenceMode,
                styleSettings: styleSettings
            )
            try xml.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        } catch let error as FinalCutProjectExportError {
            throw error
        } catch {
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    nonisolated static func makeTemporaryExportDirectory(
        fileManager: FileManager = .default
    ) throws -> URL {
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("TaptionFinalCutExport-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            return directoryURL
        } catch {
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    nonisolated static func copyVideoForRelativeExport(
        from sourceURL: URL,
        to directoryURL: URL,
        fileManager: FileManager = .default,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> URL {
        let outputURL = directoryURL.appendingPathComponent(sourceURL.lastPathComponent)
        do {
            if fileManager.fileExists(atPath: outputURL.path) {
                try fileManager.removeItem(at: outputURL)
            }

            let totalBytes = (try fileManager.attributesOfItem(atPath: sourceURL.path)[.size] as? NSNumber)?.int64Value ?? 0
            fileManager.createFile(atPath: outputURL.path, contents: nil)

            let readHandle = try FileHandle(forReadingFrom: sourceURL)
            let writeHandle = try FileHandle(forWritingTo: outputURL)
            defer {
                try? readHandle.close()
                try? writeHandle.close()
            }

            let chunkSize = 1_048_576
            var copiedBytes: Int64 = 0
            await reportProgress(0)

            while true {
                try Task.checkCancellation()
                guard let chunk = try readHandle.read(upToCount: chunkSize), !chunk.isEmpty else {
                    break
                }
                try writeHandle.write(contentsOf: chunk)
                copiedBytes += Int64(chunk.count)
                if totalBytes > 0 {
                    await reportProgress(min(max(Double(copiedBytes) / Double(totalBytes), 0), 1))
                }
                await Task.yield()
            }

            await reportProgress(1)
            return outputURL
        } catch is CancellationError {
            try? fileManager.removeItem(at: outputURL)
            throw CancellationError()
        } catch {
            try? fileManager.removeItem(at: outputURL)
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    nonisolated static func writeTemporaryXML(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        srtSidecarURL: URL,
        outputDirectoryURL: URL,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode = .absolute,
        styleSettings: SubtitleStyleSettings = .desktopDefault,
        fileManager: FileManager = .default
    ) throws -> URL {
        let filename = defaultFilename(videoURL: video.fileURL, srtURL: srtSidecarURL)
        let outputURL = outputDirectoryURL.appendingPathComponent(filename)
        do {
            if fileManager.fileExists(atPath: outputURL.path) {
                try fileManager.removeItem(at: outputURL)
            }
            let xml = try makeXML(
                video: video,
                subtitles: subtitles,
                srtSidecarURL: srtSidecarURL,
                videoMode: videoMode,
                mediaReferenceMode: mediaReferenceMode,
                styleSettings: styleSettings
            )
            try xml.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        } catch let error as FinalCutProjectExportError {
            throw error
        } catch {
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    private nonisolated static func rgbaString(_ hex: String, alpha: CGFloat) -> String {
        let normalized = SubtitleStyleSettings.normalizedHex(hex, fallback: "#FFFFFF")
        let raw = String(normalized.dropFirst())
        guard raw.count == 6,
              let value = Int(raw, radix: 16) else {
            return String(format: "1.000000 1.000000 1.000000 %.6f", alpha)
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return String(format: "%.6f %.6f %.6f %.6f", r, g, b, Double(alpha))
    }

    private nonisolated static func resolvedFontName(for settings: SubtitleStyleSettings) -> String {
        switch settings.fontFamily {
        case "Apple SD Gothic Neo":
            return settings.isBold ? "AppleSDGothicNeo-Bold" : "AppleSDGothicNeo-Regular"
        case "Helvetica Neue":
            return settings.isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        case "Avenir Next":
            return settings.isBold ? "AvenirNext-Bold" : "AvenirNext-Regular"
        case "Courier New":
            return settings.isBold ? "CourierNewPS-BoldMT" : "CourierNewPSMT"
        case "System":
            return settings.isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        default:
            return settings.isBold ? settings.fontFamily.replacingOccurrences(of: " ", with: "") + "-Bold" : settings.fontFamily.replacingOccurrences(of: " ", with: "")
        }
    }

    private nonisolated static func xmlAttribute(_ value: String) -> String {
        xmlText(value)
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private nonisolated static func xmlText(_ value: String) -> String {
        value
            .filter { scalarSafeForXML($0) }
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private nonisolated static func xmlCommentSafe(_ value: String) -> String {
        xmlText(value).replacingOccurrences(of: "--", with: "- -")
    }

    private nonisolated static func mediaReferenceString(
        for fileURL: URL,
        mode: FinalCutProjectExportMediaReferenceMode
    ) -> String {
        switch mode {
        case .absolute:
            return fileURL.absoluteString
        case .relativeToFCPXML:
            return relativeMediaPathComponent(fileURL.lastPathComponent)
        }
    }

    private nonisolated static func relativeMediaPathComponent(_ filename: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return filename.addingPercentEncoding(withAllowedCharacters: allowed) ?? filename
    }

    private nonisolated static func fcpxmlFormatName(for video: FinalCutProjectExportVideo) -> String {
        let rateToken = fcpxmlFrameRateToken(video.fps)
        switch (video.width, video.height) {
        case (3840, 2160):
            return "FFVideoFormat3840x2160p\(rateToken)"
        default:
            return "FFVideoFormat\(video.height)p\(rateToken)"
        }
    }

    private nonisolated static func fcpxmlFrameRateToken(_ fps: Double) -> String {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        switch normalizedFPS {
        case ..<24:
            return "2398"
        case 24..<(24.5):
            return "24"
        case 24.5..<27:
            return "25"
        case 27..<(30):
            return "2997"
        case 30..<(40):
            return "30"
        case 40..<(55):
            return "50"
        case 55..<(60):
            return "5994"
        default:
            return "60"
        }
    }

    private nonisolated static func captionPlacements(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> [CaptionPlacement] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var activeLaneEndFrames: [Int] = []

        return subtitles.map { subtitle in
            let startFrame = FrameClockSync.frame(for: subtitle.start, fps: normalizedFPS, mode: .floor)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: subtitle.end, fps: normalizedFPS, mode: .ceil)
            )
            var laneIndex = 0
            while laneIndex < activeLaneEndFrames.count, startFrame < activeLaneEndFrames[laneIndex] {
                laneIndex += 1
            }
            if laneIndex == activeLaneEndFrames.count {
                activeLaneEndFrames.append(endFrame)
            } else {
                activeLaneEndFrames[laneIndex] = endFrame
            }
            return CaptionPlacement(
                subtitle: subtitle,
                lane: laneIndex + 1,
                startFrame: startFrame,
                endFrame: endFrame
            )
        }
    }

    private nonisolated static func scalarSafeForXML(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { scalar in
            scalar.value == 0x09
                || scalar.value == 0x0A
                || scalar.value == 0x0D
                || scalar.value >= 0x20
        }
    }
}

private struct CaptionPlacement {
    let subtitle: SubtitleSegment
    let lane: Int
    let startFrame: Int
    let endFrame: Int
}

private struct FinalCutProjectTimebase {
    let frameNumerator: Int64
    let frameDenominator: Int64

    nonisolated init(fps: Double) {
        let normalized = FrameClockSync.normalizeFPS(fps)
        if abs(normalized - 23.976) < 0.02 {
            frameNumerator = 1001
            frameDenominator = 24000
        } else if abs(normalized - 29.97) < 0.02 {
            frameNumerator = 1001
            frameDenominator = 30000
        } else if abs(normalized - 59.94) < 0.02 {
            frameNumerator = 1001
            frameDenominator = 60000
        } else if abs(normalized - 119.88) < 0.03 {
            frameNumerator = 1001
            frameDenominator = 120000
        } else {
            let denominator = max(1, Int64((normalized * 1000).rounded()))
            frameNumerator = 1000
            frameDenominator = denominator
        }
    }

    nonisolated var frameDurationString: String {
        rationalSeconds(numerator: frameNumerator, denominator: frameDenominator)
    }

    nonisolated func timeString(frame: Int) -> String {
        rationalSeconds(
            numerator: Int64(max(0, frame)) * frameNumerator,
            denominator: frameDenominator
        )
    }

    private nonisolated func rationalSeconds(numerator: Int64, denominator: Int64) -> String {
        guard numerator > 0 else { return "0s" }
        let divisor = gcd(numerator, denominator)
        let reducedNumerator = numerator / divisor
        let reducedDenominator = denominator / divisor
        if reducedDenominator == 1 {
            return "\(reducedNumerator)s"
        }
        return "\(reducedNumerator)/\(reducedDenominator)s"
    }

    private nonisolated func gcd(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        var a = abs(lhs)
        var b = abs(rhs)
        while b != 0 {
            let remainder = a % b
            a = b
            b = remainder
        }
        return max(a, 1)
    }
}
