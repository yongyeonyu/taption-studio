import AVFoundation
import CoreMedia
import VideoToolbox

/// One timeline clip mapped onto its source media.
///
/// `sourceStart..<sourceEnd` is the source presentation range and
/// `outputStart..<outputEnd` is where the clip lands on the exported timeline.
nonisolated struct SmartCutVideoSegment: @unchecked Sendable {
    let asset: AVAsset
    let sourceStart: CMTime
    let sourceEnd: CMTime
    let outputStart: CMTime
    let outputEnd: CMTime
}

nonisolated struct SmartCutSubtitleCue: Sendable, Equatable {
    let start: CMTime
    let end: CMTime
    let text: String
}

nonisolated struct SmartCutVideoExportRequest: @unchecked Sendable {
    let segments: [SmartCutVideoSegment]
    let cues: [SmartCutSubtitleCue]
    /// ISO 639-2/T code written on the subtitle track (`und` when unknown).
    let subtitleLanguageCode: String
    let outputURL: URL
}

nonisolated struct SmartCutVideoExportDiagnostics: Sendable, Equatable {
    var codec = ""
    var segmentCount = 0
    var copiedFrameCount = 0
    var reencodedFrameCount = 0
    var fullyReencodedSegmentCount = 0
    var fallbackReasons: [String] = []
    var subtitleSampleCount = 0
    var hasAudio = false
    /// Source QuickTime capture metadata written into the output (SMC015F).
    var carriedMetadataIdentifiers: [String] = []
    /// Source tracks the cut does not carry, as `mediaType/codec` (extra or
    /// spatial `apac` audio, `mebx` timed metadata, timecode...). Only the
    /// first audio track is decoded to PCM; the caller can disclose these.
    var omittedSourceTracks: [String] = []
}

nonisolated enum SmartCutVideoExportError: Error, Equatable {
    case noSegments
    case missingVideoTrack
    case incompatibleSources(String)
    case unsupportedCodec(String)
    case encoderUnavailable(String)
    case readerFailed(String)
    case writerFailed(String)
    case cancelled

    /// Log/diagnostic token, not user copy: the owner maps cases to
    /// localized messages.
    var diagnosticReason: String {
        switch self {
        case .noSegments: return "no_segments"
        case .missingVideoTrack: return "missing_video_track"
        case .incompatibleSources(let reason): return "incompatible_sources:" + reason
        case .unsupportedCodec(let codec): return "unsupported_codec:" + codec
        case .encoderUnavailable(let reason): return "encoder_unavailable:" + reason
        case .readerFailed(let reason): return "reader_failed:" + reason
        case .writerFailed(let reason): return "writer_failed:" + reason
        case .cancelled: return "cancelled"
        }
    }
}

/// Smart-cut export: copies the source's compressed video samples between
/// keyframes untouched and re-encodes only the partial GOPs at each cut, so
/// every cut stays frame accurate. Audio is decoded and written as Float32 PCM
/// with sample-exact cuts, avoiding an additional lossy encode and priming;
/// subtitles are written as a selectable `tx3g` track. Boundary video remains
/// re-encoded; only the copied video samples are bit-for-bit lossless.
nonisolated enum SmartCutVideoExporter {
    static func export(
        request: SmartCutVideoExportRequest,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws -> SmartCutVideoExportDiagnostics {
        guard !request.segments.isEmpty else { throw SmartCutVideoExportError.noSegments }
        // The editor's hard-cut timeline is contiguous. Reject malformed
        // callers here too: otherwise the audio feed would pack each clip at
        // the previous clip's end while video keeps its requested timestamps.
        var expectedStart = CMTime.zero
        for segment in request.segments {
            guard segment.outputStart == expectedStart,
                  segment.outputEnd > segment.outputStart,
                  segment.sourceEnd > segment.sourceStart else {
                throw SmartCutVideoExportError.incompatibleSources("timeline_gap_or_overlap")
            }
            guard segment.sourceEnd - segment.sourceStart == segment.outputEnd - segment.outputStart else {
                throw SmartCutVideoExportError.incompatibleSources("source_output_duration_mismatch")
            }
            expectedStart = segment.outputEnd
        }
        let sources = try await SmartCutSourceCatalog.load(request.segments.map(\.asset))
        var plan = try SmartCutPlanner.plan(segments: request.segments, sources: sources)
        guard plan.firstFrameTimeBySegment.count == request.segments.count else {
            throw SmartCutVideoExportError.incompatibleSources("empty_video_segment")
        }
        try SmartCutPlanner.assignDecodeTimeline(&plan, sources: sources)

        var diagnostics = SmartCutVideoExportDiagnostics()
        diagnostics.codec = SmartCutSourceCatalog.codecName(sources.reference.codecType)
        diagnostics.segmentCount = request.segments.count
        diagnostics.fallbackReasons = plan.fallbackReasons
        diagnostics.fullyReencodedSegmentCount = plan.fullyReencodedSegmentCount
        for unit in plan.units {
            switch unit.kind {
            case .copy: diagnostics.copiedFrameCount += unit.frameCount
            case .encode: diagnostics.reencodedFrameCount += unit.frameCount
            }
        }

        guard !FileManager.default.fileExists(atPath: request.outputURL.path) else {
            throw SmartCutVideoExportError.writerFailed("output already exists")
        }
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: request.outputURL, fileType: .mov)
        } catch {
            throw SmartCutVideoExportError.writerFailed(error.localizedDescription)
        }
        // Every way out of this function except a completed file must cancel the
        // writer and delete its output. Stated once, here, so a throw added later
        // cannot forget it — the `startWriting` branch used to, and the leftover
        // file then tripped the "output already exists" guard on every retry.
        // The guard above runs before this point, so a file that was already
        // there is never deleted by us.
        var wroteCompleteFile = false
        defer {
            if !wroteCompleteFile {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: request.outputURL)
            }
        }

        let reference = sources.reference
        let outputDuration = request.segments.map(\.outputEnd).max() ?? .zero
        // SMC015F: the writer rounds every timestamp to the input's media
        // timescale and every edit to the movie timescale. A 600-tick source
        // (QuickTime/iPhone) cut on a 29.97/59.94 timeline, or mixed source
        // timescales, need a common exact timescale or each frame after a
        // cut drifts against the sample-exact PCM by up to half a tick.
        let timeScales = SmartCutTimeScale.exact(
            plan: plan,
            sources: sources,
            segments: request.segments,
            audioSampleRate: sources.audioFormat.map { Int64($0.sampleRate.rounded()) }
        )
        diagnostics.fallbackReasons.append(contentsOf: timeScales.roundingReasons)
        writer.movieTimeScale = timeScales.movie
        let carried = try await SmartCutSourceMetadata.carried(sources: sources)
        writer.metadata = carried
        diagnostics.carriedMetadataIdentifiers = carried.compactMap { $0.identifier?.rawValue }
        diagnostics.omittedSourceTracks = try await SmartCutSourceMetadata.omittedTracks(sources: sources)
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: reference.formatDescription
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = reference.preferredTransform
        // A pass-through that omits this writes an untagged track: measured on a
        // tagged source, the output came back with no language at all. The tag is
        // read with `load(...)` in `loadSource`, not the deprecated sync getter.
        videoInput.extendedLanguageTag = reference.languageTag
        // Video input only: assigning mediaTimeScale to an audio input raises
        // NSInvalidArgumentException; PCM audio already uses its sample rate.
        videoInput.mediaTimeScale = timeScales.video
        guard writer.canAdd(videoInput) else {
            throw SmartCutVideoExportError.writerFailed("video input rejected")
        }
        writer.add(videoInput)

        let videoFeed = try SmartCutVideoFeed(plan: plan, sources: sources, outputEnd: outputDuration)
        var feeds: [SmartCutTrackFeed] = [SmartCutTrackFeed(input: videoInput, producer: videoFeed)]

        if let audioFormat = sources.audioFormat {
            var audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: audioFormat.sampleRate,
                AVNumberOfChannelsKey: audioFormat.channelCount,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            if let layout = audioFormat.channelLayout {
                audioSettings[AVChannelLayoutKey] = layout
            }
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioInput.expectsMediaDataInRealTime = false
            // The audio track is re-encoded to PCM here, so its language is not
            // carried by the samples and must be stated explicitly.
            audioInput.extendedLanguageTag = reference.audioLanguageTag
            guard writer.canAdd(audioInput) else {
                throw SmartCutVideoExportError.writerFailed("audio input rejected")
            }
            writer.add(audioInput)
            feeds.append(SmartCutTrackFeed(
                input: audioInput,
                producer: SmartCutAudioFeed(segments: request.segments, plan: plan, format: audioFormat)
            ))
            diagnostics.hasAudio = true
        }

        let subtitleSamples = try SmartCutSubtitleTrack.sampleBuffers(
            cues: request.cues,
            duration: outputDuration
        )
        if !subtitleSamples.buffers.isEmpty {
            let subtitleInput = AVAssetWriterInput(
                mediaType: .subtitle,
                outputSettings: nil,
                sourceFormatHint: subtitleSamples.formatDescription
            )
            subtitleInput.expectsMediaDataInRealTime = false
            // The default text timescale (600) moves 29.97/59.94 cue edges.
            if let scale = SmartCutTimeScale.exact(
                request.cues.flatMap { [$0.start, $0.end] } + [outputDuration, CMTime(value: 1, timescale: 600)]
            ) {
                subtitleInput.mediaTimeScale = scale
            } else {
                diagnostics.fallbackReasons.append("subtitle_timescale_rounded")
            }
            subtitleInput.languageCode = request.subtitleLanguageCode
            subtitleInput.marksOutputTrackAsEnabled = true
            if writer.canAdd(subtitleInput) {
                writer.add(subtitleInput)
                let group = AVAssetWriterInputGroup(inputs: [subtitleInput], defaultInput: subtitleInput)
                if writer.canAdd(group) {
                    writer.add(group)
                }
                feeds.append(SmartCutTrackFeed(
                    input: subtitleInput,
                    producer: SmartCutBufferListFeed(buffers: subtitleSamples.buffers)
                ))
                diagnostics.subtitleSampleCount = subtitleSamples.cueSampleCount
            }
        }

        guard writer.startWriting() else {
            // Read `error` before returning: the deferred cleanup cancels the
            // writer, which resets its state.
            throw SmartCutVideoExportError.writerFailed(
                writer.error?.localizedDescription ?? "startWriting failed"
            )
        }
        writer.startSession(atSourceTime: .zero)

        try await interleave(
            feeds: feeds,
            writer: writer,
            totalVideoFrames: max(1, plan.totalFrameCount),
            videoFeed: videoFeed,
            reportProgress: reportProgress
        )

        // Present exactly the requested timeline. Without this the edit ends
        // at the last copied frame's own source duration, which a 600-tick
        // source quantizes differently from the 29.97/59.94 timeline end.
        writer.endSession(atSourceTime: outputDuration)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed else {
            throw SmartCutVideoExportError.writerFailed(
                writer.error?.localizedDescription ?? "finishWriting status \(writer.status.rawValue)"
            )
        }
        wroteCompleteFile = true
        await reportProgress(1)
        return diagnostics
    }

    /// Feeds the earliest ready track. Waiting on an unready video input also
    /// blocks the audio that the writer needs to drain its video interleaver.
    private static func interleave(
        feeds: [SmartCutTrackFeed],
        writer: AVAssetWriter,
        totalVideoFrames: Int,
        videoFeed: SmartCutVideoFeed,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws {
        for feed in feeds {
            try feed.prime()
        }
        var lastReportedProgress = -1.0
        var stalledSince: TimeInterval?
        while feeds.contains(where: { $0.pending != nil }) {
            if Task.isCancelled { throw SmartCutVideoExportError.cancelled }
            if writer.status == .failed {
                throw SmartCutVideoExportError.writerFailed(writer.error?.localizedDescription ?? "writer failed")
            }
            // One pass with no intermediate array: this runs once per appended
            // sample, so on a long export it is hundreds of thousands of times.
            // Ties keep the earlier feed, which is what `min(by:)` did.
            var ready: SmartCutTrackFeed?
            for candidate in feeds where candidate.pending != nil && candidate.input.isReadyForMoreMediaData {
                if let current = ready {
                    if candidate.pendingTime < current.pendingTime { ready = candidate }
                } else {
                    ready = candidate
                }
            }
            guard let feed = ready else {
                let now = ProcessInfo.processInfo.systemUptime
                let start = stalledSince ?? now
                stalledSince = start
                guard now - start < 30 else { throw SmartCutVideoExportError.writerFailed("all inputs stalled") }
                try await Task.sleep(nanoseconds: 1_000_000)
                continue
            }
            stalledSince = nil
            if Task.isCancelled { throw SmartCutVideoExportError.cancelled }
            guard let buffer = feed.pending, feed.input.append(buffer) else {
                throw SmartCutVideoExportError.writerFailed(
                    writer.error?.localizedDescription ?? "append failed"
                )
            }
            try feed.advance()
            let progress = min(0.99, Double(videoFeed.emittedFrameCount) / Double(totalVideoFrames))
            if progress - lastReportedProgress >= 0.01 {
                lastReportedProgress = progress
                await reportProgress(progress)
            }
        }
    }
}

