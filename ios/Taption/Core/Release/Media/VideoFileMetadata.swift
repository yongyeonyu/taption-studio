import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation

nonisolated struct VideoFileExtendedMetadata: Equatable {
    var fileSizeBytes: Int64?
    var container: String?
    var codec: String?
    var bitrate: Int?
    var audioSummary: String?
    var audioFormat: String?
    var audioSampleRate: Double?
    var audioBitDepth: Int?
    var audioChannels: Int?
    var audioBitrate: Int?
    var recordedDate: String?
    var modifiedDate: String?
    var createdDate: String?
    var importedDate: String?
    var cameraSummary: String?
    var locationSummary: String?
    var colorPrimaries: String?
    var transferFunction: String?
    var yCbCrMatrix: String?
    var chromaSubsampling: String?
    var pixelFormat: String?
    var hdrSummary: String?
    /// Coded luma bit depth read from the codec configuration record. Feeds the
    /// derived pixel-format label and the SDR determination.
    var videoBitDepth: Int?
    /// `0` means the source really has no audio track, `nil` means not resolved
    /// yet. The 영상 정보 popup drops the per-field audio rows for `0` instead of
    /// printing "Information not available" six times.
    var audioTrackCount: Int?
    /// True only for the stage-1 ("core") snapshot: the supplement load is still
    /// running, so a missing value is "loading", not "the file lacks it".
    var isAwaitingSupplement: Bool = false

    static let empty = VideoFileExtendedMetadata()

    /// How many display fields this read actually answered. The 영상 정보
    /// diagnostic row reports it per source so a device log proves whether a
    /// source was read or only requested.
    var resolvedFieldCount: Int {
        let textFields: [String?] = [
            container, codec, audioSummary, audioFormat, recordedDate, modifiedDate,
            createdDate, importedDate, cameraSummary, locationSummary, colorPrimaries,
            transferFunction, yCbCrMatrix, chromaSubsampling, pixelFormat, hdrSummary
        ]
        let numericFields: [Bool] = [
            fileSizeBytes != nil, bitrate != nil, audioSampleRate != nil,
            audioBitDepth != nil, audioChannels != nil, audioBitrate != nil,
            videoBitDepth != nil, audioTrackCount != nil
        ]
        return textFields.filter { ($0?.isEmpty == false) }.count
            + numericFields.filter { $0 }.count
    }
}

/// Exact coded chroma format and luma bit depth, read from the container's
/// codec configuration record rather than guessed from a decoded buffer.
nonisolated struct VideoCodingParameters: Equatable, Sendable {
    var chromaSubsampling: String?
    var bitDepth: Int?
}

nonisolated enum VideoSourceTimecodeFormat: String, Equatable, Sendable {
    case nonDropFrame = "NDF"
    case dropFrame = "DF"
}

nonisolated struct VideoSourceTimecode: Equatable, Sendable {
    let startFrame: Int
    let format: VideoSourceTimecodeFormat

    static func parse(_ rawValue: String, fps: Double) -> VideoSourceTimecode? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let format: VideoSourceTimecodeFormat
        let normalized: String
        if trimmed.contains(";") {
            format = .dropFrame
            normalized = trimmed.replacingOccurrences(of: ";", with: ":")
        } else {
            format = .nonDropFrame
            normalized = trimmed
        }

        let parts = normalized.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4,
              let hours = Int(parts[0]),
              let minutes = Int(parts[1]),
              let seconds = Int(parts[2]),
              let frames = Int(parts[3]),
              minutes >= 0, minutes < 60,
              seconds >= 0, seconds < 60,
              frames >= 0 else {
            return nil
        }

        let nominalFPS = max(1, Int(FrameTimeQuantizer.normalizeFPS(fps).rounded()))
        guard frames < nominalFPS else { return nil }

        let totalMinutes = hours * 60 + minutes
        var startFrame = ((hours * 3600) + (minutes * 60) + seconds) * nominalFPS + frames
        if format == .dropFrame {
            let dropFrames = max(1, Int((Double(nominalFPS) * 0.0666666667).rounded()))
            startFrame -= dropFrames * (totalMinutes - totalMinutes / 10)
        }

        return VideoSourceTimecode(
            startFrame: max(0, startFrame),
            format: format
        )
    }

    static func fromTimecodeTrackFrameNumber(
        _ rawStartFrame: Int32,
        timecodeNominalFPS: Int,
        videoFPS: Double,
        isDropFrame: Bool
    ) -> VideoSourceTimecode? {
        guard timecodeNominalFPS > 0 else { return nil }
        guard let timecodeString = timecodeString(
            fromRawStartFrame: rawStartFrame,
            nominalFPS: timecodeNominalFPS,
            isDropFrame: isDropFrame
        ) else {
            return nil
        }
        return parse(timecodeString, fps: videoFPS)
    }

    private static func timecodeString(
        fromRawStartFrame rawStartFrame: Int32,
        nominalFPS: Int,
        isDropFrame: Bool
    ) -> String? {
        let clampedFrame = max(Int(rawStartFrame), 0)
        let frameCount: Int
        if isDropFrame {
            let dropFrames = max(1, Int((Double(nominalFPS) * 0.0666666667).rounded()))
            let framesPerHour = nominalFPS * 60 * 60
            let framesPer24Hours = framesPerHour * 24
            let framesPer10Minutes = (nominalFPS * 60 * 10) - (dropFrames * 9)
            let framesPerMinute = (nominalFPS * 60) - dropFrames

            guard framesPer10Minutes > 0, framesPerMinute > 0, framesPer24Hours > 0 else {
                return nil
            }

            let rawFrameNumber = clampedFrame % framesPer24Hours
            let tenMinuteChunks = rawFrameNumber / framesPer10Minutes
            let framesIntoChunk = rawFrameNumber % framesPer10Minutes
            var frameNumber = rawFrameNumber + (dropFrames * 9 * tenMinuteChunks)
            if framesIntoChunk > dropFrames {
                frameNumber += dropFrames * ((framesIntoChunk - dropFrames) / framesPerMinute)
            }
            frameCount = frameNumber
        } else {
            frameCount = clampedFrame
        }

        let hours = frameCount / (nominalFPS * 3600)
        let minutes = (frameCount / (nominalFPS * 60)) % 60
        let seconds = (frameCount / nominalFPS) % 60
        let frames = frameCount % nominalFPS
        let separator = isDropFrame ? ";" : ":"
        return String(format: "%02d:%02d:%02d%@%02d", hours, minutes, seconds, separator, frames)
    }
}

