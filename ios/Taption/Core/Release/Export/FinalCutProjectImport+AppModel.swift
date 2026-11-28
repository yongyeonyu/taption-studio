import CryptoKit
import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

/// Maps a parsed FCPXML project onto Taption's in-app clip/subtitle model so a
/// project saved as FCPXML can be reopened in the app (the "load" half of the
/// FCPXML-native round trip). Cut positions come straight from the spine (clip
/// adjacency); app-only edit status is layered on separately from the paired
/// edit-environment file (`TaptionEditEnvironment`).
extension FinalCutProjectImport {
    nonisolated struct ReconstructedProject: Equatable, Sendable {
        let clips: [AISSProjectMappedClip]
        let subtitles: [SubtitleSegment]
        let transitions: [NLEClipTransition]
        let unsupportedTransitionLocations: [Int]
    }

    /// Authoritative per-clip lineage recovered from the Taption project sidecar
    /// (`TaptionFCPXMLProjectAssetState.ClipState`), aligned by spine index to the
    /// parsed FCPXML clips. The interoperable FCPXML spine cannot carry Taption's
    /// per-instance lineage token or the real source media length, so when a
    /// validated sidecar is present the loader passes those exact values here to
    /// restore the in-app identity precisely (rev430 atomic C). A nil field falls
    /// back to the deterministic reconstruction rule below, so an older sidecar
    /// (written before this metadata existed) still opens.
    ///
    /// The alignment fields (`sourceURL`/`timelineStart`/`sourceStart`/`duration`)
    /// are the same `ClipState` geometry the spine either drops or reorders. They
    /// are not restored onto the clip — they exist only to prove this sidecar entry
    /// really corresponds to the spine clip at its index before the lineage above is
    /// trusted. The spine re-sorts clips by timeline start, drops URL-less clips and
    /// collapses the single-clip placeholder, so an index match alone is not proof.
    nonisolated struct ClipSourceLineage: Equatable, Sendable {
        let stableClipID: String?
        let sourceInstanceID: String?
        let sourceMediaFrameCount: Int?
        let sourceURL: String?
        let timelineStart: TimeInterval
        let sourceStart: TimeInterval
        let duration: TimeInterval

        nonisolated init(
            stableClipID: String? = nil,
            sourceInstanceID: String?,
            sourceMediaFrameCount: Int?,
            sourceURL: String?,
            timelineStart: TimeInterval,
            sourceStart: TimeInterval,
            duration: TimeInterval
        ) {
            self.stableClipID = stableClipID
            self.sourceInstanceID = sourceInstanceID
            self.sourceMediaFrameCount = sourceMediaFrameCount
            self.sourceURL = sourceURL
            self.timelineStart = timelineStart
            self.sourceStart = sourceStart
            self.duration = duration
        }
    }