// MARK: - Sources

nonisolated struct SmartCutSampleTable: Sendable {
    /// Decode order.
    var presentationTimes: [CMTime] = []
    var decodeTimes: [CMTime] = []
    var isSync: [Bool] = []
    /// The same presentation times in ascending order, filled once after the
    /// sample walk. `presentationTimes` is in DECODE order, so it is not sorted
    /// when the source has B-frames — which is why counting the frames inside a
    /// display window cannot binary-search it. Empty means "not built"; every
    /// reader then falls back to a scan, so a table assembled by hand stays
    /// correct instead of silently answering zero.
    var sortedPresentationTimes: [CMTime] = []

    /// How many frames are presented inside `[lower, upper)`.
    func presentedCount(from lower: CMTime, to upper: CMTime) -> Int {
        guard sortedPresentationTimes.count == presentationTimes.count,
              !sortedPresentationTimes.isEmpty else {
            return presentationTimes.reduce(0) { $0 + ($1 >= lower && $1 < upper ? 1 : 0) }
        }
        return Self.firstIndex(atLeast: upper, in: sortedPresentationTimes)
            - Self.firstIndex(atLeast: lower, in: sortedPresentationTimes)
    }

    /// First position whose value is not less than `value`.
    private static func firstIndex(atLeast value: CMTime, in sorted: [CMTime]) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = low + (high - low) / 2
            if CMTimeCompare(sorted[middle], value) < 0 { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

nonisolated struct SmartCutVideoSource: @unchecked Sendable {
    let asset: AVAsset
    let track: AVAssetTrack
    let formatDescription: CMFormatDescription
    let codecType: CMVideoCodecType
    let dimensions: CMVideoDimensions
    let preferredTransform: CGAffineTransform
    let naturalTimeScale: CMTimeScale
    let frameDuration: CMTime
    let estimatedDataRate: Float
    let table: SmartCutSampleTable
    let compressedTimeOffset: CMTime
    let audioTrack: AVAssetTrack?
    /// Loaded asynchronously with the rest of the track's properties. The
    /// synchronous `AVAssetTrack.extendedLanguageTag` getter is deprecated, so
    /// the value has to be carried here for the pass-through to tag its output.
    let languageTag: String?
    let audioLanguageTag: String?
}

nonisolated struct SmartCutAudioFormat: Sendable, Equatable {
    let sampleRate: Double
    let channelCount: Int
    /// `AudioChannelLayout` bytes. Present only above two channels, where
    /// AVAssetWriterInput refuses LPCM without `AVChannelLayoutKey`; mono and
    /// stereo keep their existing layout-less settings.
    var channelLayout: Data? = nil

    /// Sources are compatible by sample rate and channel count. The layout
    /// bytes are not compared: the first source's layout is the writer's, so a
    /// same-count source with a different layout tag is not refused.
    static func == (lhs: SmartCutAudioFormat, rhs: SmartCutAudioFormat) -> Bool {
        lhs.sampleRate == rhs.sampleRate && lhs.channelCount == rhs.channelCount
    }

    /// The source's own layout when it is valid for `channelCount`; otherwise
    /// the standard layout for that count. Nil only for one or two channels.
    static func channelLayoutData(
        description: CMAudioFormatDescription,
        channelCount: Int
    ) -> Data? {
        guard channelCount > 2 else { return nil }
        var size = 0
        if let pointer = CMAudioFormatDescriptionGetChannelLayout(description, sizeOut: &size),
           size >= MemoryLayout<AudioChannelLayout>.size - MemoryLayout<AudioChannelDescription>.size {
            let layout = pointer.pointee
            let tag = layout.mChannelLayoutTag
            let count: Int
            switch tag {
            case kAudioChannelLayoutTag_UseChannelDescriptions:
                count = Int(layout.mNumberChannelDescriptions)
            case kAudioChannelLayoutTag_UseChannelBitmap:
                count = layout.mChannelBitmap.rawValue.nonzeroBitCount
            default:
                count = Int(tag & 0xFFFF)
            }
            if count == channelCount, tag != kAudioChannelLayoutTag_Unknown {
                return Data(bytes: pointer, count: size)
            }
        }
        let standard: AudioChannelLayoutTag
        switch channelCount {
        case 3: standard = kAudioChannelLayoutTag_MPEG_3_0_A
        case 4: standard = kAudioChannelLayoutTag_Quadraphonic
        case 5: standard = kAudioChannelLayoutTag_MPEG_5_0_A
        case 6: standard = kAudioChannelLayoutTag_MPEG_5_1_A
        case 7: standard = kAudioChannelLayoutTag_MPEG_6_1_A
        case 8: standard = kAudioChannelLayoutTag_MPEG_7_1_A
        default: standard = kAudioChannelLayoutTag_DiscreteInOrder | AudioChannelLayoutTag(channelCount)
        }
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = standard
        return withUnsafeBytes(of: &layout) { Data($0.prefix(MemoryLayout<AudioChannelLayout>.size)) }
    }
}

nonisolated struct SmartCutSourceCatalog: @unchecked Sendable {
    let sources: [SmartCutVideoSource]
    /// Index into `sources` for each request segment.
    let sourceIndexBySegment: [Int]
    let audioFormat: SmartCutAudioFormat?

    var reference: SmartCutVideoSource { sources[0] }

    static func codecName(_ codec: CMVideoCodecType) -> String {
        switch codec {
        case kCMVideoCodecType_H264: return "h264"
        case kCMVideoCodecType_HEVC: return "hevc"
        default: return String(format: "0x%08x", codec)
        }
    }

    static func load(_ assets: [AVAsset]) async throws -> SmartCutSourceCatalog {
        // `reference` below and the code after it both index `sources[0]`, which
        // traps on an empty list. `export` already rejects zero segments before
        // reaching here, so this is not a reachable crash today — it is the
        // contract of `load` itself, which is `public`-ish to any future caller
        // and the only way to build a catalog.
        guard !assets.isEmpty else {
            throw SmartCutVideoExportError.incompatibleSources("no_segments")
        }
        var sources: [SmartCutVideoSource] = []
        var indexBySegment: [Int] = []
        for asset in assets {
            if let existing = sources.firstIndex(where: { $0.asset === asset }) {
                indexBySegment.append(existing)
                continue
            }
            sources.append(try await loadSource(asset))
            indexBySegment.append(sources.count - 1)
        }
        let reference = sources[0]
        for source in sources.dropFirst() {
            guard source.codecType == reference.codecType else {
                throw SmartCutVideoExportError.incompatibleSources("codec")
            }
            guard source.dimensions.width == reference.dimensions.width,
                  source.dimensions.height == reference.dimensions.height else {
                throw SmartCutVideoExportError.incompatibleSources("dimensions")
            }
            guard source.preferredTransform == reference.preferredTransform else {
                throw SmartCutVideoExportError.incompatibleSources("orientation")
            }
        }
        var audioFormat: SmartCutAudioFormat?
        for audioTrack in sources.compactMap(\.audioTrack) {
            guard let description = try await audioTrack.load(.formatDescriptions).first,
                  let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
                  basic.mSampleRate > 0, basic.mSampleRate <= Double(Int32.max),
                  basic.mSampleRate.rounded() == basic.mSampleRate, basic.mChannelsPerFrame > 0 else {
                throw SmartCutVideoExportError.incompatibleSources("audio_format")
            }
            let candidate = SmartCutAudioFormat(
                sampleRate: basic.mSampleRate,
                channelCount: Int(basic.mChannelsPerFrame),
                channelLayout: SmartCutAudioFormat.channelLayoutData(
                    description: description,
                    channelCount: Int(basic.mChannelsPerFrame)
                )
            )
            guard audioFormat == nil || audioFormat == candidate else {
                throw SmartCutVideoExportError.incompatibleSources("audio_format")
            }
            audioFormat = candidate
        }
        return SmartCutSourceCatalog(
            sources: sources,
            sourceIndexBySegment: indexBySegment,
            audioFormat: audioFormat
        )
    }

    private static func loadSource(_ asset: AVAsset) async throws -> SmartCutVideoSource {
        guard let track = try await asset.loadTracks(withMediaType: .video).first,
              let description = try await track.load(.formatDescriptions).first else {
            throw SmartCutVideoExportError.missingVideoTrack
        }
        let codec = CMFormatDescriptionGetMediaSubType(description)
        guard codec == kCMVideoCodecType_H264 || codec == kCMVideoCodecType_HEVC else {
            throw SmartCutVideoExportError.unsupportedCodec(codecName(codec))
        }
        let (transform, timeScale, minFrameDuration, nominalFrameRate, dataRate, languageTag) = try await track.load(
            .preferredTransform,
            .naturalTimeScale,
            .minFrameDuration,
            .nominalFrameRate,
            .estimatedDataRate,
            .extendedLanguageTag
        )
        var frameDuration = minFrameDuration
        if !frameDuration.isValid || frameDuration <= .zero {
            let fps = nominalFrameRate > 0 ? Double(nominalFrameRate) : 30
            frameDuration = CMTime(seconds: 1 / fps, preferredTimescale: max(600, timeScale))
        }
        let mappings = try await track.load(.segments).filter { !$0.isEmpty }.map(\.timeMapping)
        let compressedTimeOffset = try compressedTimeOffset(mappings: mappings)
        let table = try await sampleTable(asset: asset, track: track, offset: compressedTimeOffset)
        guard !table.presentationTimes.isEmpty else {
            throw SmartCutVideoExportError.missingVideoTrack
        }
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let audioLanguageTag = try await audioTrack?.load(.extendedLanguageTag)
        return SmartCutVideoSource(
            asset: asset,
            track: track,
            formatDescription: description,
            codecType: codec,
            dimensions: CMVideoFormatDescriptionGetDimensions(description),
            preferredTransform: transform,
            naturalTimeScale: timeScale,
            frameDuration: frameDuration,
            estimatedDataRate: dataRate,
            table: table,
            compressedTimeOffset: compressedTimeOffset,
            audioTrack: audioTrack,
            languageTag: languageTag,
            audioLanguageTag: audioLanguageTag
        )
    }

    /// A compressed reader reports media time; a decoded reader reports the
    /// track's presentation time. Apply the container edit once to both PTS
    /// and DTS. Reject non-linear mappings instead of guessing a sync offset.
    static func compressedTimeOffset(mappings: [CMTimeMapping]) throws -> CMTime {
        guard let first = mappings.first else { return .zero }
        let offset = first.target.start - first.source.start
        guard offset.isNumeric, mappings.allSatisfy({
            $0.source.duration.isNumeric && $0.target.duration == $0.source.duration
                && $0.target.start - $0.source.start == offset
        }) else {
            throw SmartCutVideoExportError.incompatibleSources("compressed_edit_mapping")
        }
        return offset
    }

    /// Walks the compressed samples once (sample cursors are macOS-only).
    private static func sampleTable(asset: AVAsset, track: AVAssetTrack, offset: CMTime) async throws -> SmartCutSampleTable {
        var table = SmartCutSampleTable()
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw SmartCutVideoExportError.readerFailed(error.localizedDescription)
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw SmartCutVideoExportError.readerFailed(reader.error?.localizedDescription ?? "startReading")
        }
        while let buffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw SmartCutVideoExportError.cancelled
            }
            guard CMSampleBufferGetNumSamples(buffer) > 0 else { continue }
            let pts = CMSampleBufferGetPresentationTimeStamp(buffer) + offset
            let rawDTS = CMSampleBufferGetDecodeTimeStamp(buffer)
            let dts = rawDTS.isValid ? rawDTS + offset : pts
            table.presentationTimes.append(pts)
            table.decodeTimes.append(dts.isValid ? dts : pts)
            table.isSync.append(SmartCutSampleAttachments.isSync(buffer))
        }
        guard reader.status == .completed else {
            throw SmartCutVideoExportError.readerFailed(reader.error?.localizedDescription ?? "sample walk")
        }
        // Built here, once: `copyRange` asks for a presented-frame count per
        // segment, and scanning the whole table each time was O(samples ×
        // segments). `presentationTimes` is in decode order, so this sort is the
        // only way to answer that question in logarithmic time.
        table.sortedPresentationTimes = table.presentationTimes.sorted { CMTimeCompare($0, $1) < 0 }
        return table
    }
}