/// Per-stage wall-clock timing for one `VideoFileMetadata` staged load.
/// Emitted through the `media_metadata_load_stage` automation event so a
/// device log can name the exact AVFoundation call that dominates a slow
/// media open (build-538 photos open: an 11.6 s uninstrumented gap).
nonisolated struct VideoFileMetadataStageTiming: Equatable, Sendable {
    let stage: String
    let elapsedMilliseconds: Int
}

/// Stage-1 ("core") result: the only values the timeline grid needs.
/// `metadata.details` is `.empty` and `sourceTimecode` is `nil` until the
/// supplement load lands.
nonisolated struct VideoFileCoreMetadataLoadResult {
    let metadata: VideoFileMetadata
    let hasVideoTrack: Bool
    let timings: [VideoFileMetadataStageTiming]
}

/// Stage-2 ("supplement") result: display/log-only extended metadata.
nonisolated struct VideoFileSupplementalMetadataLoadResult {
    let details: VideoFileExtendedMetadata
    let sourceTimecode: VideoSourceTimecode?
    let timings: [VideoFileMetadataStageTiming]
}

// `nonisolated` on purpose (matches the sibling types above): the project
// builds with SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor, which used to pin this
// whole serial metadata sweep — every AVFoundation await resumption plus the
// synchronous AVAssetReader timecode scan below — onto the main actor. Media
// opens run it from a detached task now; nothing here touches UI state.
nonisolated struct VideoFileMetadata: Equatable {
    let duration: TimeInterval
    let fps: Double
    let resolution: CGSize
    let details: VideoFileExtendedMetadata
    let sourceTimecode: VideoSourceTimecode?

    static let empty = VideoFileMetadata(
        duration: 0,
        fps: 30,
        resolution: .zero,
        details: .empty,
        sourceTimecode: nil
    )

    static func load(from url: URL) async -> VideoFileMetadata {
        let asset = CameraProxyVideoAsset.make(url: url)
        return await load(from: asset)
    }

    /// Combined load, now composed from the two staged loads. Output is
    /// byte-identical to the historical monolithic implementation: the same
    /// AVFoundation properties feed the same math in the same fallback order.
    static func load(from asset: AVAsset) async -> VideoFileMetadata {
        let core = await loadCore(from: asset)
        let supplement = await loadSupplement(
            from: asset,
            fps: core.metadata.fps,
            hasVideoTrack: core.hasVideoTrack
        )
        return VideoFileMetadata(
            duration: core.metadata.duration,
            fps: core.metadata.fps,
            resolution: core.metadata.resolution,
            details: supplement.details,
            sourceTimecode: supplement.sourceTimecode
        )
    }

    /// Stage 1 — timeline-critical values only (duration, fps, resolution).
    /// EXACT, never an estimate: duration and nominal frame rate come from the
    /// same AVFoundation properties the combined `load` always used, so
    /// frame-identity consumers (`FrameClockSync.frameCount`, NLE clip
    /// `mediaFrameCount`, `NLEWaveformSourceIdentity`, subtitle/clip frame
    /// sidecars) observe identical numbers — the split only moves the
    /// display-oriented metadata off the timeline's critical path.
    static func loadCore(from asset: AVAsset) async -> VideoFileCoreMetadataLoadResult {
        var timings: [VideoFileMetadataStageTiming] = []
        var stageStartedAt = ProcessInfo.processInfo.systemUptime
        let loaded = try? await asset.load(.duration, .tracks)
        appendStageTiming("core_asset_properties", since: &stageStartedAt, into: &timings)
        let durationValue = loaded?.0 ?? .zero
        let duration = max(FrameTimeQuantizer.seconds(from: durationValue), 0)
        let videoTracks = (loaded?.1 ?? []).filter { $0.mediaType == .video }
        var pendingDetails = VideoFileExtendedMetadata.empty
        pendingDetails.isAwaitingSupplement = true

        guard let track = videoTracks.first else {
            return VideoFileCoreMetadataLoadResult(
                metadata: VideoFileMetadata(
                    duration: duration,
                    fps: 30,
                    resolution: .zero,
                    details: pendingDetails,
                    sourceTimecode: nil
                ),
                hasVideoTrack: false,
                timings: timings
            )
        }

        // `.formatDescriptions` rides along in the track load the core stage
        // already performs (no extra AVFoundation round trip). Owner (build 37,
        // iPhone): 영상 정보 could open before the deferred supplement landed and
        // the Video Codec row then read "Information unknown". Container and
        // codec are cheap and identity-stable, so they publish with stage 1 and
        // the supplement below re-applies the identical values.
        let trackLoaded = try? await track.load(
            .naturalSize,
            .preferredTransform,
            .nominalFrameRate,
            .formatDescriptions
        )
        appendStageTiming("core_video_track_properties", since: &stageStartedAt, into: &timings)
        let naturalSize = trackLoaded?.0 ?? .zero
        let preferredTransform = trackLoaded?.1 ?? .identity
        let nominalFrameRate = trackLoaded?.2 ?? 30
        let fps = max(Double(nominalFrameRate), 1)
        let transformedSize = naturalSize.applying(preferredTransform)
        var coreDetails = pendingDetails
        coreDetails.container = containerLabel(for: (asset as? AVURLAsset)?.url)
        if let formatDescription = trackLoaded?.3.first {
            applyVideoFormatDetails(from: formatDescription, into: &coreDetails)
        }
        return VideoFileCoreMetadataLoadResult(
            metadata: VideoFileMetadata(
                duration: duration,
                fps: fps,
                resolution: CGSize(
                    width: abs(transformedSize.width),
                    height: abs(transformedSize.height)
                ),
                details: coreDetails,
                sourceTimecode: nil
            ),
            hasVideoTrack: true,
            timings: timings
        )
    }

    /// Stage 2 — display/log-only extended metadata (container, codec, audio
    /// summary, camera/location, recorded dates, source timecode). Runs the
    /// exact code the combined `load` always ran, just off the timeline's
    /// critical path. `fps`/`hasVideoTrack` come from the stage-1 result so
    /// timecode parsing sees the same frame rate as before the split.
    static func loadSupplement(
        from asset: AVAsset,
        fps: Double,
        hasVideoTrack: Bool
    ) async -> VideoFileSupplementalMetadataLoadResult {
        var timings: [VideoFileMetadataStageTiming] = []
        var stageStartedAt = ProcessInfo.processInfo.systemUptime
        let sourceURL = (asset as? AVURLAsset)?.url
        // `.creationDate` rides along in the same load (no extra round trip).
        // Containers that keep the recording time in `mvhd`/`udta` only surface
        // it through this synthesized item, so the Recording Date row fills for
        // files whose `commonMetadata` carries no creation tag.
        let loaded = try? await asset.load(
            .commonMetadata,
            .availableMetadataFormats,
            .tracks,
            .creationDate
        )
        let commonMetadata = loaded?.0 ?? []
        let availableMetadataFormats = loaded?.1 ?? []
        let formatMetadata = await metadataItems(for: availableMetadataFormats, in: asset)
        let assetMetadata = commonMetadata + formatMetadata
        appendStageTiming("supplement_metadata_items", since: &stageStartedAt, into: &timings)
        let assetTracks = loaded?.2 ?? []
        let assetCreationDate = loaded?.3 ?? nil
        let videoTracks = assetTracks.filter { $0.mediaType == .video }
        let audioTracks = assetTracks.filter { $0.mediaType == .audio }
        let details = await loadDetails(
            from: videoTracks.first,
            audioTracks: audioTracks,
            sourceURL: sourceURL,
            assetMetadata: assetMetadata,
            assetCreationDate: assetCreationDate
        )
        appendStageTiming("supplement_details", since: &stageStartedAt, into: &timings)

        guard hasVideoTrack else {
            return VideoFileSupplementalMetadataLoadResult(
                details: details,
                sourceTimecode: nil,
                timings: timings
            )
        }

        let metadataSourceTimecode = await sourceTimecode(from: assetMetadata, fps: fps)
        let trackSourceTimecode: VideoSourceTimecode?
        if metadataSourceTimecode == nil {
            trackSourceTimecode = await sourceTimecode(
                fromTimecodeTracks: assetTracks,
                in: asset,
                videoFPS: fps
            )
        } else {
            trackSourceTimecode = nil
        }
        appendStageTiming("supplement_source_timecode", since: &stageStartedAt, into: &timings)
        return VideoFileSupplementalMetadataLoadResult(
            details: details,
            sourceTimecode: metadataSourceTimecode ?? trackSourceTimecode,
            timings: timings
        )
    }

    private static func appendStageTiming(
        _ stage: String,
        since stageStartedAt: inout TimeInterval,
        into timings: inout [VideoFileMetadataStageTiming]
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        timings.append(
            VideoFileMetadataStageTiming(
                stage: stage,
                elapsedMilliseconds: max(0, Int(((now - stageStartedAt) * 1000).rounded()))
            )
        )
        stageStartedAt = now
    }

    private static func loadDetails(
        from videoTrack: AVAssetTrack?,
        audioTracks: [AVAssetTrack],
        sourceURL: URL?,
        assetMetadata: [AVMetadataItem],
        assetCreationDate: AVMetadataItem?
    ) async -> VideoFileExtendedMetadata {
        var details = VideoFileExtendedMetadata.empty
        details.container = containerLabel(for: sourceURL)
        let audioDetails = await audioTrackDetails(for: audioTracks)
        details.audioTrackCount = audioTracks.count
        details.audioSummary = audioDetails.summary
        details.audioFormat = audioDetails.format
        details.audioSampleRate = audioDetails.sampleRate
        details.audioBitDepth = audioDetails.bitDepth
        details.audioChannels = audioDetails.channels
        details.audioBitrate = audioDetails.bitrate
        details.recordedDate = await recordedDateLabel(
            from: assetMetadata,
            assetCreationDate: assetCreationDate
        )
        let fileDates = fileTimestampDetails(for: sourceURL)
        details.fileSizeBytes = fileDates.fileSizeBytes
        details.modifiedDate = fileDates.modified
        details.createdDate = fileDates.created
        details.importedDate = fileDates.imported
        details.cameraSummary = await cameraSummary(from: assetMetadata)
        details.locationSummary = await locationSummary(from: assetMetadata)

        guard let videoTrack else {
            return details
        }

        let videoTrackLoaded = try? await videoTrack.load(.estimatedDataRate, .formatDescriptions)
        let estimatedBitRate = videoTrackLoaded?.0 ?? 0
        // `isFinite` is not redundant with `> 0`: NaN fails the comparison but
        // +infinity passes it, and `Int(infinity.rounded())` traps. A track that
        // reports an unbounded rate would crash the metadata panel.
        if estimatedBitRate.isFinite, estimatedBitRate > 0 {
            details.bitrate = Int(estimatedBitRate.rounded())
        }

        let formatDescriptions = videoTrackLoaded?.1 ?? []
        guard let formatDescription = formatDescriptions.first else {
            return details
        }

        applyVideoFormatDetails(from: formatDescription, into: &details)
        return details
    }

    /// Everything one video format description can answer on its own.
    /// Stage 1 and stage 2 share it, so codec, colour, chroma, pixel format and
    /// HDR publish with the first (cheap) load instead of reading
    /// "Information not available" until the supplement lands.
    private static func applyVideoFormatDetails(
        from formatDescription: CMFormatDescription,
        into details: inout VideoFileExtendedMetadata
    ) {
        let extensions = CMFormatDescriptionGetExtensions(formatDescription) as NSDictionary?
        let formatName = stringValue(forExtensionKey: kCMFormatDescriptionExtension_FormatName, in: extensions)
        details.codec = codecLabel(
            codecType: CMFormatDescriptionGetMediaSubType(formatDescription),
            formatName: formatName
        )
        details.colorPrimaries = mappedColorPrimaries(
            stringValue(forExtensionKey: kCMFormatDescriptionExtension_ColorPrimaries, in: extensions)
        )
        details.transferFunction = mappedTransferFunction(
            stringValue(forExtensionKey: kCMFormatDescriptionExtension_TransferFunction, in: extensions)
        )
        details.yCbCrMatrix = mappedYCbCrMatrix(
            stringValue(forExtensionKey: kCMFormatDescriptionExtension_YCbCrMatrix, in: extensions),
            fullRange: boolValue(forExtensionKey: kCMFormatDescriptionExtension_FullRangeVideo, in: extensions)
        )
        let coding = codingParameters(from: extensions)
        details.videoBitDepth = coding.bitDepth
        details.chromaSubsampling = mappedChromaSubsampling(
            stringValue(forExtensionKey: kCVImageBufferChromaSubsamplingKey, in: extensions)
        ) ?? coding.chromaSubsampling
        details.pixelFormat = pixelFormatLabel(
            pixelFormatType: numberValue(forExtensionKey: kCVPixelBufferPixelFormatTypeKey, in: extensions),
            chromaSubsampling: details.chromaSubsampling,
            bitDepth: coding.bitDepth
        )
        details.hdrSummary = hdrSummary(
            transferFunction: details.transferFunction,
            codec: details.codec,
            colorPrimaries: details.colorPrimaries,
            bitDepth: coding.bitDepth
        )
    }

    private static func containerLabel(for sourceURL: URL?) -> String? {
        guard let sourceURL else { return nil }
        let ext = sourceURL.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ext.isEmpty else { return nil }
        return ext.uppercased()
    }

    private static func audioTrackDetails(for tracks: [AVAssetTrack]) async -> AudioTrackDetails {
        guard let firstTrack = tracks.first else {
            return AudioTrackDetails(summary: AppUIStrings.videoInfoNoAudioTrackValue)
        }

        let audioTrackLoaded = try? await firstTrack.load(.formatDescriptions, .estimatedDataRate)
        let descriptions = audioTrackLoaded?.0 ?? []
        let firstDescription = descriptions.first
        let formatText: String?
        if let firstDescription {
            formatText = codecLabel(
                codecType: CMFormatDescriptionGetMediaSubType(firstDescription),
                formatName: nil
            )
        } else {
            formatText = nil
        }

        var channels: Int?
        var sampleRate: Double?
        var bitDepth: Int?
        if let firstDescription,
           let audioDescription = CMAudioFormatDescriptionGetStreamBasicDescription(firstDescription) {
            let resolvedChannels = Int(audioDescription.pointee.mChannelsPerFrame)
            let resolvedSampleRate = audioDescription.pointee.mSampleRate
            let resolvedBitDepth = Int(audioDescription.pointee.mBitsPerChannel)
            if resolvedChannels > 0 {
                channels = resolvedChannels
            }
            if resolvedSampleRate > 0 {
                sampleRate = resolvedSampleRate
            }
            if resolvedBitDepth > 0 {
                bitDepth = resolvedBitDepth
            }
        }

        let estimatedAudioBitrate = audioTrackLoaded?.1 ?? 0
        // Same trap as the video rate above: `> 0` lets +infinity through.
        let bitrate = estimatedAudioBitrate.isFinite && estimatedAudioBitrate > 0
            ? Int(estimatedAudioBitrate.rounded())
            : nil

        var parts = ["\(tracks.count) track\(tracks.count == 1 ? "" : "s")"]
        if let formatText, !formatText.isEmpty {
            parts.append(formatText)
        }
        if let channels {
            parts.append("\(channels) ch")
        }
        if let sampleRate {
            parts.append(String(format: "%.1f kHz", sampleRate / 1000))
        }

        return AudioTrackDetails(
            summary: parts.joined(separator: " | "),
            format: formatText,
            sampleRate: sampleRate,
            bitDepth: bitDepth,
            channels: channels,
            bitrate: bitrate
        )
    }

    private static func fileTimestampDetails(for sourceURL: URL?) -> FileTimestampDetails {
        guard let sourceURL else {
            return FileTimestampDetails()
        }
        guard let resourceValues = try? sourceURL.resourceValues(forKeys: [
            .creationDateKey,
            .contentModificationDateKey,
            .addedToDirectoryDateKey,
            .fileSizeKey
        ]) else {
            return FileTimestampDetails()
        }

        let created = resourceValues.creationDate.map { metadataDateFormatter.string(from: $0) }
        let modified = resourceValues.contentModificationDate.map { metadataDateFormatter.string(from: $0) }
        let imported = (resourceValues.addedToDirectoryDate ?? resourceValues.creationDate).map {
            metadataDateFormatter.string(from: $0)
        }
        let fileSizeBytes = resourceValues.fileSize.map(Int64.init)
        return FileTimestampDetails(
            modified: modified,
            created: created,
            imported: imported,
            fileSizeBytes: fileSizeBytes
        )
    }

    // Keep format reads async; value readers below stay tag-filtered for responsive imports.
    private static func metadataItems(for formats: [AVMetadataFormat], in asset: AVAsset) async -> [AVMetadataItem] {
        var items: [AVMetadataItem] = []
        for format in formats {
            let formatItems = (try? await asset.loadMetadata(for: format)) ?? []
            items.append(contentsOf: formatItems)
        }
        return items
    }

    private static func recordedDateLabel(
        from metadataItems: [AVMetadataItem],
        assetCreationDate: AVMetadataItem?
    ) async -> String? {
        for item in metadataItems where matchesMetadataTag(item, kind: .creationDate) {
            if let date = try? await item.load(.dateValue) {
                return metadataDateFormatter.string(from: date)
            }
            if let text = await metadataTextValue(from: item) {
                return normalizedMetadataText(text)
            }
        }
        guard let assetCreationDate else { return nil }
        if let date = try? await assetCreationDate.load(.dateValue) {
            return metadataDateFormatter.string(from: date)
        }
        return await metadataTextValue(from: assetCreationDate)
    }

    private static func cameraSummary(from metadataItems: [AVMetadataItem]) async -> String? {
        var make: String?
        var model: String?
        var software: String?
        var lens: String?

        for item in metadataItems {
            if make == nil, matchesMetadataTag(item, kind: .make) {
                make = await metadataTextValue(from: item)
            }
            if model == nil, matchesMetadataTag(item, kind: .model) {
                model = await metadataTextValue(from: item)
            }
            if software == nil, matchesMetadataTag(item, kind: .software) {
                software = await metadataTextValue(from: item)
            }
            if lens == nil, matchesMetadataTag(item, kind: .lensModel) {
                lens = await metadataTextValue(from: item)
            }
        }

        let parts = [make, model, lens, software]
            .compactMap { normalizedMetadataText($0) }
            .reduce(into: [String]()) { uniqueParts, value in
                if uniqueParts.contains(value) == false {
                    uniqueParts.append(value)
                }
            }
        return parts.isEmpty ? nil : parts.joined(separator: " | ")
    }

    private static func locationSummary(from metadataItems: [AVMetadataItem]) async -> String? {
        for item in metadataItems where matchesMetadataTag(item, kind: .location) {
            if let text = await metadataTextValue(from: item) {
                return formattedLocationText(text)
            }
        }
        return nil
    }

    private static func sourceTimecode(
        from metadataItems: [AVMetadataItem],
        fps: Double
    ) async -> VideoSourceTimecode? {
        for item in metadataItems where matchesMetadataTag(item, kind: .timecode) {
            if let text = await metadataTextValue(from: item),
               let parsed = VideoSourceTimecode.parse(text, fps: fps) {
                return parsed
            }
        }

        for item in metadataItems {
            guard let text = await metadataTextValue(from: item),
                  let parsed = VideoSourceTimecode.parse(text, fps: fps) else {
                continue
            }
            return parsed
        }
        return nil
    }

    private static func sourceTimecode(
        fromTimecodeTracks assetTracks: [AVAssetTrack],
        in asset: AVAsset,
        videoFPS: Double
    ) async -> VideoSourceTimecode? {
        guard let timecodeTrack = assetTracks.first(where: { $0.mediaType.rawValue == "tmcd" }) else {
            return nil
        }
        let descriptions = (try? await timecodeTrack.load(.formatDescriptions)) ?? []
        guard let description = descriptions.first else {
            return nil
        }

        let timecodeNominalFPS = Int(CMTimeCodeFormatDescriptionGetFrameQuanta(description))
        guard timecodeNominalFPS > 0,
              let rawStartFrame = readTimecodeTrackStartFrame(in: asset, track: timecodeTrack) else {
            return nil
        }

        let timecodeFlags = CMTimeCodeFormatDescriptionGetTimeCodeFlags(description)
        let isDropFrame = (timecodeFlags & UInt32(kCMTimeCodeFlag_DropFrame)) != 0
        return VideoSourceTimecode.fromTimecodeTrackFrameNumber(
            rawStartFrame,
            timecodeNominalFPS: timecodeNominalFPS,
            videoFPS: videoFPS,
            isDropFrame: isDropFrame
        )
    }

    private static func readTimecodeTrackStartFrame(
        in asset: AVAsset,
        track: AVAssetTrack
    ) -> Int32? {
        guard let reader = try? AVAssetReader(asset: asset) else {
            return nil
        }

        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        guard reader.canAdd(output) else {
            return nil
        }
        reader.add(output)

        guard reader.startReading() else {
            return nil
        }

        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer),
                  let startFrame = timecodeFrameNumber(from: blockBuffer) else {
                continue
            }
            reader.cancelReading()
            return startFrame
        }

        return nil
    }

    private static func timecodeFrameNumber(from blockBuffer: CMBlockBuffer) -> Int32? {
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &totalLength,
            dataPointerOut: &dataPointer
        )
        guard status == kCMBlockBufferNoErr,
              totalLength >= 4,
              let dataPointer else {
            return nil
        }

        let bytes = dataPointer.withMemoryRebound(to: UInt8.self, capacity: 4) { pointer in
            [pointer[0], pointer[1], pointer[2], pointer[3]]
        }
        let rawValue = bytes.reduce(UInt32(0)) { partialResult, byte in
            (partialResult << 8) | UInt32(byte)
        }
        return Int32(bitPattern: rawValue)
    }

    private static func stringValue(forExtensionKey key: CFString, in extensions: NSDictionary?) -> String? {
        guard let value = extensionValue(for: key, in: extensions) else { return nil }
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    private static func numberValue(forExtensionKey key: CFString, in extensions: NSDictionary?) -> NSNumber? {
        extensionValue(for: key, in: extensions) as? NSNumber
    }

    private static func boolValue(forExtensionKey key: CFString, in extensions: NSDictionary?) -> Bool? {
        guard let value = extensionValue(for: key, in: extensions) else { return nil }
        if let bool = value as? Bool {
            return bool
        }
        if let number = value as? NSNumber {
            return number.boolValue
        }
        return nil
    }

    private static func extensionValue(for key: CFString, in extensions: NSDictionary?) -> Any? {
        guard let extensions else { return nil }
        return extensions[key] ?? extensions[key as String]
    }

    /// Single shared naming table (`MediaVideoCodecNaming`) so the 영상 정보 popup
    /// and the ingest codec probe can never disagree, and so an unmapped code
    /// still renders its four-character code instead of an empty row.
    private static func codecLabel(codecType: FourCharCode, formatName: String?) -> String {
        MediaVideoCodecNaming.displayName(
            fourCC: fourCharacterCode(codecType),
            formatName: formatName
        )
    }

    private static func mappedColorPrimaries(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        if rawValue == (kCVImageBufferColorPrimaries_ITU_R_709_2 as String) {
            return "BT.709"
        }
        if rawValue == (kCVImageBufferColorPrimaries_ITU_R_2020 as String) {
            return "BT.2020"
        }
        if rawValue == (kCVImageBufferColorPrimaries_P3_D65 as String) {
            return "P3-D65"
        }
        if rawValue == (kCVImageBufferColorPrimaries_DCI_P3 as String) {
            return "DCI-P3"
        }
        if rawValue == (kCVImageBufferColorPrimaries_SMPTE_C as String) {
            return "SMPTE-C"
        }
        return rawValue
    }

    private static func mappedTransferFunction(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        if rawValue == (kCVImageBufferTransferFunction_ITU_R_709_2 as String)
            || rawValue == (kCVImageBufferTransferFunction_ITU_R_2020 as String) {
            return "BT.709"
        }
        if rawValue == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String) {
            return "PQ (ST 2084)"
        }
        if rawValue == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String) {
            return "HLG"
        }
        if rawValue == (kCVImageBufferTransferFunction_sRGB as String) {
            return "sRGB"
        }
        if rawValue == (kCVImageBufferTransferFunction_Linear as String) {
            return "Linear"
        }
        return rawValue
    }

    private static func mappedYCbCrMatrix(_ rawValue: String?, fullRange: Bool?) -> String? {
        let base: String?
        if rawValue == nil {
            base = nil
        } else if rawValue == (kCVImageBufferYCbCrMatrix_ITU_R_709_2 as String) {
            base = "BT.709"
        } else if rawValue == (kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String) {
            base = "BT.601"
        } else if rawValue == (kCVImageBufferYCbCrMatrix_ITU_R_2020 as String) {
            base = "BT.2020"
        } else {
            base = rawValue
        }

        guard let base else { return nil }
        guard let fullRange else { return base }
        return fullRange ? "\(base) | Full range" : "\(base) | Video range"
    }

    private static func mappedChromaSubsampling(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        if rawValue == (kCVImageBufferChromaSubsampling_420 as String) {
            return "4:2:0"
        }
        if rawValue == (kCVImageBufferChromaSubsampling_422 as String) {
            return "4:2:2"
        }
        if rawValue == (kCVImageBufferChromaSubsampling_411 as String) {
            return "4:1:1"
        }
        return rawValue
    }

    /// Owner (build 38): the Pixel Format row used to fall back to the format
    /// description's `FormatName`, so a plain H.264 file printed its encoder
    /// string ("Lavc… libx264") where a pixel format belongs. A compressed
    /// track never publishes `PixelFormatType`; the planar name is composed
    /// from the coded chroma format and bit depth instead, which are exact.
    private static func pixelFormatLabel(
        pixelFormatType: NSNumber?,
        chromaSubsampling: String?,
        bitDepth: Int?
    ) -> String? {
        if let pixelFormatType {
            return fourCharacterCode(pixelFormatType.uint32Value).uppercased()
        }
        guard let chromaSubsampling else { return nil }
        let planar: String
        switch chromaSubsampling {
        case "4:0:0":
            planar = "gray"
        case "4:1:1":
            planar = "yuv411p"
        case "4:2:0":
            planar = "yuv420p"
        case "4:2:2":
            planar = "yuv422p"
        case "4:4:4":
            planar = "yuv444p"
        default:
            return nil
        }
        guard let bitDepth, bitDepth > 8 else { return planar }
        return "\(planar)\(bitDepth)"
    }

    private static func hdrSummary(
        transferFunction: String?,
        codec: String?,
        colorPrimaries: String?,
        bitDepth: Int?
    ) -> String? {
        if codec?.localizedCaseInsensitiveContains("Dolby Vision") == true {
            return "Dolby Vision"
        }
        switch transferFunction {
        case "PQ (ST 2084)":
            return "HDR10 / PQ"
        case "HLG":
            return "HLG"
        default:
            break
        }
        if colorPrimaries != nil || transferFunction != nil {
            return "SDR"
        }
        // An 8-bit coded track cannot carry an HDR transfer (HDR10 and HLG are
        // 10-bit signals, and a Dolby Vision track is named above), so an
        // undeclared 8-bit file is exactly SDR rather than unknown.
        if let bitDepth, bitDepth <= 8 {
            return "SDR"
        }
        return nil
    }

    private static func codingParameters(from extensions: NSDictionary?) -> VideoCodingParameters {
        guard let atoms = extensionValue(
            for: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms,
            in: extensions
        ) as? NSDictionary else {
            return VideoCodingParameters()
        }
        var records: [String: Data] = [:]
        for (key, value) in atoms {
            guard let name = key as? String, let record = value as? Data else { continue }
            records[name] = record
        }
        return videoCodingParameters(fromSampleDescriptionAtoms: records)
    }

    /// Chroma format and bit depth read from the codec configuration record the
    /// container already carries (`avcC`, `hvcC`, `av1C`). AVFoundation exposes
    /// `ChromaSubsampling`/`PixelFormatType` only for decoded/uncompressed
    /// descriptions, so before this the popup printed
    /// "Information not available" for facts the file states exactly.
    static func videoCodingParameters(
        fromSampleDescriptionAtoms atoms: [String: Data]
    ) -> VideoCodingParameters {
        if let record = atoms["avcC"] {
            return avcCodingParameters(from: [UInt8](record))
        }
        if let record = atoms["hvcC"] {
            return hevcCodingParameters(from: [UInt8](record))
        }
        if let record = atoms["av1C"] {
            return av1CodingParameters(from: [UInt8](record))
        }
        return VideoCodingParameters()
    }

    /// ISO/IEC 14496-15 `AVCDecoderConfigurationRecord`.
    ///
    /// The explicit chroma/bit-depth trailer is optional in practice — ffmpeg
    /// writes it, VideoToolbox (every iPhone recording) does not — so the
    /// profile's own definition is the fallback: Baseline/Main/Extended/High
    /// are 4:2:0 8-bit only, and the extended-chroma profiles at least pin
    /// their chroma format.
    private static func avcCodingParameters(from bytes: [UInt8]) -> VideoCodingParameters {
        guard bytes.count > 5 else { return VideoCodingParameters() }
        let profile = Int(bytes[1])
        let profileImplied: VideoCodingParameters
        switch profile {
        case 66, 77, 88, 100:
            profileImplied = VideoCodingParameters(chromaSubsampling: "4:2:0", bitDepth: 8)
        case 110:
            profileImplied = VideoCodingParameters(chromaSubsampling: "4:2:0", bitDepth: nil)
        case 122:
            profileImplied = VideoCodingParameters(chromaSubsampling: "4:2:2", bitDepth: nil)
        case 44, 244:
            profileImplied = VideoCodingParameters(chromaSubsampling: "4:4:4", bitDepth: nil)
        default:
            profileImplied = VideoCodingParameters()
        }
        let explicitTrailerProfiles: Set<Int> = [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135]
        guard explicitTrailerProfiles.contains(profile) else {
            return profileImplied
        }

        // Skip the length-prefixed SPS array, then the PPS array.
        var offset = 5
        let sequenceParameterSetCount = Int(bytes[offset] & 0x1F)
        offset += 1
        guard skipParameterSets(count: sequenceParameterSetCount, in: bytes, from: &offset) else {
            return profileImplied
        }
        guard offset < bytes.count else { return profileImplied }
        let pictureParameterSetCount = Int(bytes[offset])
        offset += 1
        guard skipParameterSets(count: pictureParameterSetCount, in: bytes, from: &offset) else {
            return profileImplied
        }

        // VideoToolbox stops the record here; ffmpeg appends the trailer.
        guard offset + 2 < bytes.count else { return profileImplied }
        return VideoCodingParameters(
            chromaSubsampling: chromaSubsamplingLabel(chromaFormatIDC: Int(bytes[offset] & 0x03)),
            bitDepth: 8 + Int(bytes[offset + 1] & 0x07)
        )
    }

    private static func skipParameterSets(
        count: Int,
        in bytes: [UInt8],
        from offset: inout Int
    ) -> Bool {
        for _ in 0..<count {
            guard offset + 1 < bytes.count else { return false }
            offset += 2 + (Int(bytes[offset]) << 8 | Int(bytes[offset + 1]))
        }
        return true
    }

    /// ISO/IEC 14496-15 `HEVCDecoderConfigurationRecord`: `chromaFormat` and
    /// `bitDepthLumaMinus8` sit at fixed offsets 16 and 17.
    private static func hevcCodingParameters(from bytes: [UInt8]) -> VideoCodingParameters {
        guard bytes.count > 17 else { return VideoCodingParameters() }
        return VideoCodingParameters(
            chromaSubsampling: chromaSubsamplingLabel(chromaFormatIDC: Int(bytes[16] & 0x03)),
            bitDepth: 8 + Int(bytes[17] & 0x07)
        )
    }

    /// AV1 codec configuration box: sequence-header flags in byte 2.
    private static func av1CodingParameters(from bytes: [UInt8]) -> VideoCodingParameters {
        guard bytes.count > 2 else { return VideoCodingParameters() }
        let sequenceProfile = Int((bytes[1] >> 5) & 0x07)
        let highBitDepth = (bytes[2] & 0x40) != 0
        let twelveBit = (bytes[2] & 0x20) != 0
        let monochrome = (bytes[2] & 0x10) != 0
        let subsamplingX = (bytes[2] & 0x08) != 0
        let subsamplingY = (bytes[2] & 0x04) != 0
        let bitDepth: Int
        if sequenceProfile == 2, highBitDepth {
            bitDepth = twelveBit ? 12 : 10
        } else {
            bitDepth = highBitDepth ? 10 : 8
        }
        let chromaSubsampling: String
        if monochrome {
            chromaSubsampling = "4:0:0"
        } else if subsamplingX, subsamplingY {
            chromaSubsampling = "4:2:0"
        } else if subsamplingX {
            chromaSubsampling = "4:2:2"
        } else {
            chromaSubsampling = "4:4:4"
        }
        return VideoCodingParameters(chromaSubsampling: chromaSubsampling, bitDepth: bitDepth)
    }

    private static func chromaSubsamplingLabel(chromaFormatIDC: Int) -> String? {
        switch chromaFormatIDC {
        case 0:
            return "4:0:0"
        case 1:
            return "4:2:0"
        case 2:
            return "4:2:2"
        case 3:
            return "4:4:4"
        default:
            return nil
        }
    }

    private static func fourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }

    private static func metadataTextValue(from item: AVMetadataItem) async -> String? {
        if let string = try? await item.load(.stringValue) {
            return normalizedMetadataText(string)
        }
        if let number = try? await item.load(.numberValue) {
            return number.stringValue
        }
        if let date = try? await item.load(.dateValue) {
            return metadataDateFormatter.string(from: date)
        }
        if let data = try? await item.load(.dataValue),
           let decoded = String(data: data, encoding: .utf8) {
            return normalizedMetadataText(decoded)
        }
        if let string = (try? await item.load(.value)) as? String {
            return normalizedMetadataText(string)
        }
        return nil
    }

    private static func normalizedMetadataText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func formattedLocationText(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        guard cleaned.first == "+" || cleaned.first == "-" else {
            return trimmed
        }

        let markers = cleaned.indices.filter { index in
            index != cleaned.startIndex && (cleaned[index] == "+" || cleaned[index] == "-")
        }
        guard markers.count >= 1 else {
            return trimmed
        }

        let latitudeEnd = markers[0]
        let longitudeEnd = markers.count >= 2 ? markers[1] : cleaned.endIndex
        let latitudeText = String(cleaned[..<latitudeEnd])
        let longitudeText = String(cleaned[latitudeEnd..<longitudeEnd])
        let altitudeText = longitudeEnd < cleaned.endIndex ? String(cleaned[longitudeEnd...]) : nil

        guard let latitude = Double(latitudeText),
              let longitude = Double(longitudeText) else {
            return trimmed
        }

        var parts = [String(format: "%.5f, %.5f", latitude, longitude)]
        if let altitudeText,
           let altitude = Double(altitudeText) {
            parts.append(String(format: "%.1fm", altitude))
        }
        return parts.joined(separator: " | ")
    }

    private static func matchesMetadataTag(_ item: AVMetadataItem, kind: MetadataTagKind) -> Bool {
        let tokens = metadataTagTokens(for: item)
        switch kind {
        case .creationDate:
            return tokens.contains(where: { token in
                token == "creationdate" || token.contains("creationdate") || token.contains("creation_date")
            })
        case .location:
            return tokens.contains(where: { token in
                token == "location" || token.contains("location") || token.contains("iso6709")
            })
        case .make:
            return tokens.contains(where: { token in
                token == "make" || token.hasSuffix(".make") || token.contains("quicktime.make")
            })
        case .model:
            return tokens.contains(where: { token in
                token == "model" || token.hasSuffix(".model") || token.contains("quicktime.model")
            })
        case .software:
            return tokens.contains(where: { token in
                token == "software" || token.hasSuffix(".software") || token.contains("quicktime.software")
            })
        case .lensModel:
            return tokens.contains(where: { token in
                token == "lensmodel" || token.contains("lensmodel") || token.contains("lens.model")
            })
        case .timecode:
            return tokens.contains(where: { token in
                token == "timecode" || token.contains("timecode") || token.contains("quicktime.tmcd")
            })
        }
    }

    private static func metadataTagTokens(for item: AVMetadataItem) -> [String] {
        var tokens: [String] = []
        if let identifier = item.identifier?.rawValue.lowercased() {
            tokens.append(identifier)
        }
        if let commonKey = item.commonKey?.rawValue.lowercased() {
            tokens.append(commonKey)
        }
        if let key = item.key as? String {
            tokens.append(key.lowercased())
        } else if let key = item.key as? NSString {
            tokens.append(key.lowercased as String)
        }
        return tokens
    }

    // Read-only after creation; NSDateFormatter is documented thread-safe on
    // iOS 7+ / macOS 10.9+, so cross-executor reads are fine now that the
    // enclosing type is `nonisolated`.
    nonisolated(unsafe) private static let metadataDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter
    }()
}

private nonisolated enum MetadataTagKind {
    case creationDate
    case location
    case make
    case model
    case software
    case lensModel
    case timecode
}

private nonisolated struct AudioTrackDetails {
    var summary: String
    var format: String?
    var sampleRate: Double?
    var bitDepth: Int?
    var channels: Int?
    var bitrate: Int?

    init(
        summary: String,
        format: String? = nil,
        sampleRate: Double? = nil,
        bitDepth: Int? = nil,
        channels: Int? = nil,
        bitrate: Int? = nil
    ) {
        self.summary = summary
        self.format = format
        self.sampleRate = sampleRate
        self.bitDepth = bitDepth
        self.channels = channels
        self.bitrate = bitrate
    }
}

private nonisolated struct FileTimestampDetails {
    var modified: String?
    var created: String?
    var imported: String?
    var fileSizeBytes: Int64?
}