    /// - Parameter authoritativeLineage: exact per-clip lineage from the Taption
    ///   sidecar, index-aligned to `project.clips`. Trusted only when it aligns to
    ///   the parsed spine clip-for-clip — same count AND every entry's source and
    ///   timeline geometry matches the spine clip at its index. A single mismatch
    ///   rejects the WHOLE array (no partial trust) and the deterministic fallback
    ///   below is used for every clip.
    nonisolated static func reconstruct(
        _ project: ParsedProject,
        authoritativeLineage: [ClipSourceLineage]? = nil
    ) -> ReconstructedProject {
        let fps = project.fps
        func seconds(_ frame: Int) -> TimeInterval {
            FrameTimeQuantizer.time(for: frame, fps: fps)
        }

        // Trust the sidecar lineage only when it aligns to the parsed spine
        // clip-for-clip: same count AND every entry's resolved source + timeline
        // geometry matches the spine clip at its index. The interoperable spine
        // re-sorts clips by timeline start, drops URL-less clips and collapses the
        // single full-length placeholder, so an equal count alone does not prove
        // that sidecar entry `i` is spine clip `i`. A single mismatch rejects the
        // WHOLE array (no partial trust) so a corrupted or clip-for-clip-misaligned
        // sidecar can never bind the wrong lineage token or media length onto a clip.
        let lineage = Self.alignedAuthoritativeLineage(
            authoritativeLineage,
            project: project,
            fps: fps
        )
        let canonicalTimelineStarts = Self.canonicalTimelineStartFrames(project)

        // Owner 2026-07-25 ("클립에 해당하는 영상의 끝까지 늘어나게 해줘"): the
        // interoperable spine carries no media length, and a clip whose media
        // length defaults to its own covered range reports ZERO trailing room —
        // so a reopened project could never reveal material again, and the only
        // frames a clip could get back were the ones it had just given up.
        //
        // Every clip cut from one asset proves, collectively, how far that media
        // reaches: the furthest source out-point any sibling references is a
        // guaranteed floor for the shared media length. Claiming it restores the
        // usual "one video, many cuts" project without ever asserting frames no
        // clip actually references. The sidecar (when present and aligned) stays
        // authoritative whenever it knows MORE than that floor.
        var mediaFrameCountFloorByAssetRef: [String: Int] = [:]
        for clip in project.clips {
            let sourceEndFrame = clip.sourceStartFrame + clip.durationFrame
            mediaFrameCountFloorByAssetRef[clip.assetRef] = max(
                mediaFrameCountFloorByAssetRef[clip.assetRef] ?? 0,
                sourceEndFrame
            )
        }

        let clips: [AISSProjectMappedClip] = project.clips.enumerated().map { index, clip in
            let timelineStartFrame = canonicalTimelineStarts[index]
            let timelineEndFrame = timelineStartFrame + clip.durationFrame
            let sourceEndFrame = clip.sourceStartFrame + clip.durationFrame
            let canonicalSource = project.assetSources[clip.assetRef]
            let sourceURL = canonicalSource.flatMap { URL(string: $0) }
            let authoritative = lineage?[index]
            let sourceMediaFrameCount = max(
                authoritative?.sourceMediaFrameCount ?? 0,
                mediaFrameCountFloorByAssetRef[clip.assetRef] ?? sourceEndFrame
            )
            return AISSProjectMappedClip(
                id: authoritative?.stableClipID ?? "fcpxml_clip_\(index)",
                order: index,
                kind: .video,
                sourceURL: sourceURL,
                displayName: clip.name,
                timelineStartFrame: timelineStartFrame,
                timelineEndFrame: timelineEndFrame,
                timelineStart: seconds(timelineStartFrame),
                timelineEnd: seconds(timelineEndFrame),
                sourceFrameCount: clip.durationFrame,
                sourceDuration: seconds(clip.durationFrame),
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: sourceEndFrame,
                sourceStart: seconds(clip.sourceStartFrame),
                sourceEnd: seconds(sourceEndFrame),
                // Real source media length is app-only metadata the FCPXML spine
                // drops. When the sidecar preserved it, use it so the direct-open
                // classifier can tell a genuine full-length split (cover == media)
                // from a tail-trimmed one (cover < media); otherwise fall back to
                // the furthest out-point the asset's own clips prove (rev430
                // atomic C, extended 2026-07-25 for the trailing-lengthen room).
                sourceMediaFrameCount: sourceMediaFrameCount,
                fps: fps,
                sourceSize: nil,
                // Per-instance lineage (KPD-154 #5). Prefer the sidecar's exact
                // token so split siblings restore ONE shared instance and
                // independently re-added same-file instances stay distinct. Absent
                // that, derive a deterministic token from the resolved source and
                // its asset resource ref: clips sharing one `<asset>` resource are
                // one logical import instance (a single video split into N pieces),
                // while a different asset resource — even the same URL — or a
                // different source stays a separate instance. Stable across reopen,
                // no UUID churn (rev430 atomic C, revises the earlier fresh-UUID
                // behavior that blocked the pure-split direct-open route).
                sourceInstanceID: authoritative?.sourceInstanceID
                    ?? Self.reconstructedSourceInstanceID(
                        assetRef: clip.assetRef,
                        canonicalSource: canonicalSource,
                        clipIndex: index
                    )
            )
        }

        let subtitles: [SubtitleSegment] = project.captions.enumerated().map { index, caption in
            // Sequence position = owning clip's timeline start + the title's
            // clip-local offset. A caption in a gap adds the gap's timeline
            // start (REVFIX1128 #9); one with no parent uses its offset.
            let clipTimelineStart: Int
            if let clipIndex = caption.ownerClipIndex, project.clips.indices.contains(clipIndex) {
                clipTimelineStart = project.clips[clipIndex].timelineStartFrame
            } else {
                clipTimelineStart = caption.gapTimelineStartFrame ?? 0
            }
            let startSeqFrame = clipTimelineStart + caption.clipLocalOffsetFrame
            let endSeqFrame = startSeqFrame + max(1, caption.durationFrame)
            return SubtitleSegment(
                index: index + 1,
                start: seconds(startSeqFrame),
                end: seconds(endSeqFrame),
                text: caption.text,
                source: "fcpxml_import"
            )
        }

        let transitions = project.transitions.compactMap { transition -> NLEClipTransition? in
            guard let kind = transition.supportedVideoKind,
                  transition.durationFrame > 0,
                  clips.indices.contains(transition.leftClipIndex),
                  clips.indices.contains(transition.rightClipIndex) else {
                return nil
            }
            return NLEClipTransition(
                leftClipID: clips[transition.leftClipIndex].id,
                rightClipID: clips[transition.rightClipIndex].id,
                kind: kind,
                audioMode: transition.hasSupportedAudioCrossfade ? .equalPower : .none,
                durationFrames: transition.durationFrame
            )
        }
        let unsupportedTransitionLocations = project.transitions.compactMap { transition -> Int? in
            let hasUnsupportedVideo = transition.supportedVideoKind == nil
            let hasUnsupportedAudio = transition.audioEffectName != nil
                && !transition.hasSupportedAudioCrossfade
            guard hasUnsupportedVideo || hasUnsupportedAudio,
                  project.clips.indices.contains(transition.rightClipIndex) else {
                return nil
            }
            let right = project.clips[transition.rightClipIndex]
            return right.timelineStartFrame + transition.durationFrame / 2
        }

        return ReconstructedProject(
            clips: clips,
            subtitles: subtitles,
            transitions: transitions,
            unsupportedTransitionLocations: unsupportedTransitionLocations
        )
    }