nonisolated enum SmartCutSampleAttachments {
    static func isSync(_ buffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
                as? [[CFString: Any]],
              let first = attachments.first else {
            return true
        }
        return (first[kCMSampleAttachmentKey_NotSync] as? Bool) != true
    }
}

// MARK: - Planning

nonisolated struct SmartCutUnit: Sendable {
    enum Kind: Sendable, Equatable {
        /// Compressed samples copied untouched, `decodeRange` in the source table.
        case copy(decodeRange: Range<Int>)
        /// Frames decoded and re-encoded; source presentation times, ascending.
        case encode(presentationTimes: [CMTime])
    }

    let segmentIndex: Int
    let sourceIndex: Int
    var kind: Kind
    /// Output time = source time + shift.
    let shift: CMTime

    var frameCount: Int {
        switch kind {
        case .copy(let range): return range.count
        case .encode(let times): return times.count
        }
    }
}

nonisolated struct SmartCutPlan: Sendable {
    var units: [SmartCutUnit]
    /// Uniform decode delay given to re-encoded frames so their DTS stays
    /// ordered against copied frames that carry B-frame composition offsets.
    var decodeDelay: CMTime = .zero
    var fallbackReasons: [String] = []
    var fullyReencodedSegmentCount = 0
    /// Source presentation time of each segment's first output frame.
    var firstFrameTimeBySegment: [Int: CMTime] = [:]

    var totalFrameCount: Int { units.reduce(0) { $0 + $1.frameCount } }
}

