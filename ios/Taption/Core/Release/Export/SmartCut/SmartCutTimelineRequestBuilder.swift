import CoreMedia
import Foundation

/// Maps the edited NLE timeline onto `SmartCutVideoExporter` input (LLC929F253).
///
/// Smart cut copies source samples, so it can only express a hard-cut main
/// video track: clips back to back from frame 0 with no gaps, overlaps,
/// transitions or filler. Anything else is rejected before export starts so
/// the caller can tell the user instead of writing a wrong file.
nonisolated enum SmartCutTimelineRequestBuilder {
    /// FrameTimeQuantizer clamps rates outside this range. Reject them before
    /// quantization so duration checks cannot silently use a different rate.
    private static let minimumSupportedFPS = 1.0
    private static let maximumSupportedFPS = 240.0

    enum Rejection: Error, Equatable {
        case noClips
        case unsupportedClip(clipID: String)
        case gapOrOverlap(clipID: String)
    }

    struct ClipRange: Equatable {
        let clipID: String
        let sourceStart: CMTime
        let sourceEnd: CMTime
        let outputStart: CMTime
        let outputEnd: CMTime
    }

    /// 600 000 ticks/s represent 23.976/24/25/29.97/30/50/59.94/60 fps frame
    /// boundaries exactly (1001/60000 s = 10 010 ticks).
    static let timeScale: CMTimeScale = 600_000

    static func time(frame: Int, fps: Double) -> CMTime {
        CMTime(
            seconds: FrameClockSync.time(for: frame, fps: fps),
            preferredTimescale: timeScale
        )
    }

    static func clipRanges(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) throws -> [ClipRange] {
        guard !clips.isEmpty else { throw Rejection.noClips }
        let ordered = clips.sorted {
            ($0.timelineStartFrame, $0.order) < ($1.timelineStartFrame, $1.order)
        }
        guard isSupportedFPS(timelineFPS) else {
            throw Rejection.unsupportedClip(clipID: ordered[0].id)
        }
        let timelineRate = FrameTimeQuantizer.rate(for: timelineFPS)
        guard timelineRate.numerator > 0, timelineRate.denominator > 0 else {
            throw Rejection.unsupportedClip(clipID: ordered[0].id)
        }
        var ranges: [ClipRange] = []
        ranges.reserveCapacity(ordered.count)
        var expectedStartFrame = 0
        for clip in ordered {
            guard clip.kind == .video,
                  clip.timelineTrackType == "video",
                  clip.timelineTrackOrder == 0,
                  isSupportedFPS(clip.fps),
                  clip.sourceEndFrame > clip.sourceStartFrame else {
                throw Rejection.unsupportedClip(clipID: clip.id)
            }
            let sourceRate = FrameTimeQuantizer.rate(for: clip.fps)
            guard sourceRate.numerator > 0, sourceRate.denominator > 0,
                  let timelineFrameCount = positiveFrameCount(
                    from: clip.timelineStartFrame,
                    to: clip.timelineEndFrame
                  ),
                  let sourceFrameCount = positiveFrameCount(
                    from: clip.sourceStartFrame,
                    to: clip.sourceEndFrame
                  ),
                  let timelineDuration = rationalTime(
                    frameCount: timelineFrameCount,
                    rate: timelineRate
                  ),
                  let sourceDuration = rationalTime(
                    frameCount: sourceFrameCount,
                    rate: sourceRate
                  ),
                  CMTimeCompare(timelineDuration, sourceDuration) == 0,
                  let sourceStart = rationalTime(frame: clip.sourceStartFrame, rate: sourceRate),
                  let sourceEnd = rationalTime(frame: clip.sourceEndFrame, rate: sourceRate),
                  let outputStart = rationalTime(frame: clip.timelineStartFrame, rate: timelineRate),
                  let outputEnd = rationalTime(frame: clip.timelineEndFrame, rate: timelineRate) else {
                throw Rejection.unsupportedClip(clipID: clip.id)
            }
            guard clip.timelineStartFrame == expectedStartFrame else {
                throw Rejection.gapOrOverlap(clipID: clip.id)
            }
            ranges.append(ClipRange(
                clipID: clip.id,
                sourceStart: sourceStart,
                sourceEnd: sourceEnd,
                outputStart: outputStart,
                outputEnd: outputEnd
            ))
            expectedStartFrame = clip.timelineEndFrame
        }
        return ranges
    }

    private static func positiveFrameCount(from start: Int, to end: Int) -> Int64? {
        let (count, overflow) = end.subtractingReportingOverflow(start)
        guard !overflow, count > 0 else { return nil }
        return Int64(count)
    }

    private static func isSupportedFPS(_ fps: Double) -> Bool {
        fps.isFinite && fps >= minimumSupportedFPS && fps <= maximumSupportedFPS
    }

    private static func rationalTime(frame: Int, rate: FrameTimeRate) -> CMTime? {
        let (value, overflow) = Int64(frame).multipliedReportingOverflow(by: Int64(rate.denominator))
        guard !overflow, rate.numerator > 0 else { return nil }
        let result = CMTime(value: value, timescale: rate.numerator)
        return result.isNumeric ? result : nil
    }

    private static func rationalTime(frameCount: Int64, rate: FrameTimeRate) -> CMTime? {
        let (value, overflow) = frameCount.multipliedReportingOverflow(by: Int64(rate.denominator))
        guard !overflow, frameCount > 0, rate.numerator > 0 else { return nil }
        let result = CMTime(value: value, timescale: rate.numerator)
        return result.isNumeric ? result : nil
    }

    /// Timeline subtitles as soft-subtitle cues; silence rows and blank text
    /// are not cues.
    static func cues(subtitles: [SubtitleSegment], fps: Double) -> [SmartCutSubtitleCue] {
        subtitles.compactMap { segment in
            guard !segment.isGap else { return nil }
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            guard range.upperBound > range.lowerBound else { return nil }
            return SmartCutSubtitleCue(
                start: time(frame: range.lowerBound, fps: fps),
                end: time(frame: range.upperBound, fps: fps),
                text: text
            )
        }
        .sorted { $0.start < $1.start }
    }

    /// `<source>_cut_01.mov`. Preserve Unicode; remove path/control characters
    /// and reserve enough UTF-8 bytes for the suffix on Files providers.
    static func outputFilename(baseName: String, sequence: Int = 1) -> String {
        let stem = (baseName as NSString).deletingPathExtension
        let scalars = stem.unicodeScalars.map { scalar -> String in
            CharacterSet.controlCharacters.contains(scalar) || scalar == "/" || scalar == "\\"
                ? "_" : String(scalar)
        }
        var name = scalars.joined().precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name == "." || name == ".." { name = "FINALiER" }
        let suffix = String(format: "_cut_%02lld.mov", Int64(max(1, sequence)))
        while name.utf8.count + suffix.utf8.count > 240 { name.removeLast() }
        return name + suffix
    }
}