    /// Deterministic per-import-instance lineage token used when the Taption
    /// sidecar did not preserve an exact one. Clips whose asset resource ref
    /// resolves to the same canonical source get one shared token (a single video
    /// split into N contiguous pieces is one instance); a different resource ref —
    /// even for the same URL — or a different source produces a different token, so
    /// distinct re-adds, different track/source refs and multi-source spines never
    /// collapse. Keyed on the digest of `ref` + resolved source, so it is stable
    /// across repeated reopen with no random churn.
    ///
    /// Fail-closed for legacy/foreign spines: a clip with no resource ref or no
    /// resolvable source cannot prove shared lineage, so it gets a per-clip token
    /// (deterministic by spine index) that keeps it out of the shared-source
    /// identity — the direct-open route stays off and it plays through the
    /// composition, exactly as before.
    private nonisolated static func reconstructedSourceInstanceID(
        assetRef: String,
        canonicalSource: String?,
        clipIndex: Int
    ) -> String {
        let ref = assetRef.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = (canonicalSource ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ref.isEmpty, !source.isEmpty else {
            return "fcpxml_import_instance_orphan_\(clipIndex)"
        }
        let digest = SHA256.hash(data: Data("\(ref)\n\(source)".utf8))
            .prefix(8)
            .map { String(format: "%02x", $0) }
            .joined()
        return "fcpxml_import_instance_\(digest)"
    }

    /// Returns the authoritative sidecar lineage only when it aligns to the parsed
    /// spine clip-for-clip; otherwise `nil` so the deterministic rule applies to
    /// every clip. Alignment requires the exact same count and, at every index, a
    /// matching resolved source and timeline/source/duration geometry. This is
    /// all-or-nothing (no partial trust): one misaligned entry rejects the whole
    /// array, because a lineage token or media length bound to the wrong clip could
    /// otherwise collapse distinct instances into a false single-source identity or
    /// misread a trim as a full-length cover (rev430 atomic C).
    private nonisolated static func alignedAuthoritativeLineage(
        _ lineage: [ClipSourceLineage]?,
        project: ParsedProject,
        fps: Double
    ) -> [ClipSourceLineage]? {
        guard let lineage, lineage.count == project.clips.count else { return nil }
        let canonicalStarts = canonicalTimelineStartFrames(project)
        for (index, clip) in project.clips.enumerated()
        where !Self.lineageEntryAligns(
            lineage[index],
            with: clip,
            canonicalTimelineStartFrame: canonicalStarts[index],
            project: project,
            fps: fps
        ) {
            return nil
        }
        return lineage
    }

    /// One sidecar entry aligns to one spine clip when their resolved source and
    /// timeline placement agree. Source is compared as the exact canonical string
    /// (both are the standardized absolute media reference); timeline start, source
    /// in-point and covered duration are compared in the frame domain with a
    /// one-frame tolerance for floor/ceil quantization.
    private nonisolated static func lineageEntryAligns(
        _ entry: ClipSourceLineage,
        with clip: ParsedClip,
        canonicalTimelineStartFrame: Int,
        project: ParsedProject,
        fps: Double
    ) -> Bool {
        // Resolved source must match. A spine clip always resolves to an `<asset>`
        // source, so a sidecar entry with no URL — or a different URL — cannot be
        // this clip. This is what keeps two same-file re-adds from adopting each
        // other's lineage: the timeline geometry below tells their positions apart.
        let sidecarSource = entry.sourceURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let canonicalSource = (project.assetSources[clip.assetRef] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sidecarSource.isEmpty, !canonicalSource.isEmpty, sidecarSource == canonicalSource else {
            return false
        }
        // Timeline placement, source in-point and covered length must match the
        // spine frames (the exporter floors offsets/in-points and ceils durations).
        return Self.frameMatches(entry.timelineStart, canonicalTimelineStartFrame, fps: fps, mode: .floor)
            && Self.frameMatches(entry.sourceStart, clip.sourceStartFrame, fps: fps, mode: .floor)
            && Self.frameMatches(entry.duration, clip.durationFrame, fps: fps, mode: .ceil, minimum: 1)
    }

    private nonisolated static func canonicalTimelineStartFrames(
        _ project: ParsedProject
    ) -> [Int] {
        guard !project.clips.isEmpty else { return [] }
        var starts = Array(repeating: 0, count: project.clips.count)
        starts[0] = max(0, project.clips[0].timelineStartFrame)
        for index in project.clips.indices.dropFirst() {
            let previous = project.clips[index - 1]
            let current = project.clips[index]
            let projectedGap = current.timelineStartFrame
                - (previous.timelineStartFrame + previous.durationFrame)
            starts[index] = starts[index - 1]
                + previous.durationFrame
                + max(0, projectedGap)
        }
        return starts
    }

    /// Frame-domain equality with a one-frame tolerance. The sidecar stores the
    /// same seconds the exporter quantized, so a genuine save matches exactly; the
    /// tolerance only absorbs floating-point corners (e.g. NTSC rates) without ever
    /// admitting a reordered or differently-placed clip (those differ by far more).
    private nonisolated static func frameMatches(
        _ seconds: TimeInterval,
        _ spineFrame: Int,
        fps: Double,
        mode: FrameRoundingMode,
        minimum: Int = 0
    ) -> Bool {
        let expected = max(minimum, FrameClockSync.frame(for: seconds, fps: fps, mode: mode))
        return abs(expected - spineFrame) <= 1
    }
}