nonisolated enum SmartCutPlanner {
    static func plan(
        segments: [SmartCutVideoSegment],
        sources: SmartCutSourceCatalog
    ) throws -> SmartCutPlan {
        var plan = SmartCutPlan(units: [])
        for (segmentIndex, segment) in segments.enumerated() {
            let sourceIndex = sources.sourceIndexBySegment[segmentIndex]
            let source = sources.sources[sourceIndex]
            let table = source.table
            let halfFrame = CMTimeMultiplyByRatio(source.frameDuration, multiplier: 1, divisor: 2)
            let lower = segment.sourceStart - halfFrame
            let upper = segment.sourceEnd - halfFrame

            let included = table.presentationTimes.indices.filter {
                table.presentationTimes[$0] >= lower && table.presentationTimes[$0] < upper
            }
            // Mapped once: the same list answers both the first frame and the
            // sorted times the units need, and it used to be mapped twice.
            let includedPTS = included.map { table.presentationTimes[$0] }
            guard let firstPTS = includedPTS.min() else {
                plan.fallbackReasons.append("segment\(segmentIndex):empty")
                continue
            }
            plan.firstFrameTimeBySegment[segmentIndex] = firstPTS
            let shift = segment.outputStart - firstPTS
            let includedTimes = includedPTS.sorted()

            func encodeUnit(_ times: [CMTime]) -> SmartCutUnit? {
                times.isEmpty ? nil : SmartCutUnit(
                    segmentIndex: segmentIndex,
                    sourceIndex: sourceIndex,
                    kind: .encode(presentationTimes: times),
                    shift: shift
                )
            }

            guard let copyRange = copyRange(
                table: table,
                includedDecodeIndices: included,
                segmentEnd: segment.sourceEnd,
                halfFrame: halfFrame
            ) else {
                plan.fallbackReasons.append("segment\(segmentIndex):no_closed_gop")
                plan.fullyReencodedSegmentCount += 1
                plan.units.append(encodeUnit(includedTimes)!)
                continue
            }
            let copyStartPTS = table.presentationTimes[copyRange.lowerBound]
            let copyEndPTS = copyRange.upperBound < table.presentationTimes.count
                ? table.presentationTimes[copyRange.upperBound]
                : .positiveInfinity
            if let head = encodeUnit(includedTimes.filter { $0 < copyStartPTS - halfFrame }) {
                plan.units.append(head)
            }
            plan.units.append(SmartCutUnit(
                segmentIndex: segmentIndex,
                sourceIndex: sourceIndex,
                kind: .copy(decodeRange: copyRange),
                shift: shift
            ))
            if let tail = encodeUnit(includedTimes.filter { $0 >= copyEndPTS - halfFrame }) {
                plan.units.append(tail)
            }
        }
        guard !plan.units.isEmpty else { throw SmartCutVideoExportError.noSegments }
        return plan
    }

    /// Decode-order range from the first keyframe inside the segment up to (not
    /// including) the last keyframe at or before the segment end. Returns nil
    /// when that range is not a closed set of whole GOPs.
    static func copyRange(
        table: SmartCutSampleTable,
        includedDecodeIndices: [Int],
        segmentEnd: CMTime,
        halfFrame: CMTime
    ) -> Range<Int>? {
        guard let first = includedDecodeIndices.first(where: { table.isSync[$0] }) else { return nil }
        let startPTS = table.presentationTimes[first]
        let endLimit = segmentEnd + halfFrame
        var end: Int?
        var index = first + 1
        while index < table.isSync.count, table.presentationTimes[index] < endLimit || !table.isSync[index] {
            if table.isSync[index], table.presentationTimes[index] < endLimit {
                end = index
            }
            if table.isSync[index], table.presentationTimes[index] >= endLimit { break }
            index += 1
        }
        // A segment that runs to the end of the media copies through its last sample.
        // `presentationTimes` and `isSync` are appended together in the sample
        // walk, so a non-empty sync table implies a non-empty time table. Reading
        // `last` instead of forcing it keeps that coupling from turning into a
        // trap if either array is ever built separately; an empty table answers
        // "not the end", so the range stays nil and the caller re-encodes.
        let lastPresented = table.presentationTimes.last ?? .positiveInfinity
        if end == nil || (index >= table.isSync.count && lastPresented < segmentEnd - halfFrame) {
            if index >= table.isSync.count,
               let lastIncluded = includedDecodeIndices.last,
               lastIncluded == table.isSync.count - 1 {
                end = table.isSync.count
            }
        }
        guard let end, end > first else { return nil }
        let endPTS = end < table.presentationTimes.count ? table.presentationTimes[end] : .positiveInfinity
        // Closed-GOP proof: the copied samples are exactly the frames displayed
        // in [startPTS, endPTS) and decode order is strictly increasing.
        let lower = startPTS - halfFrame
        let upper = endPTS == .positiveInfinity ? endPTS : endPTS - halfFrame
        for i in first..<end {
            let pts = table.presentationTimes[i]
            guard pts >= lower, pts < upper else { return nil }
            if i > first, table.decodeTimes[i] <= table.decodeTimes[i - 1] { return nil }
        }
        let displayedCount = table.presentedCount(from: lower, to: upper)
        guard displayedCount == end - first else { return nil }
        return first..<end
    }

    /// Chooses the re-encoded frames' decode delay and demotes any copy unit
    /// whose decode timestamps would run backwards against a neighbour.
    static func assignDecodeTimeline(_ plan: inout SmartCutPlan, sources: SmartCutSourceCatalog) throws {
        for _ in 0...plan.units.count {
            var delay = CMTime.zero
            for unit in plan.units {
                guard case .copy(let range) = unit.kind else { continue }
                let table = sources.sources[unit.sourceIndex].table
                // Decoder preroll is the keyframe PTS-DTS distance. The
                // largest distance of a reordered P-frame also includes its
                // display reorder and wrongly demotes a valid copied GOP.
                let first = range.lowerBound
                delay = max(delay, table.presentationTimes[first] - table.decodeTimes[first])
            }
            plan.decodeDelay = delay
            var demoted: Int?
            var previousLast: CMTime?
            for (offset, unit) in plan.units.enumerated() {
                let bounds = decodeBounds(unit, delay: delay, sources: sources)
                if let previousLast, bounds.first <= previousLast {
                    if case .copy = unit.kind {
                        demoted = offset
                    } else if offset > 0, case .copy = plan.units[offset - 1].kind {
                        demoted = offset - 1
                    } else {
                        throw SmartCutVideoExportError.writerFailed("overlapping clip output")
                    }
                    break
                }
                previousLast = bounds.last
            }
            guard let demoted else { return }
            demoteSegment(of: demoted, in: &plan, sources: sources, reason: "dts_order")
        }
        throw SmartCutVideoExportError.writerFailed("decode order unresolved")
    }

    private static func decodeBounds(
        _ unit: SmartCutUnit,
        delay: CMTime,
        sources: SmartCutSourceCatalog
    ) -> (first: CMTime, last: CMTime) {
        let table = sources.sources[unit.sourceIndex].table
        switch unit.kind {
        case .copy(let range):
            return (
                table.decodeTimes[range.lowerBound] + unit.shift,
                table.decodeTimes[range.upperBound - 1] + unit.shift
            )
        case .encode(let times):
            // An encode unit always carries its frame times; an empty list would be
            // a malformed plan, so it degrades to zero bounds instead of trapping.
            let first = times.first ?? .zero
            let last = times.last ?? first
            return (first + unit.shift - delay, last + unit.shift - delay)
        }
    }

    private static func demoteSegment(
        of unitIndex: Int,
        in plan: inout SmartCutPlan,
        sources: SmartCutSourceCatalog,
        reason: String
    ) {
        let segmentIndex = plan.units[unitIndex].segmentIndex
        let members = plan.units.indices.filter { plan.units[$0].segmentIndex == segmentIndex }
        let table = sources.sources[plan.units[unitIndex].sourceIndex].table
        var times: [CMTime] = []
        for member in members {
            switch plan.units[member].kind {
            case .copy(let range): times.append(contentsOf: range.map { table.presentationTimes[$0] })
            case .encode(let unitTimes): times.append(contentsOf: unitTimes)
            }
        }
        var merged = plan.units[members[0]]
        merged.kind = .encode(presentationTimes: times.sorted())
        plan.units.replaceSubrange(members.first!...members.last!, with: [merged])
        plan.fallbackReasons.append("segment\(segmentIndex):\(reason)")
        plan.fullyReencodedSegmentCount += 1
    }
}

