import CryptoKit
import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    func prepareNLEClipEditProjectionCache(reason: String) {
        let clips = nleTimelineClips
        let subtitles = subtitles
        let transitions = nleClipTransitions
        let transitionDetails = nleClipTransitionDetails
        let fps = nleTimelinePrimaryFPS
        let expectedTimelineRevision = nleTimelineClipsRevision
        let expectedSubtitleRevision = subtitleSourceRevision
        nleClipEditProjectionCacheHydrationTask?.cancel()
        nleClipEditProjectionCacheHydrationTask = Task { [weak self] in
            let projection = await Task.detached(priority: .utility) {
                NLEClipEditSessionEngineAdapter.makeProjectionCache(
                    clips: clips,
                    subtitles: subtitles,
                    transitions: transitions,
                    transitionDetails: transitionDetails,
                    timelineFPS: fps
                )
            }.value
            let projectionMetrics = projection.map(
                NLEClipEditSessionEngineAdapter.projectionCacheMetrics
            )
            guard let self, !Task.isCancelled,
                  self.nleTimelineClipsRevision == expectedTimelineRevision,
                  self.subtitleSourceRevision == expectedSubtitleRevision else {
                return
            }
            self.nleClipEditProjectionCache = projection
            self.logAutomation(
                "nle_clip_edit_projection_cache_prepared",
                fields: [
                    "reason": .string(reason),
                    "clip_count": .int(projectionMetrics?.clipCount ?? 0),
                    "subtitle_count": .int(projectionMetrics?.subtitleCount ?? 0),
                    "subtitle_piece_count": .int(projectionMetrics?.subtitlePieceCount ?? 0),
                    "transition_count": .int(projectionMetrics?.transitionCount ?? 0),
                    "status": .string(projection == nil ? "not_cacheable" : "ok")
                ]
            )
        }
    }

    func recordNLEClipEditProjectionCacheUse(used: Bool) {
        logAutomation(
            "nle_clip_edit_projection_cache_consumed",
            fields: [
                "cache_source": .string(used ? "project_or_prepared" : "rebuilt_at_entry"),
                "clip_count": .int(nleTimelineClips.lazy.filter(\.isVideoTimelineClip).count),
                "status": .string(used ? "hit" : "miss")
            ]
        )
    }

    func scheduleProjectNLEClipEditCacheHydration(
        projectURL: URL,
        canonicalSubtitles: [SubtitleSegment],
        canonicalClips: [AISSProjectMappedClip],
        transitions: [NLEClipTransitionEngineAdapter.Transition],
        transitionDetails: [NLEClipTransitionDetails],
        fps: Double,
        totalFrames: Int
    ) {
        nleClipEditProjectionCacheHydrationTask?.cancel()
        nleClipEditProjectionCache = nil
        let expectedProjectURL = projectURL.standardizedFileURL
        let expectedTimelineRevision = nleTimelineClipsRevision
        let expectedSubtitleRevision = subtitleSourceRevision
        let rate = FrameTimeQuantizer.rate(for: FrameClockSync.normalizeFPS(fps))
        let rationalRate = AISSProjectNLEClipEditCacheStore.RationalRate(
            numerator: Int(rate.numerator),
            denominator: Int(rate.denominator)
        )
        nleClipEditProjectionCacheHydrationTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                let analysisIdentity = Self.nleClipEditAnalysisIdentity()
                let sourceFingerprint = Self.nleClipEditSourceMediaFingerprint(
                    clips: canonicalClips
                )
                let expectedProjection = NLEClipEditSessionEngineAdapter.makeProjectionCache(
                    clips: canonicalClips,
                    subtitles: canonicalSubtitles,
                    transitions: transitions,
                    transitionDetails: transitionDetails,
                    timelineFPS: fps
                )
                guard let fcpxmlData = try? Data(contentsOf: projectURL) else {
                    return (
                        expectedProjection,
                        AISSProjectNLEClipEditCacheStore.RestoreOutcome.miss(
                            reason: "canonical_fcpxml_unreadable"
                        )
                    )
                }
                let srtURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL)
                let srtData = (try? Data(contentsOf: srtURL)) ?? Data()
                let outcome = AISSProjectNLEClipEditCacheStore.restore(
                    projectURL: projectURL,
                    expectedProjectIdentity: projectURL.lastPathComponent,
                    expectedFPS: rationalRate,
                    expectedTotalFrames: totalFrames,
                    expectedSourceMediaFingerprint: sourceFingerprint,
                    expectedAnalysisIdentity: analysisIdentity,
                    canonicalFCPXMLData: fcpxmlData,
                    canonicalSRTData: srtData
                )
                return (expectedProjection, outcome)
            }.value
            guard let self, !Task.isCancelled,
                  self.loadedAISSProjectURL?.standardizedFileURL == expectedProjectURL,
                  self.nleTimelineClipsRevision == expectedTimelineRevision,
                  self.subtitleSourceRevision == expectedSubtitleRevision else {
                return
            }

            let source: String
            let reason: String
            switch result.1 {
            case .restored(let hydrated)
                where result.0 == hydrated.projection:
                self.nleClipEditProjectionCache = hydrated.projection
                source = "project_asset"
                reason = "validated"
            case .restored:
                self.nleClipEditProjectionCache = result.0
                source = "canonical_rebuild"
                reason = "canonical_projection_mismatch"
            case .miss(let missReason):
                self.nleClipEditProjectionCache = result.0
                source = "canonical_rebuild"
                reason = missReason
            }
            let hydratedMetrics = self.nleClipEditProjectionCache.map(
                NLEClipEditSessionEngineAdapter.projectionCacheMetrics
            )
            self.logAutomation(
                "nle_clip_edit_projection_cache_hydrated",
                fields: [
                    "cache_source": .string(source),
                    "reason": .string(reason),
                    "clip_count": .int(hydratedMetrics?.clipCount ?? 0),
                    "subtitle_count": .int(hydratedMetrics?.subtitleCount ?? 0),
                    "status": .string(
                        self.nleClipEditProjectionCache == nil ? "not_cacheable" : "ok"
                    )
                ]
            )
        }
    }

    func persistProjectNLEClipEditCache(
        projectURL: URL,
        canonicalSRTURL: URL,
        savedClips: [AISSProjectMappedClip],
        savedSubtitles: [SubtitleSegment],
        savedTransitions: [NLEClipTransitionEngineAdapter.Transition],
        savedTransitionDetails: [NLEClipTransitionDetails],
        fps: Double,
        totalFrames: Int
    ) async {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rate = FrameTimeQuantizer.rate(for: normalizedFPS)
        let rationalRate = AISSProjectNLEClipEditCacheStore.RationalRate(
            numerator: Int(rate.numerator),
            denominator: Int(rate.denominator)
        )
        let result = await Task.detached(priority: .utility) {
            let analysisIdentity = Self.nleClipEditAnalysisIdentity()
            let sourceFingerprint = Self.nleClipEditSourceMediaFingerprint(
                clips: savedClips
            )
            guard let projection = NLEClipEditSessionEngineAdapter.makeProjectionCache(
                clips: savedClips,
                subtitles: savedSubtitles,
                transitions: savedTransitions,
                transitionDetails: savedTransitionDetails,
                timelineFPS: normalizedFPS
            ), let fcpxmlData = try? Data(contentsOf: projectURL),
               let srtData = try? Data(contentsOf: canonicalSRTURL) else {
                return (
                    false,
                    Optional<NLEClipEditSessionEngineAdapter.ProjectionCache>.none
                )
            }
            let saved = AISSProjectNLEClipEditCacheStore.save(
                projection: projection,
                fps: rationalRate,
                totalFrames: totalFrames,
                sourceMediaFingerprint: sourceFingerprint,
                analysisIdentity: analysisIdentity,
                canonicalFCPXMLData: fcpxmlData,
                canonicalSRTData: srtData,
                projectIdentity: projectURL.lastPathComponent,
                projectURL: projectURL
            )
            return (saved, Optional(projection))
        }.value
        if result.0,
           loadedAISSProjectURL?.standardizedFileURL == projectURL.standardizedFileURL {
            nleClipEditProjectionCache = result.1
        }
        let persistedMetrics = result.1.map(
            NLEClipEditSessionEngineAdapter.projectionCacheMetrics
        )
        logAutomation(
            "nle_clip_edit_projection_cache_saved",
            fields: [
                "project": .string(projectURL.lastPathComponent),
                "saved": .bool(result.0),
                "clip_count": .int(persistedMetrics?.clipCount ?? 0),
                "subtitle_count": .int(persistedMetrics?.subtitleCount ?? 0),
                "subtitle_piece_count": .int(persistedMetrics?.subtitlePieceCount ?? 0),
                "total_frames": .int(totalFrames),
                "fps_num": .int(Int(rate.numerator)),
                "fps_den": .int(Int(rate.denominator)),
                "status": .string(result.0 ? "ok" : "not_cacheable_or_write_failed")
            ]
        )
    }

    nonisolated static func nleClipEditSourceMediaFingerprint(
        clips: [AISSProjectMappedClip]
    ) -> String {
        var fileIdentityByURL: [URL: (size: UInt64, modificationBits: UInt64)] = [:]
        let records = clips.filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map { clip in
                let rate = FrameTimeQuantizer.rate(for: clip.fps)
                let sourceURL = clip.sourceURL?.standardizedFileURL
                let fileIdentity: (size: UInt64, modificationBits: UInt64)
                if let sourceURL,
                   let cached = fileIdentityByURL[sourceURL] {
                    fileIdentity = cached
                } else if let sourceURL {
                    let attributes = try? FileManager.default.attributesOfItem(
                        atPath: sourceURL.path
                    )
                    fileIdentity = (
                        size: (attributes?[.size] as? NSNumber)?.uint64Value ?? 0,
                        modificationBits: (attributes?[.modificationDate] as? Date)?
                            .timeIntervalSince1970.bitPattern ?? 0
                    )
                    fileIdentityByURL[sourceURL] = fileIdentity
                } else {
                    fileIdentity = (size: 0, modificationBits: 0)
                }
                return [
                    clip.id,
                    clip.timelineTrackID,
                    clip.timelineTrackType,
                    String(clip.timelineTrackOrder),
                    String(clip.order),
                    String(clip.timelineStartFrame),
                    String(clip.timelineEndFrame),
                    clip.sourceInstanceID,
                    sourceURL?.absoluteString ?? "missing",
                    String(fileIdentity.size),
                    String(fileIdentity.modificationBits),
                    String(clip.sourceStartFrame),
                    String(clip.sourceEndFrame),
                    String(clip.sourceMediaFrameCount),
                    String(rate.numerator),
                    String(rate.denominator)
                ].joined(separator: "|")
            }
            .joined(separator: "\n")
        return SHA256.hash(data: Data(records.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    nonisolated static func nleClipEditAnalysisIdentity()
        -> AISSProjectNLEClipEditCacheStore.AnalysisIdentity {
        let runtime = VideoClipAnalysisRuntimeIdentity.current
        return AISSProjectNLEClipEditCacheStore.AnalysisIdentity(
            runtimeVersion: runtime.version,
            runtimeContractTag: runtime.contractTag,
            runtimeSourceRevision: runtime.sourceRevision,
            analysisSchema: "taption.cut_analysis.boundary_projection.v1"
        )
    }
}
