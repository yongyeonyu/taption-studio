import CoreGraphics
import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    func nleMultisourceExportDisplayName(clipCount: Int) -> String {
        let sourceName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return sourceName.isEmpty ? "\(clipCount) clips" : sourceName
    }

    nonisolated static func nleMultisourceWaveformCacheKey(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        transitions: [NLEClipTransition] = [],
        transitionDetails: [NLEClipTransitionDetails] = [],
        fillerState: TaptionTimelineFillerState = .empty,
        minimumTimelineFrames: Int = 0
    ) -> String {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        // Clips cut from one source share a file; stat it once per key.
        var mediaIdentityByURL: [URL: String] = [:]
        let clipSignature = clips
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
            .map { clip in
                Self.nleMultisourceWaveformCacheComponent(
                    for: clip,
                    mediaIdentityByURL: &mediaIdentityByURL
                )
            }
            .joined(separator: "|")
        let fillerSignature = fillerState.clips.map {
            [
                Self.cacheEscaped($0.id),
                $0.edge.rawValue,
                String($0.startFrame),
                String($0.endFrame),
                String($0.fpsMilliframe),
                String($0.canvasWidth),
                String($0.canvasHeight)
            ].joined(separator: ":")
        }.joined(separator: "|")
        return [
            "nle",
            "v4",
            "timeline_fps=\(Self.cacheInteger(normalizedTimelineFPS, scale: 1_000))",
            "minimum_frames=\(max(0, minimumTimelineFrames))",
            fillerSignature.isEmpty
                ? "fillers=empty"
                : "fillers=" + fillerSignature,
            clipSignature.isEmpty ? "empty" : clipSignature,
            transitions
                .sorted {
                    if $0.leftClipID == $1.leftClipID {
                        return $0.rightClipID < $1.rightClipID
                    }
                    return $0.leftClipID < $1.leftClipID
                }
                .map {
                    [
                        Self.cacheEscaped($0.leftClipID),
                        Self.cacheEscaped($0.rightClipID),
                        $0.kind.rawValue,
                        $0.audioMode.rawValue,
                        String($0.durationFrames)
                    ].joined(separator: ":")
                }
                .joined(separator: "|"),
            transitionDetails
                .sorted {
                    if $0.pair.leftClipID == $1.pair.leftClipID {
                        return $0.pair.rightClipID < $1.pair.rightClipID
                    }
                    return $0.pair.leftClipID < $1.pair.leftClipID
                }
                .map {
                    let parameters = $0.parameters.map {
                        "\(Self.cacheEscaped($0.key))=\(Self.cacheEscaped($0.value))"
                    }.joined(separator: ",")
                    return [
                        Self.cacheEscaped($0.pair.leftClipID),
                        Self.cacheEscaped($0.pair.rightClipID),
                        String($0.schemaVersion),
                        $0.kind.rawValue,
                        String($0.framesBeforeEditPoint),
                        String($0.framesAfterEditPoint),
                        parameters
                    ].joined(separator: ":")
                }
                .joined(separator: "|")
        ].joined(separator: "|")
    }

    /// How long the playback composition has to be, in drawn frames.
    ///
    /// Two projections shorten the timeline and the composition has to follow
    /// both. A hidden clip contributes no frames (FEAT-027), so the stored total
    /// cannot be used: the composition would be built to the old length and
    /// playback would run into black where the delete is. A dissolve overlaps two
    /// clips, so the drawn clip total cannot be used either — it still counts the
    /// frames the overlap removes, and the composition then outlives the timeline
    /// by exactly the transition length. Measured on the iPad on 2026-10-28: the
    /// player item stayed at 5400 while the timeline was 5385 after a 15-frame
    /// dissolve and 5376 after a 24-frame one.
    ///
    /// The subtitle tail is an *excess* past the end of the picture, not an
    /// absolute frame. A subtitle that runs to the last frame is inside the film
    /// and needs no padding; one that hangs past the end keeps only the part that
    /// hangs, because nothing after the end is shortened. Using the absolute time
    /// is what put the composition back to the pre-dissolve length.
    ///
    /// Nothing changes for a project with no deletes and no dissolves: the
    /// expression reduces to `max(clip total, filler, subtitle tail)`, which is
    /// exactly what it was.
    func nlePlaybackMinimumTimelineFrames() -> Int {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let storedClipTotal = nleTimelineClips.reduce(into: 0) {
            $0 = max($0, $1.timelineEndFrame)
        }
        let fillerTotal = timelineFillerState.totalFrames
        let storedSubtitleTail = subtitles.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        }.max() ?? 0
        // Past the end of the picture is the only part a subtitle adds to the
        // length. Its stored frame is the coordinate the clips are measured in,
        // so the comparison is made there rather than after a projection.
        let subtitleExcess = max(
            0,
            storedSubtitleTail - max(storedClipTotal, fillerTotal)
        )
        return nlePlaybackProjectedTimelineFrames() + subtitleExcess
    }

    /// The drawn clips with the committed transitions applied — the length the
    /// composition is actually built to.
    ///
    /// The overlaps are subtracted from the drawn clip total rather than read off
    /// `projection.totalFrames`, because the planner lays the clips end to end and
    /// a project with an explicit gap is not end to end. The drawn total already
    /// respects the gaps (it is the last drawn clip's end), so removing exactly the
    /// frames the transitions overlap is the same arithmetic in both shapes of
    /// project. A transition whose pair is not adjacent on the drawn timeline is
    /// rejected by the planner and contributes no overlap, which is the right
    /// reading: a dissolve into a clip that is not on screen cannot be played.
    ///
    /// Nothing is deleted and nothing dissolves → the overlaps are empty and this
    /// is `max(drawn clip total, filler)`, the value it always was.
    private func nlePlaybackProjectedTimelineFrames() -> Int {
        let clips = nleTimelineDrawnClips
        let mediaTotal = clips.reduce(into: 0) {
            $0 = max($0, $1.timelineEndFrame)
        }
        // Filler is outside the clips, so an overlap can shorten the film but
        // never the filler that follows it — the same order the clip observer
        // uses when it caches `nleTimelineTotalFrames`.
        let fillerTotal = timelineFillerState.totalFrames
        guard !nleClipTransitions.isEmpty else {
            return max(mediaTotal, fillerTotal)
        }
        let overlapFrames = NLEClipTransitionEngineAdapter.projection(
            clips: clips,
            transitions: nleClipTransitions
        ).overlaps.reduce(0) { $0 + $1.durationFrames }
        return max(max(0, mediaTotal - overlapFrames), fillerTotal)
    }

    private nonisolated static func nleMultisourceWaveformCacheComponent(
        for clip: AISSProjectMappedClip,
        mediaIdentityByURL: inout [URL: String]
    ) -> String {
        let mediaIdentity: String
        if let sourceURL = clip.sourceURL {
            if let cached = mediaIdentityByURL[sourceURL] {
                mediaIdentity = cached
            } else {
                mediaIdentity = Self.cacheMediaIdentity(for: clip)
                mediaIdentityByURL[sourceURL] = mediaIdentity
            }
        } else {
            mediaIdentity = Self.cacheMediaIdentity(for: clip)
        }
        return [
            "id=\(Self.cacheEscaped(clip.id))",
            "kind=\(clip.kind.rawValue)",
            "track=\(Self.cacheEscaped(clip.timelineTrackID)):\(Self.cacheEscaped(clip.timelineTrackType)):\(clip.timelineTrackOrder)",
            "order=\(clip.order)",
            "timeline=\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
            "timeline_time_ms=\(Self.cacheInteger(clip.timelineStart, scale: 1_000))-\(Self.cacheInteger(clip.timelineEnd, scale: 1_000))",
            "source=\(clip.sourceStartFrame)-\(clip.sourceEndFrame)-\(clip.sourceMediaFrameCount)",
            "source_frame_count=\(clip.sourceFrameCount)",
            "source_time_ms=\(Self.cacheInteger(clip.sourceStart, scale: 1_000))-\(Self.cacheInteger(clip.sourceEnd, scale: 1_000))",
            "source_duration_ms=\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))",
            "source_fps=\(Self.cacheInteger(FrameClockSync.normalizeFPS(clip.fps), scale: 1_000))",
            "source_size=\(Self.cacheSizeComponent(clip.sourceSize))",
            "media=\(mediaIdentity)"
        ].joined(separator: ";")
    }

    private nonisolated static func cacheMediaIdentity(for clip: AISSProjectMappedClip) -> String {
        guard let sourceURL = clip.sourceURL else {
            return [
                "nil",
                Self.cacheEscaped(clip.displayName),
                "\(clip.sourceMediaFrameCount)",
                "\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))"
            ].joined(separator: ":")
        }
        let fileURL = sourceURL.standardizedFileURL
        if let identity = WaveformAsyncLoader.canonicalMediaCacheKey(for: fileURL) {
            return Self.cacheEscaped(identity)
        }
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        return [
            "file",
            Self.cacheEscaped(fileURL.path),
            "\(fileSize)",
            "\(modifiedAt)"
        ].joined(separator: ":")
    }

    private nonisolated static func cacheSizeComponent(_ size: CGSize?) -> String {
        guard let size else { return "nil" }
        return "\(Self.cacheInteger(Double(size.width), scale: 1))x\(Self.cacheInteger(Double(size.height), scale: 1))"
    }

    private nonisolated static func cacheInteger(_ value: Double, scale: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }

    private nonisolated static func cacheEscaped(_ value: String) -> String {
        // Clip/track IDs almost never contain an escaped byte; skip the five
        // Foundation replacement passes (x3 per clip) when none is present.
        guard value.utf8.contains(where: {
            $0 == UInt8(ascii: "%") || $0 == UInt8(ascii: "|")
                || $0 == UInt8(ascii: ";") || $0 == UInt8(ascii: ":")
                || $0 == UInt8(ascii: "\n")
        }) else {
            return value
        }
        return value
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "|", with: "%7C")
            .replacingOccurrences(of: ";", with: "%3B")
            .replacingOccurrences(of: ":", with: "%3A")
            .replacingOccurrences(of: "\n", with: "%0A")
    }

    /// A signature of the samples the timeline actually emits — its playback and
    /// waveform output — that is invariant to a *pure same-source split* (inserting
    /// a cut boundary only) but changes for any edit that alters the emitted samples
    /// (trim, delete, ripple, reorder, append, different-source change, speed).
    ///
    /// A split replaces one clip with two contiguous same-source halves whose union
    /// is the original clip. Because this function coalesces consecutive same-source,
    /// timeline- and source-contiguous clips on the same track into one run, the
    /// internal cut position — the only thing a split changes — does not appear in
    /// the signature. `nleMediaOutputUnchanged` therefore returns `true` only when the
    /// two clip sets emit byte-identical media, which is the proof-of-purity gate for
    /// the zero-rebuild / zero-waveform-recompute split route.
    nonisolated static func nleMediaOutputSignature(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> String {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let ordered = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder != rhs.timelineTrackOrder {
                    return lhs.timelineTrackOrder < rhs.timelineTrackOrder
                }
                if lhs.timelineStartFrame != rhs.timelineStartFrame {
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.order < rhs.order
            }
        struct MediaOutputRun {
            let trackKey: String
            let media: String
            let sourceFPS: Int
            var timelineStartFrame: Int
            var timelineEndFrame: Int
            var sourceStartFrame: Int
            var sourceEndFrame: Int
        }
        var runs: [MediaOutputRun] = []
        for clip in ordered {
            let trackKey = [
                Self.cacheEscaped(clip.timelineTrackID),
                Self.cacheEscaped(clip.timelineTrackType),
                "\(clip.timelineTrackOrder)"
            ].joined(separator: ":")
            // I/O-free source identity: two halves of a split share the same
            // `sourceURL`, so the split coalesces; a different source appends a new
            // run. (File size/mod-date are not needed here — the same underlying
            // file cannot change between the before/after of one split operation.)
            let media: String
            if let sourceURL = clip.sourceURL {
                media = "url:\(Self.cacheEscaped(Self.nleRuntimeSourceKey(for: sourceURL)))"
            } else {
                media = "gen:\(Self.cacheEscaped(clip.displayName)):\(clip.sourceMediaFrameCount)"
            }
            let sourceFPS = Self.cacheInteger(FrameClockSync.normalizeFPS(clip.fps), scale: 1_000)
            if var last = runs.last,
               last.trackKey == trackKey,
               last.media == media,
               last.sourceFPS == sourceFPS,
               last.timelineEndFrame == clip.timelineStartFrame,
               last.sourceEndFrame == clip.sourceStartFrame {
                last.timelineEndFrame = clip.timelineEndFrame
                last.sourceEndFrame = clip.sourceEndFrame
                runs[runs.count - 1] = last
            } else {
                runs.append(
                    MediaOutputRun(
                        trackKey: trackKey,
                        media: media,
                        sourceFPS: sourceFPS,
                        timelineStartFrame: clip.timelineStartFrame,
                        timelineEndFrame: clip.timelineEndFrame,
                        sourceStartFrame: clip.sourceStartFrame,
                        sourceEndFrame: clip.sourceEndFrame
                    )
                )
            }
        }
        let body = runs.map { run in
            [
                "track=\(run.trackKey)",
                "tl=\(run.timelineStartFrame)-\(run.timelineEndFrame)",
                "src=\(run.sourceStartFrame)-\(run.sourceEndFrame)",
                "src_fps=\(run.sourceFPS)",
                "media=\(run.media)"
            ].joined(separator: ";")
        }.joined(separator: "|")
        return [
            "nle_media_out",
            "v1",
            "timeline_fps=\(Self.cacheInteger(normalizedTimelineFPS, scale: 1_000))",
            body.isEmpty ? "empty" : body
        ].joined(separator: "|")
    }

    /// Fail-closed proof that two clip sets emit byte-identical media (see
    /// `nleMediaOutputSignature`). Only a proven-pure split earns the zero-rebuild
    /// route; anything else keeps the full composition/waveform rebuild.
    nonisolated static func nleMediaOutputUnchanged(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> Bool {
        nleMediaOutputSignature(clips: previousClips, timelineFPS: timelineFPS)
            == nleMediaOutputSignature(clips: updatedClips, timelineFPS: timelineFPS)
    }

    static func nleMultisourceExportSourceID(
        clips: [AISSProjectMappedClip],
        generation: Int
    ) -> String {
        let clipSignature = clips.map { clip in
            [
                clip.id,
                "\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
                "\(clip.sourceStartFrame)-\(clip.sourceEndFrame)",
                "\(clip.sourceMediaFrameCount)"
            ].joined(separator: ":")
        }
        .joined(separator: "|")
        return "nle_multisource_export:g\(generation):\(clipSignature)"
    }
}