// MARK: - Source metadata

/// SMC015F container metadata policy. The output is always MOV, so QuickTime
/// `mdta` capture items survive. They are carried only when every segment
/// comes from one source (one unambiguous capture) and only for capture
/// provenance; identifiers that pair or flag the original (Live Photo content
/// identifier, cinematic/spatial flags) would misdescribe a cut and are not
/// copied. Finder dates are not copied: the cut is a new derivative.
nonisolated enum SmartCutSourceMetadata {
    static let carriedIdentifiers: Set<AVMetadataIdentifier> = [
        .quickTimeMetadataCreationDate,
        .quickTimeMetadataLocationISO6709,
        .quickTimeMetadataMake,
        .quickTimeMetadataModel,
        .quickTimeMetadataSoftware
    ]

    static func carried(sources: SmartCutSourceCatalog) async throws -> [AVMetadataItem] {
        guard sources.sources.count == 1 else { return [] }
        return try await sources.reference.asset.load(.metadata).filter {
            $0.keySpace == .quickTimeMetadata && $0.identifier.map(carriedIdentifiers.contains) == true
        }
    }

    static func omittedTracks(sources: SmartCutSourceCatalog) async throws -> [String] {
        var omitted: [String] = []
        for source in sources.sources {
            for track in try await source.asset.load(.tracks) {
                if track.trackID == source.track.trackID || track.trackID == source.audioTrack?.trackID {
                    continue
                }
                let codec = try await track.load(.formatDescriptions).first
                    .map { fourCharacterCode(CMFormatDescriptionGetMediaSubType($0)) } ?? "?"
                omitted.append(track.mediaType.rawValue + "/" + codec)
            }
        }
        return omitted
    }

    private static func fourCharacterCode(_ value: FourCharCode) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((value >> UInt32($0)) & 0xff) }
        return String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? "?"
    }
}

// MARK: - Exact timescales

/// Chooses writer timescales that represent every emitted time exactly
/// (SMC015F). Each copied or re-encoded sample time is a source table time
/// (source media timescale + container edit offset) plus its unit shift; the
/// boundary encoder adds the decode delay and source frame durations.
nonisolated enum SmartCutTimeScale {
    struct Choice: Equatable {
        let video: CMTimeScale
        let movie: CMTimeScale
        /// Empty when both timescales are exact.
        let roundingReasons: [String]
    }

    static func exact(
        plan: SmartCutPlan,
        sources: SmartCutSourceCatalog,
        segments: [SmartCutVideoSegment],
        audioSampleRate: Int64?
    ) -> Choice {
        var times: [CMTime] = [plan.decodeDelay]
        for source in sources.sources {
            times.append(CMTime(value: 1, timescale: source.naturalTimeScale))
            times.append(source.compressedTimeOffset)
            times.append(source.frameDuration)
        }
        times.append(contentsOf: plan.units.map(\.shift))
        times.append(contentsOf: segments.flatMap { [$0.outputStart, $0.outputEnd] })
        var reasons: [String] = []
        let video: CMTimeScale
        if let exactVideo = exact(times) {
            video = exactVideo
        } else {
            video = sources.reference.naturalTimeScale
            reasons.append("media_timescale_rounded")
        }
        var movie = video
        if let audioSampleRate {
            if let combined = leastCommonMultiple([Int64(video), audioSampleRate]) {
                movie = CMTimeScale(combined)
            } else {
                reasons.append("movie_timescale_rounded")
            }
        }
        return Choice(video: video, movie: movie, roundingReasons: reasons)
    }

    /// Smallest timescale representing every time exactly; nil on overflow.
    static func exact(_ times: [CMTime]) -> CMTimeScale? {
        var denominators: [Int64] = []
        for time in times {
            guard let denominator = exactDenominator(time) else { return nil }
            denominators.append(denominator)
        }
        return leastCommonMultiple(denominators).map { CMTimeScale($0) }
    }

    /// Smallest timescale that represents `time` exactly; nil when not numeric.
    static func exactDenominator(_ time: CMTime) -> Int64? {
        guard time.isNumeric, time.timescale > 0 else { return nil }
        let scale = Int64(time.timescale)
        return scale / greatestCommonDivisor(time.value.magnitude, UInt64(scale))
    }

    /// Nil when the result does not fit a positive `CMTimeScale`.
    static func leastCommonMultiple(_ values: [Int64]) -> Int64? {
        var result: Int64 = 1
        for value in values {
            guard value > 0 else { return nil }
            let divisor = Int64(greatestCommonDivisor(UInt64(result), UInt64(value)))
            let (product, overflow) = (result / divisor).multipliedReportingOverflow(by: value)
            guard !overflow, product <= Int64(CMTimeScale.max) else { return nil }
            result = product
        }
        return result
    }

    private static func greatestCommonDivisor(_ a: UInt64, _ b: UInt64) -> Int64 {
        var (x, y) = (a, b)
        while y != 0 { (x, y) = (y, x % y) }
        return Int64(x)
    }
}

// MARK: - Feeds

nonisolated protocol SmartCutSampleProducer: AnyObject {
    func next() throws -> CMSampleBuffer?
}

nonisolated final class SmartCutTrackFeed {
    let input: AVAssetWriterInput
    private let producer: SmartCutSampleProducer
    private(set) var pending: CMSampleBuffer?

    init(input: AVAssetWriterInput, producer: SmartCutSampleProducer) {
        self.input = input
        self.producer = producer
    }

    var pendingTime: CMTime {
        guard let pending else { return .positiveInfinity }
        let dts = CMSampleBufferGetDecodeTimeStamp(pending)
        return dts.isValid ? dts : CMSampleBufferGetPresentationTimeStamp(pending)
    }

    func prime() throws {
        pending = try producer.next()
        if pending == nil { input.markAsFinished() }
    }

    func advance() throws {
        pending = try producer.next()
        if pending == nil { input.markAsFinished() }
    }
}

nonisolated final class SmartCutBufferListFeed: SmartCutSampleProducer {
    private var buffers: [CMSampleBuffer]
    private var index = 0

    init(buffers: [CMSampleBuffer]) { self.buffers = buffers }

    func next() throws -> CMSampleBuffer? {
        guard index < buffers.count else { return nil }
        defer { index += 1 }
        return buffers[index]
    }
}

