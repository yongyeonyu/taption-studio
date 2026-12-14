import Foundation
import TaptionCoreEngine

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
        self.displayName = trimmedName.isEmpty ? "FINALiER Video" : trimmedName
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.fps = FrameClockSync.normalizeFPS(fps)
        self.width = max(2, width)
        self.height = max(2, height)
        self.sourceTimecode = sourceTimecode
    }
}

nonisolated struct FinalCutProjectExportClip: Equatable, Sendable {
    /// Taption's stable timeline identity. FCPXML does not require this value,
    /// but the paired project sidecar uses it to bind ordered-pair transitions
    /// back to the same clips after reopen.
    let stableClipID: String?
    let fileURL: URL?
    let displayName: String
    let timelineStart: TimeInterval
    let sourceStart: TimeInterval
    let duration: TimeInterval
    /// App-only lineage carried alongside the spine geometry so the Taption
    /// project sidecar can persist it (rev430 atomic C). The interoperable FCPXML
    /// (`makeXML`) never reads these — they exist purely to round-trip the
    /// per-instance token and real source media length into `ClipState`, letting a
    /// saved pure split restore its exact shared lineage on reopen. Nil for a clip
    /// with no known lineage (e.g. the single-clip fallback), which the sidecar
    /// then simply omits.
    let sourceInstanceID: String?
    let sourceMediaFrameCount: Int?

    nonisolated init(
        stableClipID: String? = nil,
        fileURL: URL?,
        displayName: String,
        timelineStart: TimeInterval,
        sourceStart: TimeInterval,
        duration: TimeInterval,
        sourceInstanceID: String? = nil,
        sourceMediaFrameCount: Int? = nil
    ) {
        let trimmedClipID = stableClipID?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.stableClipID = (trimmedClipID?.isEmpty == false) ? trimmedClipID : nil
        self.fileURL = fileURL?.standardizedFileURL
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = trimmedName.isEmpty
            ? (fileURL?.lastPathComponent ?? "FINALiER Clip")
            : trimmedName
        self.timelineStart = max(0, timelineStart.isFinite ? timelineStart : 0)
        self.sourceStart = max(0, sourceStart.isFinite ? sourceStart : 0)
        self.duration = max(0, duration.isFinite ? duration : 0)
        let trimmedInstanceID = sourceInstanceID?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceInstanceID = (trimmedInstanceID?.isEmpty == false) ? trimmedInstanceID : nil
        self.sourceMediaFrameCount = sourceMediaFrameCount.map { max(0, $0) }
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
    /// `Media/<filename>` — used by the Final Cut Pro bundle export, where the
    /// source media is copied into a `Media/` subfolder next to the `.fcpxml`.
    case relativeToBundleMedia
}

/// FCPXML caption format for the editable caption-track representation. iTT is the
/// default (positional + non-Latin/Korean-friendly); CEA-608 is broadcast-standard
/// but style-limited. Which one Final Cut Pro opens+edits most cleanly is a
/// device-verify item (parked): the owner will confirm in real FCP later.
nonisolated enum FinalCutCaptionFormat: Equatable, Sendable {
    case itt
    case cea608

    /// The FCPXML `<caption>` `role` string encoding the caption format.
    func roleString(languageCode: String) -> String {
        switch self {
        case .itt:
            return "iTT?captionFormat=ITT.\(languageCode)"
        case .cea608:
            return "CEA608?captionFormat=CEA-608.Line21;channel=CC1"
        }
    }
}

/// How subtitles are represented in the exported FCPXML. `.title` (default) keeps
/// the proven styled-overlay `<title>` output unchanged — every existing native
/// save + test path stays byte-identical. `.caption` emits editable `<caption>`
/// track elements (owner's choice for the Final Cut Pro bundle export).
nonisolated enum FinalCutProjectExportSubtitleRepresentation: Equatable, Sendable {
    case title
    case caption(format: FinalCutCaptionFormat, languageCode: String)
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
        styleSettings: SubtitleStyleSettings = .desktopDefault,
        clips: [FinalCutProjectExportClip] = [],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        allowsEmptySubtitles: Bool = false,
        subtitleRepresentation: FinalCutProjectExportSubtitleRepresentation = .title,
        decorations: [FinalCutDecorExportItem] = []
    ) throws -> String {
        // Phase 1 multiclip: when `clips` is non-empty the exporter lays the video
        // clips as the lane-0 primary storyline (offset/start/duration + gaps) and
        // anchors captions to the spine element they fall in. When empty it keeps
        // the proven single-clip / gap spine below unchanged (no behavior change).
        let resolvedClips = resolvedMulticlipClips(
            clips: clips,
            fps: video.fps,
            mediaReferenceMode: mediaReferenceMode
        )
        let isMulticlip = !resolvedClips.isEmpty
        let resolvedTimeline = resolvedMulticlipTimeline(
            clips: resolvedClips,
            transitions: clipTransitions,
            transitionDetails: clipTransitionDetails,
            fps: video.fps
        )
        let timelineClips = resolvedTimeline.clips
        let transitionResourcePlan = NLEClipTransitionFCPXMLCodec.resourcePlan(
            overlaps: resolvedTimeline.overlaps
        )
        let transitionVideoResourceIDByKind =
            transitionResourcePlan.videoResourceIDByKind
        let transitionAudioResourceID = transitionResourcePlan.audioResourceID
        let transitionSubstitution = NLEClipTransitionFCPXMLCodec
            .substitutionSummary(overlaps: resolvedTimeline.overlaps)

        if videoMode.includesVideoReference, video.fileURL == nil, !isMulticlip {
            throw FinalCutProjectExportError.missingFilesVideoReference
        }

        let renderableSubtitles = subtitles
            .filter {
                !$0.isGap
                    && $0.end.isFinite
                    && $0.end >= 0
                    && (
                    allowsEmptySubtitles
                        || !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
            .sorted {
                if $0.start == $1.start {
                    return $0.index < $1.index
                }
                return $0.start < $1.start
            }
        guard allowsEmptySubtitles || !renderableSubtitles.isEmpty else {
            throw FinalCutProjectExportError.noSubtitles
        }

        let timebase = FinalCutProjectTimebase(fps: video.fps)
        let captionPlacements = captionPlacements(
            for: renderableSubtitles,
            fps: video.fps
        )
        let maxSubtitleFrame = captionPlacements.map(\.endFrame).max() ?? 0
        // FCPEMO1214: emoticon lanes sit above the highest subtitle lane. With no
        // decoration nothing below emits a line, so the output is unchanged.
        let decorLayout = DecorClipLayout(
            items: decorations,
            laneBase: captionPlacements.map(\.lane).max() ?? 0
        )
        let videoDurationFrames = FrameClockSync.frame(for: video.duration, fps: video.fps, mode: .ceil)
        let assetDurationFrames = max(1, videoDurationFrames)
        let multiclipEndFrame = resolvedTimeline.totalFrames
        let sequenceDurationFrames = isMulticlip
            ? max(1, max(multiclipEndFrame, maxSubtitleFrame))
            : max(assetDurationFrames, maxSubtitleFrame)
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
            #"<fcpxml version="1.10">"#
        ]
        if transitionSubstitution.substitutedTransitionCount > 0 {
            lines.append(transitionSubstitutionComment(transitionSubstitution))
        }
        lines.append(contentsOf: [
            #"  <resources>"#,
            #"    <format id="r1" name="\#(fcpxmlFormatName(for: video))" frameDuration="\#(frameDuration)" width="\#(video.width)" height="\#(video.height)"/>"#,
            #"    <effect id="r3" name="Basic Title" uid=".../Titles.localized/Bumper:Opener.localized/Basic Title.localized/Basic Title.moti"/>"#
        ])
        // FCPSTY1214: FCPXML 1.10 allows `text-style-def` only inside a
        // `title` or `caption` (after its `text`), never in `resources`; Final
        // Cut rejects a document that breaks the DTD. It is defined once, in the
        // first subtitle element, and every subtitle refers to it by id.
        let textStyleDefinition = [
            #"<text-style-def id="ts1">"#,
            #"  <text-style font="\#(fontName)" fontSize="\#(fontSize)" fontColor="\#(fontColor)"\#(strokeAttributes) alignment="\#(alignment)" bold="\#(boldVal)"/>"#,
            #"</text-style-def>"#
        ]

        if isMulticlip {
            lines.append(contentsOf: multiclipAssetResourceLines(clips: resolvedClips, timebase: timebase))
            for resource in transitionResourcePlan.videoResources {
                lines.append(
                    #"    <effect id="\#(resource.id)" name="\#(xmlAttribute(resource.name))" uid="\#(xmlAttribute(resource.uid))"/>"#
                )
            }
            if let transitionAudioResourceID {
                lines.append(
                    #"    <effect id="\#(transitionAudioResourceID)" name="\#(NLEClipTransitionFCPXMLCodec.audioCrossfadeName)" uid="FFAudioTransition"/>"#
                )
            }
        } else if let fileURL = video.fileURL, videoMode.includesVideoReference {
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

        lines.append(contentsOf: decorResourceLines(decorLayout, timebase: timebase))

        lines.append(contentsOf: [
            #"  </resources>"#,
            #"  <!-- SRT sidecar: \#(xmlCommentSafe(srtSidecarURL.absoluteString)) -->"#,
            #"  <library>"#,
            #"    <event name="taption">"#,
            #"      <project name="\#(xmlAttribute(resolvedProjectName))">"#,
            #"        <sequence duration="\#(sequenceDuration)" format="r1" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="48k">"#,
            #"          <spine>"#,
        ])

        let calibratedY = -400.0 + (Double(styleSettings.verticalOffset) * 1.5)
        let calibratedYStr = String(format: "%.3f", calibratedY)

        if isMulticlip {
            if resolvedTimeline.overlaps.isEmpty {
                lines.append(contentsOf: multiclipSpineLines(
                    elements: multiclipSpineElements(
                        clips: timelineClips,
                        sequenceDurationFrames: sequenceDurationFrames
                    ),
                    placements: captionPlacements,
                    timebase: timebase,
                    calibratedYStr: calibratedYStr,
                    subtitleRepresentation: subtitleRepresentation,
                    decorLayout: decorLayout
                ))
            } else {
                lines.append(contentsOf: transitionAwareMulticlipSpineLines(
                    clips: timelineClips,
                    overlaps: resolvedTimeline.overlaps,
                    placements: captionPlacements,
                    timebase: timebase,
                    calibratedYStr: calibratedYStr,
                    subtitleRepresentation: subtitleRepresentation,
                    videoEffectResourceIDByKind: transitionVideoResourceIDByKind,
                    audioEffectResourceID: transitionAudioResourceID,
                    decorLayout: decorLayout
                ))
            }
        } else {
            if videoMode.includesVideoReference {
                lines.append(
                    #"            <asset-clip ref="r2" name="\#(xmlAttribute(video.displayName))" offset="0s" start="\#(sourceStart)" duration="\#(assetDuration)"\#(sourceTimecodeAttribute)>"#
                )
            } else {
                lines.append(
                    #"            <gap name="FINALiER Captions" offset="0s" start="0s" duration="\#(sequenceDuration)">"#
                )
            }

            for placement in captionPlacements {
                lines.append(contentsOf: subtitleSpineLines(
                    text: placement.subtitle.text,
                    lane: placement.lane,
                    offset: timebase.timeString(frame: placement.startFrame),
                    duration: timebase.timeString(frame: placement.endFrame - placement.startFrame),
                    representation: subtitleRepresentation,
                    calibratedYStr: calibratedYStr,
                    indent: "            "
                ))
            }
            lines.append(contentsOf: decorSpineLines(
                decorLayout,
                parentStartFrame: 0,
                parentEndFrame: videoMode.includesVideoReference ? assetDurationFrames : sequenceDurationFrames,
                timebase: timebase,
                indent: "            "
            ))

            lines.append(videoMode.includesVideoReference ? #"            </asset-clip>"# : #"            </gap>"#)
        }

        lines.append(contentsOf: [
            #"          </spine>"#,
            #"        </sequence>"#,
            #"      </project>"#,
            #"    </event>"#,
            #"  </library>"#,
            #"</fcpxml>"#
        ])
        return insertingTextStyleDefinition(textStyleDefinition, into: lines)
            .joined(separator: "\n") + "\n"
    }

    /// Puts the shared text style into the first `title` or `caption`, right
    /// after its `text`. Without any subtitle nothing refers to it, so nothing
    /// is inserted.
    nonisolated static func insertingTextStyleDefinition(
        _ definition: [String],
        into lines: [String]
    ) -> [String] {
        guard let element = lines.firstIndex(where: {
            let trimmed = $0.drop { $0 == " " }
            return trimmed.hasPrefix("<title ") || trimmed.hasPrefix("<caption ")
        }),
        let textEnd = lines[element...].firstIndex(where: {
            $0.drop { $0 == " " } == "</text>"
        }) else {
            return lines
        }
        let indent = String(lines[textEnd].prefix { $0 == " " })
        var result = lines
        result.insert(contentsOf: definition.map { indent + $0 }, at: textEnd + 1)
        return result
    }

    /// Machine-readable marker written directly after `<fcpxml>` when any
    /// transition was exported as the Cross Dissolve substitute.
    nonisolated static let transitionSubstitutionMarker =
        "FINALiER transitions exported as Cross Dissolve:"

    /// Transitions that `makeXML` would export as the Cross Dissolve
    /// substitute for the same inputs.
    nonisolated static func transitionSubstitutionSummary(
        clips: [FinalCutProjectExportClip],
        clipTransitions: [NLEClipTransition],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        fps: Double,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode = .absolute
    ) -> NLEClipTransitionFCPXMLSubstitutionSummary {
        let resolvedClips = resolvedMulticlipClips(
            clips: clips,
            fps: fps,
            mediaReferenceMode: mediaReferenceMode
        )
        guard !resolvedClips.isEmpty else { return .none }
        let timeline = resolvedMulticlipTimeline(
            clips: resolvedClips,
            transitions: clipTransitions,
            transitionDetails: clipTransitionDetails,
            fps: fps
        )
        return NLEClipTransitionFCPXMLCodec.substitutionSummary(
            overlaps: timeline.overlaps
        )
    }

    /// Reads the substitution count from the head of a prepared FCPXML file.
    /// Returns 0 when the marker is absent or the file cannot be read.
    nonisolated static func transitionSubstitutionCount(
        preparedFCPXMLAt url: URL
    ) -> Int {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return 0 }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 1_024),
              let head = String(data: data, encoding: .utf8) else { return 0 }
        return transitionSubstitutionCount(inFCPXMLHead: head)
    }

    nonisolated static func transitionSubstitutionCount(
        inFCPXMLHead head: String
    ) -> Int {
        guard let markerRange = head.range(of: transitionSubstitutionMarker) else {
            return 0
        }
        let digits = head[markerRange.upperBound...]
            .drop { $0 == " " }
            .prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    private nonisolated static func transitionSubstitutionComment(
        _ summary: NLEClipTransitionFCPXMLSubstitutionSummary
    ) -> String {
        let kinds = summary.substitutedKinds.map(\.rawValue).joined(separator: ", ")
        return #"  <!-- \#(transitionSubstitutionMarker) \#(summary.substitutedTransitionCount) (\#(xmlCommentSafe(kinds))) -->"#
    }

    nonisolated static func writeTemporaryXML(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        srtSidecarURL: URL,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode = .absolute,
        styleSettings: SubtitleStyleSettings = .desktopDefault,
        clips: [FinalCutProjectExportClip] = [],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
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
                styleSettings: styleSettings,
                clips: clips,
                clipTransitions: clipTransitions,
                clipTransitionDetails: clipTransitionDetails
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
        clips: [FinalCutProjectExportClip] = [],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        subtitleRepresentation: FinalCutProjectExportSubtitleRepresentation = .title,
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
                styleSettings: styleSettings,
                clips: clips,
                clipTransitions: clipTransitions,
                clipTransitionDetails: clipTransitionDetails,
                subtitleRepresentation: subtitleRepresentation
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
        SubtitleStyleFontCatalog.presentationFontName(
            for: settings.fontFamily,
            isBold: settings.isBold
        )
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
        case .relativeToBundleMedia:
            return "Media/" + relativeMediaPathComponent(fileURL.lastPathComponent)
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

    private nonisolated static func resolvedMulticlipClips(
        clips: [FinalCutProjectExportClip],
        fps: Double,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode
    ) -> [ResolvedMulticlipClip] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var assetIDByReference: [String: String] = [:]
        var resolved: [ResolvedMulticlipClip] = []
        for (index, clip) in clips.enumerated() {
            guard let fileURL = clip.fileURL else { continue }
            let reference = mediaReferenceString(for: fileURL, mode: mediaReferenceMode)
            let assetID: String
            if let existing = assetIDByReference[reference] {
                assetID = existing
            } else {
                assetID = "a\(assetIDByReference.count + 1)"
                assetIDByReference[reference] = assetID
            }
            resolved.append(ResolvedMulticlipClip(
                stableClipID: clip.stableClipID ?? "fcpxml_export_clip_\(index)",
                assetID: assetID,
                reference: reference,
                displayName: clip.displayName,
                startFrame: max(0, FrameClockSync.frame(for: clip.timelineStart, fps: normalizedFPS, mode: .floor)),
                sourceStartFrame: max(0, FrameClockSync.frame(for: clip.sourceStart, fps: normalizedFPS, mode: .floor)),
                durationFrames: max(1, FrameClockSync.frame(for: clip.duration, fps: normalizedFPS, mode: .ceil))
            ))
        }
        return resolved
            .enumerated()
            .sorted {
                if $0.element.startFrame == $1.element.startFrame {
                    return $0.offset < $1.offset
                }
                return $0.element.startFrame < $1.element.startFrame
            }
            .map(\.element)
    }

    private nonisolated static func resolvedMulticlipTimeline(
        clips: [ResolvedMulticlipClip],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails],
        fps: Double
    ) -> ResolvedMulticlipTimeline {
        guard !clips.isEmpty else {
            return ResolvedMulticlipTimeline(clips: [], overlaps: [], totalFrames: 0)
        }
        // Preserve the established primary-storyline gaps when no transition
        // exists. The overlap projection intentionally packs a transitioned
        // chain, but must not alter a plain multiclip export.
        guard !transitions.isEmpty else {
            return ResolvedMulticlipTimeline(
                clips: clips,
                overlaps: [],
                totalFrames: clips.map(\.endFrame).max() ?? 0
            )
        }
        let engineClips = clips.enumerated().map { index, clip in
            NLETimelineClip(
                id: clip.stableClipID,
                trackID: "fcpxml_primary_video",
                trackType: "video",
                trackOrder: 0,
                order: index,
                timelineStartFrame: clip.startFrame,
                timelineEndFrame: clip.endFrame,
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceStartFrame + clip.durationFrames,
                sourceMediaFrameCount: clip.sourceStartFrame + clip.durationFrames,
                sourceFPS: fps,
                sourceInstanceID: clip.assetID,
                isVideo: true
            )
        }
        let detailsByPair = NLEClipTransitionDetailsResolver
            .failClosedExecutionIndex(
                transitionDetails,
                matching: transitions
            )
        let projection = NLEClipTransitionPlanner.project(
            clips: engineClips,
            transitions: transitions,
            detailsByPair: detailsByPair
        )
        let projectedByID = Dictionary(
            uniqueKeysWithValues: projection.clips.map { ($0.clip.id, $0) }
        )
        let projectedClips = clips.compactMap { clip -> ResolvedMulticlipClip? in
            guard let projected = projectedByID[clip.stableClipID] else { return nil }
            return clip.replacingStartFrame(projected.timelineStartFrame)
        }
        return ResolvedMulticlipTimeline(
            clips: projectedClips,
            overlaps: projection.overlaps,
            totalFrames: projection.totalFrames
        )
    }

    private nonisolated static func multiclipAssetResourceLines(
        clips: [ResolvedMulticlipClip],
        timebase: FinalCutProjectTimebase
    ) -> [String] {
        var orderedAssetIDs: [String] = []
        var referenceByAsset: [String: String] = [:]
        var displayNameByAsset: [String: String] = [:]
        var maxSourceOutByAsset: [String: Int] = [:]
        for clip in clips {
            let sourceOut = clip.sourceStartFrame + clip.durationFrames
            if let existing = maxSourceOutByAsset[clip.assetID] {
                maxSourceOutByAsset[clip.assetID] = max(existing, sourceOut)
            } else {
                maxSourceOutByAsset[clip.assetID] = sourceOut
                referenceByAsset[clip.assetID] = clip.reference
                displayNameByAsset[clip.assetID] = clip.displayName
                orderedAssetIDs.append(clip.assetID)
            }
        }
        var lines: [String] = []
        for assetID in orderedAssetIDs {
            let reference = referenceByAsset[assetID] ?? ""
            let name = displayNameByAsset[assetID] ?? assetID
            let duration = timebase.timeString(frame: max(1, maxSourceOutByAsset[assetID] ?? 1))
            lines.append(contentsOf: [
                #"    <asset id="\#(assetID)" name="\#(xmlAttribute(name))" uid="\#(xmlAttribute(reference))" start="0s" duration="\#(duration)" hasVideo="1" hasAudio="1" format="r1">"#,
                #"      <media-rep kind="original-media" src="\#(xmlAttribute(reference))"/>"#,
                #"    </asset>"#
            ])
        }
        return lines
    }

    private nonisolated static func multiclipSpineElements(
        clips: [ResolvedMulticlipClip],
        sequenceDurationFrames: Int
    ) -> [SpineElement] {
        var elements: [SpineElement] = []
        var cursor = 0
        for clip in clips {
            let start = max(clip.startFrame, cursor)
            if start > cursor {
                elements.append(SpineElement(
                    kind: .gap,
                    seqStartFrame: cursor,
                    sourceStartFrame: 0,
                    durationFrames: start - cursor,
                    assetID: "",
                    displayName: ""
                ))
            }
            let end = clip.startFrame + clip.durationFrames
            guard end > start else { continue }
            // If a clip was shifted forward to avoid overlap, advance the source
            // origin by the same amount so the frame stays in sync.
            let sourceStartFrame = clip.sourceStartFrame + (start - clip.startFrame)
            elements.append(SpineElement(
                kind: .clip,
                seqStartFrame: start,
                sourceStartFrame: sourceStartFrame,
                durationFrames: end - start,
                assetID: clip.assetID,
                displayName: clip.displayName
            ))
            cursor = end
        }
        if cursor < sequenceDurationFrames {
            elements.append(SpineElement(
                kind: .gap,
                seqStartFrame: cursor,
                sourceStartFrame: 0,
                durationFrames: sequenceDurationFrames - cursor,
                assetID: "",
                displayName: ""
            ))
        }
        if elements.isEmpty {
            elements.append(SpineElement(
                kind: .gap,
                seqStartFrame: 0,
                sourceStartFrame: 0,
                durationFrames: max(1, sequenceDurationFrames),
                assetID: "",
                displayName: ""
            ))
        }
        return elements
    }

    /// Emits one subtitle spine entry — a styled `<title>` overlay or an editable
    /// `<caption>` track element — at the given base indent. The `.title` branch
    /// reproduces the proven output byte-for-byte (unchanged native-save behavior);
    /// `.caption` is the owner's Final Cut Pro editable-caption-track path.
    private nonisolated static func subtitleSpineLines(
        text: String,
        lane: Int,
        offset: String,
        duration: String,
        representation: FinalCutProjectExportSubtitleRepresentation,
        calibratedYStr: String,
        indent: String
    ) -> [String] {
        let name = xmlAttribute(text)
        let inner = xmlText(text)
        switch representation {
        case .title:
            return [
                #"\#(indent)<title ref="r3" lane="\#(lane)" offset="\#(offset)" duration="\#(duration)" name="\#(name)">"#,
                #"\#(indent)  <param name="Position" key="9999/999166631/999166633/1/100/101" value="0 \#(calibratedYStr)"/>"#,
                #"\#(indent)  <text>"#,
                #"\#(indent)    <text-style ref="ts1">\#(inner)</text-style>"#,
                #"\#(indent)  </text>"#,
                #"\#(indent)</title>"#
            ]
        case .caption(let format, let languageCode):
            let role = xmlAttribute(format.roleString(languageCode: languageCode))
            return [
                #"\#(indent)<caption lane="\#(lane)" offset="\#(offset)" duration="\#(duration)" name="\#(name)" role="\#(role)">"#,
                #"\#(indent)  <text placement="bottom">"#,
                #"\#(indent)    <text-style ref="ts1">\#(inner)</text-style>"#,
                #"\#(indent)  </text>"#,
                #"\#(indent)</caption>"#
            ]
        }
    }

    private nonisolated static func multiclipSpineLines(
        elements: [SpineElement],
        placements: [CaptionPlacement],
        timebase: FinalCutProjectTimebase,
        calibratedYStr: String,
        subtitleRepresentation: FinalCutProjectExportSubtitleRepresentation,
        decorLayout: DecorClipLayout
    ) -> [String] {
        var lines: [String] = []
        for element in elements {
            let offsetString = timebase.timeString(frame: element.seqStartFrame)
            let durationString = timebase.timeString(frame: element.durationFrames)
            // Owner decisions (2026-07-09, item #3): a subtitle straddling a cut
            // boundary is SPLIT at the cut — each spine element renders only its
            // intersection with the subtitle, so a spanning subtitle becomes one
            // title per side, each clipped to the boundary. Fully-outside → not
            // emitted. (The old start-containment filter handed the FULL duration
            // to the element containing the start, overflowing past the cut.)
            let titles: [(placement: CaptionPlacement, startFrame: Int, endFrame: Int)] =
                placements.compactMap { placement in
                    let start = max(placement.startFrame, element.seqStartFrame)
                    let end = min(placement.endFrame, element.seqEndFrame)
                    guard end > start else { return nil }
                    return (placement, start, end)
                }
            let openTag: String
            let closeTag: String
            switch element.kind {
            case .clip:
                let startString = timebase.timeString(frame: element.sourceStartFrame)
                openTag = #"            <asset-clip ref="\#(element.assetID)" offset="\#(offsetString)" name="\#(xmlAttribute(element.displayName))" start="\#(startString)" duration="\#(durationString)">"#
                closeTag = #"            </asset-clip>"#
            case .gap:
                openTag = #"            <gap name="FINALiER Timeline" offset="\#(offsetString)" start="0s" duration="\#(durationString)">"#
                closeTag = #"            </gap>"#
            }
            lines.append(openTag)
            for title in titles {
                let placement = title.placement
                // A nested <title>'s offset is parent-local: measured from the
                // containing element's own start on the timeline, NOT the source
                // in-point — `clippedStart − element.seqStart`, matching the proven
                // single-clip path. Duration uses the boundary-clipped range.
                let localStartFrame = max(0, title.startFrame - element.seqStartFrame)
                lines.append(contentsOf: subtitleSpineLines(
                    text: placement.subtitle.text,
                    lane: placement.lane,
                    offset: timebase.timeString(frame: localStartFrame),
                    duration: timebase.timeString(frame: title.endFrame - title.startFrame),
                    representation: subtitleRepresentation,
                    calibratedYStr: calibratedYStr,
                    indent: "              "
                ))
            }
            lines.append(contentsOf: decorSpineLines(
                decorLayout,
                parentStartFrame: element.seqStartFrame,
                parentEndFrame: element.seqEndFrame,
                timebase: timebase,
                indent: "              "
            ))
            lines.append(closeTag)
        }
        return lines
    }

    /// Emits standard FCPXML transition story elements between adjacent clips.
    /// Captions are assigned to the left clip through the displayed edit point
    /// and to the right clip after it, so a crossing caption never renders twice
    /// during the overlap.
    private nonisolated static func transitionAwareMulticlipSpineLines(
        clips: [ResolvedMulticlipClip],
        overlaps: [NLEClipTransitionOverlap],
        placements: [CaptionPlacement],
        timebase: FinalCutProjectTimebase,
        calibratedYStr: String,
        subtitleRepresentation: FinalCutProjectExportSubtitleRepresentation,
        videoEffectResourceIDByKind: [NLEClipTransition.Kind: String],
        audioEffectResourceID: String?,
        decorLayout: DecorClipLayout
    ) -> [String] {
        let incomingByClipID = Dictionary(
            uniqueKeysWithValues: overlaps.map { ($0.transition.rightClipID, $0) }
        )
        let outgoingByClipID = Dictionary(
            uniqueKeysWithValues: overlaps.map { ($0.transition.leftClipID, $0) }
        )
        var lines: [String] = []
        for clip in clips {
            let offset = timebase.timeString(frame: clip.startFrame)
            let sourceStart = timebase.timeString(frame: clip.sourceStartFrame)
            let duration = timebase.timeString(frame: clip.durationFrames)
            lines.append(
                #"            <asset-clip ref="\#(clip.assetID)" offset="\#(offset)" name="\#(xmlAttribute(clip.displayName))" start="\#(sourceStart)" duration="\#(duration)">"#
            )

            let responsibleStart = incomingByClipID[clip.stableClipID]?.editPointFrame
                ?? clip.startFrame
            let responsibleEnd = outgoingByClipID[clip.stableClipID]?.editPointFrame
                ?? clip.endFrame
            for placement in placements {
                let start = max(placement.startFrame, responsibleStart)
                let end = min(placement.endFrame, responsibleEnd)
                guard end > start else { continue }
                lines.append(contentsOf: subtitleSpineLines(
                    text: placement.subtitle.text,
                    lane: placement.lane,
                    offset: timebase.timeString(frame: max(0, start - clip.startFrame)),
                    duration: timebase.timeString(frame: end - start),
                    representation: subtitleRepresentation,
                    calibratedYStr: calibratedYStr,
                    indent: "              "
                ))
            }
            // Same responsibility window as the captions, offsets local to this clip.
            lines.append(contentsOf: decorSpineLines(
                decorLayout,
                parentStartFrame: clip.startFrame,
                windowStartFrame: responsibleStart,
                windowEndFrame: responsibleEnd,
                timebase: timebase,
                indent: "              "
            ))
            lines.append(#"            </asset-clip>"#)

            if let overlap = outgoingByClipID[clip.stableClipID] {
                let transitionOffset = timebase.timeString(frame: overlap.timelineStartFrame)
                let transitionDuration = timebase.timeString(frame: overlap.durationFrames)
                // Every projected overlap is written. An effect without a
                // justified Final Cut Pro mapping uses the Cross Dissolve
                // substitute, which the export result reports to the user.
                guard let effect = NLEClipTransitionFCPXMLCodec
                    .exportedVideoEffect(for: overlap.transition.kind)?.effect,
                let videoEffectResourceID =
                    videoEffectResourceIDByKind[overlap.transition.kind] else {
                    continue
                }
                lines.append(
                    #"            <transition name="\#(xmlAttribute(effect.name))" offset="\#(transitionOffset)" duration="\#(transitionDuration)">"#
                )
                lines.append(
                    #"              <filter-video ref="\#(videoEffectResourceID)" name="\#(xmlAttribute(effect.name))"/>"#
                )
                if NLEClipTransitionFCPXMLCodec.exportsEqualPowerAudio(
                    for: overlap.transition
                ),
                   let audioEffectResourceID {
                    lines.append(
                        #"              <filter-audio ref="\#(audioEffectResourceID)" name="\#(NLEClipTransitionFCPXMLCodec.audioCrossfadeName)"/>"#
                    )
                }
                lines.append(#"            </transition>"#)
            }
        }
        return lines
    }

    // MARK: - Decoration (FCPEMO1214)

    /// Formats and assets of the emoticon clips; empty without decoration.
    private nonisolated static func decorResourceLines(
        _ layout: DecorClipLayout,
        timebase: FinalCutProjectTimebase
    ) -> [String] {
        var lines: [String] = []
        for format in layout.formats {
            if format.isMovie {
                lines.append(
                    #"    <format id="\#(format.id)" frameDuration="\#(timebase.frameDurationString)" width="\#(format.width)" height="\#(format.height)"/>"#
                )
            } else {
                lines.append(
                    #"    <format id="\#(format.id)" name="FFVideoFormatRateUndefined" width="\#(format.width)" height="\#(format.height)"/>"#
                )
            }
        }
        for (index, item) in layout.items.enumerated() {
            // No `uid`: Final Cut matches assets across imports by uid, and the
            // same file name in two projects is not the same sticker.
            let reference = "Media/" + relativeMediaPathComponent(item.mediaFilename)
            let duration = item.form == .movie ? timebase.timeString(frame: item.durationFrames) : "0s"
            lines.append(contentsOf: [
                #"    <asset id="\#(layout.assetIDs[index])" name="\#(xmlAttribute(item.name))" start="0s" duration="\#(duration)" hasVideo="1" format="\#(layout.formatIDs[index])" videoSources="1">"#,
                #"      <media-rep kind="original-media" src="\#(xmlAttribute(reference))"/>"#,
                #"    </asset>"#
            ])
        }
        return lines
    }

    /// Anchored emoticon clips inside one spine element. Each item is clipped to
    /// the window the element is responsible for, like the subtitles; `offset`
    /// is local to the element and `start` is the item's own time, so a split
    /// item keeps its keyframes in place.
    private nonisolated static func decorSpineLines(
        _ layout: DecorClipLayout,
        parentStartFrame: Int,
        parentEndFrame: Int? = nil,
        windowStartFrame: Int? = nil,
        windowEndFrame: Int? = nil,
        timebase: FinalCutProjectTimebase,
        indent: String
    ) -> [String] {
        guard !layout.items.isEmpty else { return [] }
        let windowStart = windowStartFrame ?? parentStartFrame
        let windowEnd = windowEndFrame ?? parentEndFrame ?? Int.max
        var lines: [String] = []
        for (index, item) in layout.items.enumerated() {
            let start = max(item.startFrame, windowStart)
            let end = min(item.endFrameExclusive, windowEnd)
            guard end > start else { continue }
            let offset = timebase.timeString(frame: max(0, start - parentStartFrame))
            let localStart = timebase.timeString(frame: start - item.startFrame)
            let duration = timebase.timeString(frame: end - start)
            let lane = layout.laneBase + item.lane
            let keyframes = item.keyframes
            let position = "\(fcpxmlNumber(item.positionX)) \(fcpxmlNumber(item.positionY))"
            lines.append(
                #"\#(indent)<video ref="\#(layout.assetIDs[index])" lane="\#(lane)" offset="\#(offset)" start="\#(localStart)" duration="\#(duration)" name="\#(xmlAttribute(item.name))" role="\#(FinalCutProjectExport.emoticonRole)">"#
            )
            lines.append(#"\#(indent)  <adjust-conform type="none"/>"#)
            let transformParams = [
                decorParamLines("position", keyframes.position, timebase: timebase, indent: indent + "    "),
                decorParamLines("scale", keyframes.scale.map {
                    FinalCutDecorKeyframe(frame: $0.frame, values: [$0.values[0], $0.values[0]])
                }, timebase: timebase, indent: indent + "    "),
                decorParamLines("rotation", keyframes.rotation, timebase: timebase, indent: indent + "    ")
            ].flatMap { $0 }
            let transformOpen = #"\#(indent)  <adjust-transform position="\#(position)" scale="1 1" rotation="\#(fcpxmlNumber(item.rotation))""#
            if transformParams.isEmpty {
                lines.append(transformOpen + "/>")
            } else {
                lines.append(transformOpen + ">")
                lines.append(contentsOf: transformParams)
                lines.append(#"\#(indent)  </adjust-transform>"#)
            }
            let blendParams = decorParamLines("amount", keyframes.opacity, timebase: timebase, indent: indent + "    ")
            let blendOpen = #"\#(indent)  <adjust-blend amount="\#(fcpxmlNumber(item.opacity))""#
            if blendParams.isEmpty {
                lines.append(blendOpen + "/>")
            } else {
                lines.append(blendOpen + ">")
                lines.append(contentsOf: blendParams)
                lines.append(#"\#(indent)  </adjust-blend>"#)
            }
            lines.append(#"\#(indent)</video>"#)
        }
        return lines
    }

    private nonisolated static func decorParamLines(
        _ name: String,
        _ keyframes: [FinalCutDecorKeyframe],
        timebase: FinalCutProjectTimebase,
        indent: String
    ) -> [String] {
        guard !keyframes.isEmpty else { return [] }
        var lines = [
            #"\#(indent)<param name="\#(name)">"#,
            #"\#(indent)  <keyframeAnimation>"#
        ]
        for keyframe in keyframes {
            let value = keyframe.values.map(fcpxmlNumber).joined(separator: " ")
            lines.append(
                #"\#(indent)    <keyframe time="\#(timebase.timeString(frame: keyframe.frame))" value="\#(value)" interp="linear" curve="linear"/>"#
            )
        }
        lines.append(contentsOf: [
            #"\#(indent)  </keyframeAnimation>"#,
            #"\#(indent)</param>"#
        ])
        return lines
    }

    /// Role of every emoticon clip, so Final Cut shows, hides and exports them
    /// apart from the subtitles.
    nonisolated static let emoticonRole = "Emoticons"

    /// Up to four decimals, no trailing zeros, never "-0".
    nonisolated static func fcpxmlNumber(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let rounded = (value * 10_000).rounded() / 10_000
        if rounded == 0 { return "0" }
        var text = String(format: "%.4f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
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

private nonisolated struct CaptionPlacement {
    let subtitle: SubtitleSegment
    let lane: Int
    let startFrame: Int
    let endFrame: Int
}

/// Resource IDs and lane base of the emoticon clips of one FCPXML.
private nonisolated struct DecorClipLayout {
    struct Format: Equatable {
        let id: String
        let isMovie: Bool
        let width: Int
        let height: Int
    }

    let items: [FinalCutDecorExportItem]
    let laneBase: Int
    let assetIDs: [String]
    let formatIDs: [String]
    let formats: [Format]

    init(items: [FinalCutDecorExportItem], laneBase: Int) {
        self.items = items
        self.laneBase = laneBase
        var formats: [Format] = []
        var formatIDs: [String] = []
        for item in items {
            let isMovie = item.form == .movie
            if let existing = formats.first(where: {
                $0.isMovie == isMovie && $0.width == item.mediaWidth && $0.height == item.mediaHeight
            }) {
                formatIDs.append(existing.id)
            } else {
                let format = Format(
                    id: "emf\(formats.count + 1)", isMovie: isMovie,
                    width: item.mediaWidth, height: item.mediaHeight)
                formats.append(format)
                formatIDs.append(format.id)
            }
        }
        self.formats = formats
        self.formatIDs = formatIDs
        assetIDs = items.indices.map { "em\($0 + 1)" }
    }
}

private nonisolated struct ResolvedMulticlipClip {
    let stableClipID: String
    let assetID: String
    let reference: String
    let displayName: String
    let startFrame: Int
    let sourceStartFrame: Int
    let durationFrames: Int

    var endFrame: Int { startFrame + durationFrames }

    func replacingStartFrame(_ startFrame: Int) -> Self {
        Self(
            stableClipID: stableClipID,
            assetID: assetID,
            reference: reference,
            displayName: displayName,
            startFrame: startFrame,
            sourceStartFrame: sourceStartFrame,
            durationFrames: durationFrames
        )
    }
}

private nonisolated struct ResolvedMulticlipTimeline {
    let clips: [ResolvedMulticlipClip]
    let overlaps: [NLEClipTransitionOverlap]
    let totalFrames: Int
}

private nonisolated struct SpineElement {
    enum Kind {
        case clip
        case gap
    }

    let kind: Kind
    let seqStartFrame: Int
    let sourceStartFrame: Int
    let durationFrames: Int
    let assetID: String
    let displayName: String

    var seqEndFrame: Int { seqStartFrame + durationFrames }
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