nonisolated final class SmartCutVideoFeed: SmartCutSampleProducer {
    private let plan: SmartCutPlan
    private let sources: SmartCutSourceCatalog
    private var encoder: SmartCutBoundaryEncoder?
    private var unitIndex = 0
    private var queue: [CMSampleBuffer] = []
    private var queueIndex = 0
    private var copyReader: AVAssetReader?
    private var copyOutput: AVAssetReaderTrackOutput?
    private var copyUnitRemaining = 0
    private var copyFirstDTS = CMTime.invalid
    private var copyLastDTS = CMTime.invalid
    private(set) var emittedFrameCount = 0
    /// The requested timeline end and the last presented output frame. The
    /// writer ends the video edit at that frame's time plus its decode
    /// duration, which only the final decoded sample takes from its buffer.
    /// When that final sample is also the last presented frame, hold it to
    /// the timeline end: a source on a coarser grid (600-tick 29.97/59.94)
    /// otherwise stops up to a tick before the audio. Copied B-frame tails
    /// keep their source DTS; `endSession` clips any overhang.
    private let outputEnd: CMTime
    private let finalOutputPTS: CMTime?

    init(plan: SmartCutPlan, sources: SmartCutSourceCatalog, outputEnd: CMTime) throws {
        self.plan = plan
        self.sources = sources
        self.outputEnd = outputEnd
        finalOutputPTS = plan.units.compactMap { unit -> CMTime? in
            switch unit.kind {
            case .copy(let range):
                let table = sources.sources[unit.sourceIndex].table
                return range.map { table.presentationTimes[$0] }.max().map { $0 + unit.shift }
            case .encode(let times):
                return times.last.map { $0 + unit.shift }
            }
        }.max()
    }

    private func holdingFinalFrame(_ sample: CMSampleBuffer) throws -> CMSampleBuffer {
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        guard emittedFrameCount == plan.totalFrameCount, let finalOutputPTS,
              CMTimeCompare(pts, finalOutputPTS) == 0, outputEnd > pts,
              CMTimeCompare(outputEnd - pts, CMSampleBufferGetDuration(sample)) != 0 else {
            return sample
        }
        return try SmartCutSampleRetiming.copy(
            sample,
            presentationTime: pts,
            decodeTime: CMSampleBufferGetDecodeTimeStamp(sample),
            duration: outputEnd - pts
        )
    }

    deinit {
        copyReader?.cancelReading()
        encoder?.invalidate()
    }

    func next() throws -> CMSampleBuffer? {
        while true {
            if Task.isCancelled { throw SmartCutVideoExportError.cancelled }
            if queueIndex < queue.count {
                defer { queueIndex += 1 }
                emittedFrameCount += 1
                return try holdingFinalFrame(queue[queueIndex])
            }
            if let output = copyOutput {
                if let sample = try nextCopiedSample(from: output) {
                    emittedFrameCount += 1
                    return try holdingFinalFrame(sample)
                }
                continue
            }
            guard unitIndex < plan.units.count else { return nil }
            let unit = plan.units[unitIndex]
            unitIndex += 1
            let source = sources.sources[unit.sourceIndex]
            switch unit.kind {
            case .copy(let range):
                try startCopy(unit: unit, range: range, source: source)
            case .encode(let times):
                if encoder == nil {
                    encoder = try SmartCutBoundaryEncoder(reference: sources.reference)
                }
                guard let encoder else {
                    throw SmartCutVideoExportError.encoderUnavailable("boundary encoder")
                }
                queue = try encoder.encode(
                    source: source,
                    presentationTimes: times,
                    shift: unit.shift,
                    decodeDelay: plan.decodeDelay
                )
                queueIndex = 0
                guard queue.count == times.count else {
                    throw SmartCutVideoExportError.readerFailed(
                        "decoded \(queue.count) of \(times.count) boundary frames"
                    )
                }
            }
        }
    }

    private func startCopy(unit: SmartCutUnit, range: Range<Int>, source: SmartCutVideoSource) throws {
        let table = source.table
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: source.asset)
        } catch {
            throw SmartCutVideoExportError.readerFailed(error.localizedDescription)
        }
        // Read one GOP early and stop by the proved decode-sample bounds.
        // A compressed reader's end time can otherwise omit reordered HEVC
        // samples even though their complete GOP is inside the cut.
        let previousSyncPTS = table.presentationTimes.indices
            .filter { $0 < range.lowerBound && table.isSync[$0] }
            .map { table.presentationTimes[$0] }.max() ?? .zero
        reader.timeRange = CMTimeRange(start: previousSyncPTS, duration: .positiveInfinity)
        let output = AVAssetReaderTrackOutput(track: source.track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw SmartCutVideoExportError.readerFailed(reader.error?.localizedDescription ?? "copy start")
        }
        copyReader = reader
        copyOutput = output
        copyUnitRemaining = range.count
        copyFirstDTS = table.decodeTimes[range.lowerBound]
        copyLastDTS = table.decodeTimes[range.upperBound - 1]
        currentShift = unit.shift
        copyTimeOffset = source.compressedTimeOffset
    }

    private var currentShift = CMTime.zero
    private var copyTimeOffset = CMTime.zero

    private func nextCopiedSample(from output: AVAssetReaderTrackOutput) throws -> CMSampleBuffer? {
        while copyUnitRemaining > 0, let buffer = output.copyNextSampleBuffer() {
            guard CMSampleBufferGetNumSamples(buffer) > 0 else { continue }
            let pts = CMSampleBufferGetPresentationTimeStamp(buffer) + copyTimeOffset
            let rawDTS = CMSampleBufferGetDecodeTimeStamp(buffer)
            let dts = rawDTS.isValid ? rawDTS + copyTimeOffset : pts
            guard dts >= copyFirstDTS, dts <= copyLastDTS else { continue }
            copyUnitRemaining -= 1
            return try SmartCutSampleRetiming.copy(
                buffer,
                presentationTime: pts + currentShift,
                decodeTime: dts + currentShift
            )
        }
        let remaining = copyUnitRemaining
        copyReader?.cancelReading()
        copyReader = nil
        copyOutput = nil
        guard remaining == 0 else {
            throw SmartCutVideoExportError.readerFailed("copy range short by \(remaining) samples")
        }
        return nil
    }
}

nonisolated enum SmartCutSampleRetiming {
    static func copy(
        _ buffer: CMSampleBuffer,
        presentationTime: CMTime,
        decodeTime: CMTime,
        duration: CMTime? = nil
    ) throws -> CMSampleBuffer {
        var timing = CMSampleTimingInfo(
            duration: duration ?? CMSampleBufferGetDuration(buffer),
            presentationTimeStamp: presentationTime,
            decodeTimeStamp: decodeTime
        )
        var result: CMSampleBuffer?
        let status = CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: buffer,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleBufferOut: &result
        )
        guard status == noErr, let result else {
            throw SmartCutVideoExportError.writerFailed("retime \(status)")
        }
        return result
    }
}

// MARK: - Boundary encoder

/// Decodes the frames of one partial GOP and re-encodes them with the source
/// codec, starting on a keyframe and without frame reordering.
nonisolated final class SmartCutBoundaryEncoder {
    private let session: VTCompressionSession
    private let pixelFormat: OSType
    private let collector = SmartCutEncodedFrameCollector()

    init(reference: SmartCutVideoSource) throws {
        let description = reference.formatDescription
        let bitsPerComponent = CMFormatDescriptionGetExtension(
            description,
            extensionKey: kCMFormatDescriptionExtension_BitsPerComponent
        ) as? Int
        let isTenBit = reference.codecType == kCMVideoCodecType_HEVC && (bitsPerComponent ?? 8) > 8
        pixelFormat = isTenBit
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

        var created: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: reference.dimensions.width,
            height: reference.dimensions.height,
            codecType: reference.codecType,
            encoderSpecification: [
                kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder: true
            ] as CFDictionary,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &created
        )
        guard status == noErr, let created else {
            throw SmartCutVideoExportError.encoderUnavailable("create \(status)")
        }
        session = created

        let profile: CFString
        if reference.codecType == kCMVideoCodecType_HEVC {
            profile = isTenBit ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel
        } else {
            profile = kVTProfileLevel_H264_High_AutoLevel
        }
        // Boundary GOPs are short; give them more bits than the source average
        // so the re-encoded frames are not visibly softer than the copied ones.
        let sourceRate = reference.estimatedDataRate > 0 ? Double(reference.estimatedDataRate) : 12_000_000
        var properties: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: false,
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_ProfileLevel: profile,
            kVTCompressionPropertyKey_AverageBitRate: Int(max(4_000_000, sourceRate * 1.5)),
            kVTCompressionPropertyKey_MaxKeyFrameInterval: 1_000_000
        ]
        let colorKeys: [(CFString, CFString)] = [
            (kCMFormatDescriptionExtension_ColorPrimaries, kVTCompressionPropertyKey_ColorPrimaries),
            (kCMFormatDescriptionExtension_TransferFunction, kVTCompressionPropertyKey_TransferFunction),
            (kCMFormatDescriptionExtension_YCbCrMatrix, kVTCompressionPropertyKey_YCbCrMatrix)
        ]
        for (extensionKey, propertyKey) in colorKeys {
            if let value = CMFormatDescriptionGetExtension(description, extensionKey: extensionKey) {
                properties[propertyKey] = value
            }
        }
        for (key, value) in properties {
            VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
        }
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    func invalidate() {
        VTCompressionSessionInvalidate(session)
    }

    func encode(
        source: SmartCutVideoSource,
        presentationTimes: [CMTime],
        shift: CMTime,
        decodeDelay: CMTime
    ) throws -> [CMSampleBuffer] {
        guard let first = presentationTimes.first, let last = presentationTimes.last else { return [] }
        let halfFrame = CMTimeMultiplyByRatio(source.frameDuration, multiplier: 1, divisor: 2)
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: source.asset)
        } catch {
            throw SmartCutVideoExportError.readerFailed(error.localizedDescription)
        }
        // Start decoding at a keyframe strictly before the first target
        // frame. On the generated H.264 fixture the first buffer a
        // decoded-output reader returns carried the previous frame's image
        // under its own timestamp, whether the range began mid-GOP or on a
        // keyframe; starting one GOP early makes that first buffer one we
        // skip, so every re-encoded cut starts on the right frame.
        let table = source.table
        let keyframePTS = table.presentationTimes.indices
            .filter { table.isSync[$0] && table.presentationTimes[$0] < first - halfFrame }
            .map { table.presentationTimes[$0] }
            .max() ?? .zero
        reader.timeRange = CMTimeRange(start: keyframePTS, end: last + halfFrame)
        let output = AVAssetReaderTrackOutput(
            track: source.track,
            outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]
        )
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw SmartCutVideoExportError.readerFailed(reader.error?.localizedDescription ?? "decode start")
        }
        defer { reader.cancelReading() }

        collector.reset()
        var remaining = presentationTimes[...]
        var isFirstFrame = true
        while let target = remaining.first, let buffer = output.copyNextSampleBuffer() {
            if Task.isCancelled { throw SmartCutVideoExportError.cancelled }
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(buffer) else { continue }
            let pts = CMSampleBufferGetPresentationTimeStamp(buffer)
            guard pts >= target - halfFrame else { continue }
            remaining = remaining.drop(while: { $0 < pts - halfFrame })
            guard let matched = remaining.first, CMTimeAbsoluteValue(matched - pts) <= halfFrame else { continue }
            remaining = remaining.dropFirst()
            let duration = remaining.first.map { $0 - matched } ?? source.frameDuration
            let properties: CFDictionary? = isFirstFrame
                ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
                : nil
            isFirstFrame = false
            let status = VTCompressionSessionEncodeFrame(
                session,
                imageBuffer: pixelBuffer,
                presentationTimeStamp: matched + shift,
                duration: duration,
                frameProperties: properties,
                infoFlagsOut: nil,
                outputHandler: { [collector] status, _, sample in
                    collector.append(status: status, sample: sample)
                }
            )
            guard status == noErr else {
                throw SmartCutVideoExportError.encoderUnavailable("encode \(status)")
            }
        }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        let encoded = try collector.drain()
        return try encoded
            .sorted { CMSampleBufferGetPresentationTimeStamp($0) < CMSampleBufferGetPresentationTimeStamp($1) }
            .map { sample in
                let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                return try SmartCutSampleRetiming.copy(
                    sample,
                    presentationTime: pts,
                    decodeTime: pts - decodeDelay
                )
            }
    }
}

nonisolated final class SmartCutEncodedFrameCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [CMSampleBuffer] = []
    private var failure: OSStatus = noErr

    func reset() {
        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            failure = noErr
        }
    }

    func append(status: OSStatus, sample: CMSampleBuffer?) {
        lock.withLock {
            if status != noErr {
                failure = status
            } else if let sample {
                samples.append(sample)
            }
        }
    }

    func drain() throws -> [CMSampleBuffer] {
        try lock.withLock {
            guard failure == noErr else {
                throw SmartCutVideoExportError.encoderUnavailable("output \(failure)")
            }
            defer { samples.removeAll(keepingCapacity: true) }
            return samples
        }
    }
}

// MARK: - Audio

/// Decodes each clip's audio to PCM, trims it to the exact sample range the
/// clip occupies on the output timeline and fills missing audio with silence,
/// so A/V sync holds across every cut.
nonisolated final class SmartCutAudioFeed: SmartCutSampleProducer {
    private struct Piece {
        let asset: AVAsset
        let outputStartSample: Int64
        let sourceStartSample: Int64
        let sampleCount: Int64
    }

    private let format: SmartCutAudioFormat
    private let sampleRate: Int32
    private let bytesPerFrame: Int
    private let formatDescription: CMAudioFormatDescription?
    private var pieces: [Piece] = []
    private var pieceIndex = 0
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var pendingSourceBuffer: CMSampleBuffer?
    private var pieceEmitted: Int64 = 0
    private var outputCursor: Int64 = 0
    private let chunkFrames: Int64 = 8_192

    init(segments: [SmartCutVideoSegment], plan: SmartCutPlan, format: SmartCutAudioFormat) {
        self.format = format
        sampleRate = Int32(format.sampleRate.rounded())
        bytesPerFrame = MemoryLayout<Float32>.size * format.channelCount
        var basic = AudioStreamBasicDescription(
            mSampleRate: format.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: UInt32(bytesPerFrame),
            mFramesPerPacket: 1,
            mBytesPerFrame: UInt32(bytesPerFrame),
            mChannelsPerFrame: UInt32(format.channelCount),
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var description: CMAudioFormatDescription?
        let layoutData = format.channelLayout
        let layoutSize = layoutData?.count ?? 0
        (layoutData ?? Data()).withUnsafeBytes { raw in
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault,
                asbd: &basic,
                layoutSize: layoutSize,
                layout: layoutSize > 0 ? raw.baseAddress?.assumingMemoryBound(to: AudioChannelLayout.self) : nil,
                magicCookieSize: 0,
                magicCookie: nil,
                extensions: nil,
                formatDescriptionOut: &description
            )
        }
        formatDescription = description

        for (index, segment) in segments.enumerated() {
            guard let firstFrameTime = plan.firstFrameTimeBySegment[index] else { continue }
            let outStart = segment.outputStart.convertScale(sampleRate, method: .roundHalfAwayFromZero).value
            let outEnd = segment.outputEnd.convertScale(sampleRate, method: .roundHalfAwayFromZero).value
            guard outEnd > outStart else { continue }
            pieces.append(Piece(
                asset: segment.asset,
                outputStartSample: outStart,
                sourceStartSample: firstFrameTime.convertScale(sampleRate, method: .roundHalfAwayFromZero).value,
                sampleCount: outEnd - outStart
            ))
        }
    }

    deinit { reader?.cancelReading() }

    func next() throws -> CMSampleBuffer? {
        while pieceIndex < pieces.count {
            if Task.isCancelled { throw SmartCutVideoExportError.cancelled }
            let piece = pieces[pieceIndex]
            if pieceEmitted >= piece.sampleCount {
                reader?.cancelReading()
                reader = nil
                output = nil
                pendingSourceBuffer = nil
                pieceIndex += 1
                pieceEmitted = 0
                continue
            }
            if reader == nil {
                guard outputCursor == piece.outputStartSample else {
                    throw SmartCutVideoExportError.incompatibleSources("audio_timeline_alignment")
                }
                try openReader(for: piece)
            }
            if let buffer = pendingSourceBuffer ?? output?.copyNextSampleBuffer() {
                pendingSourceBuffer = nil
                if let sample = try trimmed(buffer, piece: piece) { return sample }
                continue
            }
            if reader?.status == .failed {
                throw SmartCutVideoExportError.readerFailed(reader?.error?.localizedDescription ?? "audio read")
            }
            if reader?.status == .cancelled {
                throw SmartCutVideoExportError.cancelled
            }
            // Source audio ran out (or the clip has none): pad with silence.
            output = nil
            let frames = min(chunkFrames, piece.sampleCount - pieceEmitted)
            return try makeBuffer(bytes: Data(count: Int(frames) * bytesPerFrame), frames: frames)
        }
        return nil
    }

    private func openReader(for piece: Piece) throws {
        let placeholder = try AVAssetReader(asset: piece.asset)
        reader = placeholder
        guard let track = piece.asset.tracks(withMediaType: .audio).first else {
            output = nil
            return
        }
        // A short seek after a missing AAC packet can return PCM one packet
        // early under the requested presentation timestamp. Decode across a
        // wider local window, then trim by source PTS; preroll never enters
        // the output. The 30-second AAC fixture catches the 1,024-sample slip.
        let readerStart = max(0, piece.sourceStartSample - Int64(sampleRate) * 3)
        placeholder.timeRange = CMTimeRange(
            start: CMTime(value: readerStart, timescale: sampleRate),
            duration: CMTime(value: piece.sourceStartSample + piece.sampleCount
                + Int64(sampleRate) / 10 - readerStart, timescale: sampleRate)
        )
        var readerSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount
        ]
        if let layout = format.channelLayout {
            readerSettings[AVChannelLayoutKey] = layout
        }
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: readerSettings)
        trackOutput.alwaysCopiesSampleData = false
        guard placeholder.canAdd(trackOutput) else {
            throw SmartCutVideoExportError.readerFailed("audio input rejected")
        }
        placeholder.add(trackOutput)
        guard placeholder.startReading() else {
            throw SmartCutVideoExportError.readerFailed(placeholder.error?.localizedDescription ?? "audio start")
        }
        output = trackOutput
    }

    private func trimmed(_ buffer: CMSampleBuffer, piece: Piece) throws -> CMSampleBuffer? {
        let frames = Int64(CMSampleBufferGetNumSamples(buffer))
        guard frames > 0, let block = CMSampleBufferGetDataBuffer(buffer) else { return nil }
        let bufferStart = CMSampleBufferGetPresentationTimeStamp(buffer)
            .convertScale(sampleRate, method: .roundHalfAwayFromZero).value
        let wantedStart = piece.sourceStartSample + pieceEmitted
        let wantedEnd = piece.sourceStartSample + piece.sampleCount
        let bufferEnd = bufferStart + frames
        guard bufferEnd > wantedStart, bufferStart < wantedEnd else {
            return bufferStart >= wantedEnd ? try finishPieceEarly() : nil
        }
        if bufferStart > wantedStart {
            // Preserve a delayed track's real silence without allocating its
            // entire (potentially minutes-long) gap in one buffer.
            pendingSourceBuffer = buffer
            let count = min(chunkFrames, bufferStart - wantedStart)
            return try makeBuffer(bytes: Data(count: Int(count) * bytesPerFrame), frames: count)
        }
        let copyStart = max(bufferStart, wantedStart)
        let copyEnd = min(bufferEnd, wantedEnd)
        let offset = Int(copyStart - bufferStart) * bytesPerFrame
        let length = Int(copyEnd - copyStart) * bytesPerFrame
        var chunk = Data(count: length)
        let status = chunk.withUnsafeMutableBytes { raw in
            CMBlockBufferCopyDataBytes(block, atOffset: offset, dataLength: length, destination: raw.baseAddress!)
        }
        guard status == noErr else { throw SmartCutVideoExportError.readerFailed("audio copy \(status)") }
        return try makeBuffer(bytes: chunk, frames: Int64(chunk.count / bytesPerFrame))
    }

    private func finishPieceEarly() throws -> CMSampleBuffer? {
        output = nil
        return nil
    }

    private func makeBuffer(bytes: Data, frames: Int64) throws -> CMSampleBuffer {
        guard let formatDescription, frames > 0 else {
            throw SmartCutVideoExportError.writerFailed("audio format")
        }
        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: bytes.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: bytes.count,
            flags: kCMBlockBufferAssureMemoryNowFlag,
            blockBufferOut: &block
        )
        guard status == noErr, let block else { throw SmartCutVideoExportError.writerFailed("audio block") }
        status = bytes.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(
                with: raw.baseAddress!,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: bytes.count
            )
        }
        guard status == noErr else { throw SmartCutVideoExportError.writerFailed("audio fill") }
        var sample: CMSampleBuffer?
        status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: formatDescription,
            sampleCount: CMItemCount(frames),
            presentationTimeStamp: CMTime(value: outputCursor, timescale: sampleRate),
            packetDescriptions: nil,
            sampleBufferOut: &sample
        )
        guard status == noErr, let sample else { throw SmartCutVideoExportError.writerFailed("audio sample") }
        outputCursor += frames
        pieceEmitted += frames
        return sample
    }
}

// MARK: - Subtitle track

/// Builds a contiguous 3GPP timed-text (`tx3g`) track: one sample per cue and
/// empty samples in the gaps, which players expose as a selectable subtitle.
nonisolated enum SmartCutSubtitleTrack {
    struct Samples {
        let formatDescription: CMFormatDescription?
        let buffers: [CMSampleBuffer]
        let cueSampleCount: Int
    }

    static func normalizedCues(_ cues: [SmartCutSubtitleCue], duration: CMTime) -> [SmartCutSubtitleCue] {
        let ordered = cues
            .map { SmartCutSubtitleCue(start: max(.zero, $0.start), end: min(duration, $0.end), text: $0.text) }
            .filter { $0.end > $0.start && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.start < $1.start }
        var cursor = CMTime.zero
        var normalized: [SmartCutSubtitleCue] = []
        for (index, cue) in ordered.enumerated() {
            let start = max(cue.start, cursor)
            let nextStart = index + 1 < ordered.count ? ordered[index + 1].start : duration
            let end = min(cue.end, max(start, nextStart))
            guard end > start else { continue }
            normalized.append(.init(start: start, end: end, text: cue.text))
            cursor = end
        }
        return normalized
    }

    static func sampleBuffers(cues: [SmartCutSubtitleCue], duration: CMTime) throws -> Samples {
        let ordered = normalizedCues(cues, duration: duration)
        guard !ordered.isEmpty else {
            return Samples(formatDescription: nil, buffers: [], cueSampleCount: 0)
        }
        let description = try formatDescription()
        var buffers: [CMSampleBuffer] = []
        var cursor = CMTime.zero
        var cueCount = 0
        for (index, cue) in ordered.enumerated() {
            let start = max(cue.start, cursor)
            let nextStart = index + 1 < ordered.count ? ordered[index + 1].start : duration
            let end = min(cue.end, max(start, nextStart))
            guard end > start else { continue }
            if start > cursor {
                buffers.append(try sample(text: "", start: cursor, end: start, description: description))
            }
            buffers.append(try sample(text: cue.text, start: start, end: end, description: description))
            cueCount += 1
            cursor = end
        }
        if duration > cursor {
            buffers.append(try sample(text: "", start: cursor, end: duration, description: description))
        }
        return Samples(formatDescription: description, buffers: buffers, cueSampleCount: cueCount)
    }

    static func sampleEntryData(fontName: String = "Helvetica", fontSize: UInt8 = 24) -> Data {
        let name = Array(fontName.utf8.prefix(255))
        let fontTableSize = 8 + 2 + 2 + 1 + name.count
        var data = Data()
        func u8(_ value: UInt8) { data.append(value) }
        func u16(_ value: UInt16) { data.append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xff)]) }
        func u32(_ value: UInt32) { u16(UInt16(value >> 16)); u16(UInt16(value & 0xffff)) }
        u32(UInt32(46 + fontTableSize))
        data.append(contentsOf: Array("tx3g".utf8))
        data.append(contentsOf: [0, 0, 0, 0, 0, 0])
        u16(1) // data reference index
        u32(0) // display flags
        u8(1) // horizontal justification: center
        u8(0xff) // vertical justification: bottom (-1)
        data.append(contentsOf: [0, 0, 0, 0]) // background RGBA
        u16(0); u16(0); u16(0); u16(0) // default text box
        u16(0); u16(0); u16(1); u8(0); u8(fontSize) // style record
        data.append(contentsOf: [255, 255, 255, 255]) // text RGBA
        u32(UInt32(fontTableSize))
        data.append(contentsOf: Array("ftab".utf8))
        u16(1); u16(1); u8(UInt8(name.count))
        data.append(contentsOf: name)
        return data
    }

    private static func formatDescription() throws -> CMFormatDescription {
        let data = sampleEntryData()
        var description: CMFormatDescription?
        let status = data.withUnsafeBytes { raw in
            CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData(
                allocator: kCFAllocatorDefault,
                bigEndianTextDescriptionData: raw.bindMemory(to: UInt8.self).baseAddress!,
                size: data.count,
                flavor: nil,
                mediaType: kCMMediaType_Subtitle,
                formatDescriptionOut: &description
            )
        }
        guard status == noErr, let description else {
            throw SmartCutVideoExportError.writerFailed("tx3g description \(status)")
        }
        return description
    }

    private static func sample(
        text: String,
        start: CMTime,
        end: CMTime,
        description: CMFormatDescription
    ) throws -> CMSampleBuffer {
        let utf8 = Array(text.utf8.prefix(Int(UInt16.max)))
        var payload = Data([UInt8(utf8.count >> 8), UInt8(utf8.count & 0xff)])
        payload.append(contentsOf: utf8)
        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: payload.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: payload.count,
            flags: kCMBlockBufferAssureMemoryNowFlag,
            blockBufferOut: &block
        )
        guard status == noErr, let block else { throw SmartCutVideoExportError.writerFailed("tx3g block") }
        status = payload.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(
                with: raw.baseAddress!,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: payload.count
            )
        }
        guard status == noErr else { throw SmartCutVideoExportError.writerFailed("tx3g fill") }
        var timing = CMSampleTimingInfo(duration: end - start, presentationTimeStamp: start, decodeTimeStamp: .invalid)
        var size = payload.count
        var sample: CMSampleBuffer?
        status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: description,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &size,
            sampleBufferOut: &sample
        )
        guard status == noErr, let sample else { throw SmartCutVideoExportError.writerFailed("tx3g sample") }
        return sample
    }
}
