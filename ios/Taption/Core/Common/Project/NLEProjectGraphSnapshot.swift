import CoreGraphics
import CryptoKit
import Foundation

nonisolated struct NLEProjectGraphSnapshot: Equatable, Sendable {
    let project: ProjectNode
    let mediaNodes: [MediaNode]
    let timelineTrackNodes: [TimelineTrackNode]
    let clipNodes: [ClipNode]
    let clipTrimHandleNodes: [ClipTrimHandleNode]
    let clipOperationCandidateNodes: [ClipOperationCandidateNode]
    let captionTrackNodes: [CaptionTrackNode]
    let captionSegmentNodes: [CaptionSegmentNode]
    let captionSegmentClipSpanNodes: [CaptionSegmentClipSpanNode]
    let cutBoundaryNodes: [CutBoundaryNode]
    let clipSeamNodes: [ClipSeamNode]
    let timelineGapNodes: [TimelineGapNode]
    let speechArtifactNodes: [SpeechArtifactNode]
    let speechArtifactClipSpanNodes: [SpeechArtifactClipSpanNode]
    let edges: [Edge]

    nonisolated var nodeCount: Int {
        1 + mediaNodes.count + timelineTrackNodes.count + clipNodes.count + clipTrimHandleNodes.count
            + clipOperationCandidateNodes.count + captionTrackNodes.count
            + captionSegmentNodes.count + captionSegmentClipSpanNodes.count
            + cutBoundaryNodes.count + clipSeamNodes.count + timelineGapNodes.count
            + speechArtifactNodes.count + speechArtifactClipSpanNodes.count
    }

    nonisolated static func make(from mappedFields: AISSProjectMappedFields) -> NLEProjectGraphSnapshot {
        make(from: mappedFields, speechArtifacts: [])
    }

    nonisolated static func make(
        from mappedFields: AISSProjectMappedFields,
        speechArtifacts: [SpeechArtifactRange]
    ) -> NLEProjectGraphSnapshot {
        make(
            from: mappedFields,
            editableSegmentCountOverride: nil,
            referenceSegmentCountOverrides: [:],
            captionSegmentsByTrackKey: [:],
            speechArtifacts: speechArtifacts
        )
    }

    nonisolated static func make(from loadResult: AISSProjectEditableTrackLoadResult) -> NLEProjectGraphSnapshot {
        make(from: loadResult, speechArtifacts: [])
    }

    nonisolated static func make(
        from loadResult: AISSProjectEditableTrackLoadResult,
        speechArtifacts: [SpeechArtifactRange]
    ) -> NLEProjectGraphSnapshot {
        let referenceOverrides = Dictionary(
            uniqueKeysWithValues: loadResult.referenceTracks.map {
                ($0.track.key, $0.preservedSegmentCount)
            }
        )
        var captionSegmentsByTrackKey = [loadResult.track.key: loadResult.subtitles]
        for referenceTrack in loadResult.referenceTracks {
            captionSegmentsByTrackKey[referenceTrack.track.key] = referenceTrack.subtitles
        }
        return make(
            from: loadResult.mappedFields,
            editableSegmentCountOverride: loadResult.subtitles.count,
            referenceSegmentCountOverrides: referenceOverrides,
            captionSegmentsByTrackKey: captionSegmentsByTrackKey,
            speechArtifacts: speechArtifacts
        )
    }

    private nonisolated static func make(
        from mappedFields: AISSProjectMappedFields,
        editableSegmentCountOverride: Int?,
        referenceSegmentCountOverrides: [String: Int],
        captionSegmentsByTrackKey: [String: [SubtitleSegment]],
        speechArtifacts: [SpeechArtifactRange]
    ) -> NLEProjectGraphSnapshot {
        let project = ProjectNode(
            id: stableID(prefix: "project", parts: [
                mappedFields.sourceURL?.stableGraphIdentity ?? mappedFields.title,
                mappedFields.storageSchema,
                mappedFields.mode
            ]),
            title: mappedFields.title,
            sourceURL: mappedFields.sourceURL,
            storageSchema: mappedFields.storageSchema,
            mode: mappedFields.mode,
            primaryFPS: mappedFields.primaryFPS,
            frameDuration: mappedFields.frameDuration,
            totalFrames: mappedFields.totalFrames,
            totalDuration: mappedFields.totalDuration,
            lastPlayheadFrame: mappedFields.lastPlayheadFrame
        )
        let mediaNodes = mediaNodes(for: mappedFields)
        let mediaIDByIdentity = Dictionary(uniqueKeysWithValues: mediaNodes.map { ($0.stableIdentity, $0.id) })
        let timelineTracks = timelineTrackNodes(
            for: mappedFields.clips,
            fps: mappedFields.primaryFPS
        )
        let clips = mappedFields.clips
            .sorted { lhs, rhs in
                if lhs.order == rhs.order {
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.order < rhs.order
            }
            .map { clip in
                let mediaIdentity = mediaIdentity(for: clip, mappedFields: mappedFields)
                return ClipNode(
                    id: stableID(prefix: "clip", parts: [
                        clip.id,
                        "\(clip.order)",
                        "\(clip.timelineStartFrame)",
                        "\(clip.timelineEndFrame)"
                    ]),
                    clipID: clip.id,
                    timelineTrackNodeID: timelineTrackNodeID(for: clip),
                    order: clip.order,
                    kind: clip.kind,
                    mediaNodeID: mediaIDByIdentity[mediaIdentity] ?? stableID(prefix: "media", parts: [mediaIdentity]),
                    displayName: clip.displayName,
                    timelineStartFrame: clip.timelineStartFrame,
                    timelineEndFrame: clip.timelineEndFrame,
                    timelineStart: clip.timelineStart,
                    timelineEnd: clip.timelineEnd,
                    sourceFrameCount: clip.sourceFrameCount,
                    sourceDuration: clip.sourceDuration,
                    sourceStartFrame: clip.sourceStartFrame,
                    sourceEndFrame: clip.sourceEndFrame,
                    sourceStart: clip.sourceStart,
                    sourceEnd: clip.sourceEnd,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount,
                    sourceMediaDuration: clip.sourceMediaDuration,
                    fps: clip.fps,
                    sourceSize: clip.sourceSize
                )
            }
        let orderedClipNodes = clipNodesSortedForRangeScan(clips)
        let orderedClipGroups = timelineOrderedClipGroups(fromOrderedClipNodes: orderedClipNodes)
        let captionTracks = captionTrackNodes(
            for: mappedFields,
            editableSegmentCountOverride: editableSegmentCountOverride,
            referenceSegmentCountOverrides: referenceSegmentCountOverrides
        )
        let captionSegments = captionSegmentNodes(
            for: captionTracks,
            captionSegmentsByTrackKey: captionSegmentsByTrackKey,
            fps: mappedFields.primaryFPS
        )
        let captionSegmentClipSpanNodes = captionSegmentClipSpanNodes(
            for: captionSegments,
            orderedClipNodes: orderedClipNodes,
            fps: mappedFields.primaryFPS
        )
        let cuts = cutBoundaryNodes(
            for: mappedFields,
            clipNodes: clips
        )
        let clipSeams = clipSeamNodes(
            for: orderedClipGroups,
            cutBoundaryNodes: cuts,
            fps: mappedFields.primaryFPS
        )
        let timelineGaps = timelineGapNodes(
            for: orderedClipGroups,
            cutBoundaryNodes: cuts,
            fps: mappedFields.primaryFPS
        )
        let clipTrimHandles = clipTrimHandleNodes(
            for: clips,
            fps: mappedFields.primaryFPS
        )
        let clipOperationCandidates = clipOperationCandidateNodes(
            clipTrimHandleNodes: clipTrimHandles,
            clipSeamNodes: clipSeams,
            timelineGapNodes: timelineGaps,
            cutBoundaryNodes: cuts,
            fps: mappedFields.primaryFPS
        )
        let speechArtifactNodes = speechArtifactNodes(
            for: speechArtifacts,
            fps: mappedFields.primaryFPS
        )
        let speechArtifactClipSpanNodes = speechArtifactClipSpanNodes(
            for: speechArtifactNodes,
            orderedClipNodes: orderedClipNodes,
            fps: mappedFields.primaryFPS
        )
        return NLEProjectGraphSnapshot(
            project: project,
            mediaNodes: mediaNodes,
            timelineTrackNodes: timelineTracks,
            clipNodes: clips,
            clipTrimHandleNodes: clipTrimHandles,
            clipOperationCandidateNodes: clipOperationCandidates,
            captionTrackNodes: captionTracks,
            captionSegmentNodes: captionSegments,
            captionSegmentClipSpanNodes: captionSegmentClipSpanNodes,
            cutBoundaryNodes: cuts,
            clipSeamNodes: clipSeams,
            timelineGapNodes: timelineGaps,
            speechArtifactNodes: speechArtifactNodes,
            speechArtifactClipSpanNodes: speechArtifactClipSpanNodes,
            edges: edges(
                project: project,
                mediaNodes: mediaNodes,
                timelineTrackNodes: timelineTracks,
                clipNodes: clips,
                clipTrimHandleNodes: clipTrimHandles,
                clipOperationCandidateNodes: clipOperationCandidates,
                timelineOrderedClipGroups: orderedClipGroups,
                captionTrackNodes: captionTracks,
                captionSegmentNodes: captionSegments,
                captionSegmentClipSpanNodes: captionSegmentClipSpanNodes,
                cutBoundaryNodes: cuts,
                clipSeamNodes: clipSeams,
                timelineGapNodes: timelineGaps,
                speechArtifactNodes: speechArtifactNodes,
                speechArtifactClipSpanNodes: speechArtifactClipSpanNodes
            )
        )
    }

    private nonisolated static func timelineTrackNodes(
        for clips: [AISSProjectMappedClip],
        fps: Double
    ) -> [TimelineTrackNode] {
        Dictionary(grouping: clips, by: timelineTrackKey)
            .map { _, clips in
                let firstClip = clips.sorted { lhs, rhs in
                    if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
                        if lhs.order == rhs.order {
                            return lhs.timelineStartFrame < rhs.timelineStartFrame
                        }
                        return lhs.order < rhs.order
                    }
                    return lhs.timelineTrackOrder < rhs.timelineTrackOrder
                }[0]
                let startFrame = clips.map(\.timelineStartFrame).min() ?? 0
                let endFrame = clips.map(\.timelineEndFrame).max() ?? 0
                return TimelineTrackNode(
                    id: timelineTrackNodeID(for: firstClip),
                    trackID: firstClip.timelineTrackID,
                    order: firstClip.timelineTrackOrder,
                    type: firstClip.timelineTrackType,
                    startFrame: startFrame,
                    endFrame: endFrame,
                    start: time(for: startFrame, fps: fps),
                    end: time(for: endFrame, fps: fps),
                    fps: fps,
                    clipCount: clips.count
                )
            }
            .sorted { lhs, rhs in
                if lhs.order == rhs.order {
                    return lhs.id < rhs.id
                }
                return lhs.order < rhs.order
            }
    }

    private nonisolated static func mediaNodes(for mappedFields: AISSProjectMappedFields) -> [MediaNode] {
        var seen = Set<String>()
        var nodes: [MediaNode] = []

        func append(
            identity: String,
            kind: MediaAssetKind,
            url: URL?,
            displayName: String,
            duration: TimeInterval?,
            sourceSize: CGSize?,
            photoLibraryIdentifier: String?
        ) {
            guard seen.insert(identity).inserted else { return }
            nodes.append(
                MediaNode(
                    id: stableID(prefix: "media", parts: [identity]),
                    stableIdentity: identity,
                    kind: kind,
                    url: url,
                    displayName: displayName,
                    duration: duration,
                    sourceSize: sourceSize,
                    photoLibraryIdentifier: photoLibraryIdentifier
                )
            )
        }

        if let asset = mappedFields.mediaAsset {
            append(
                identity: mediaIdentity(for: asset, photoLibraryIdentifier: mappedFields.photoLibraryVideoIdentifier),
                kind: asset.kind,
                url: asset.url,
                displayName: asset.displayName,
                duration: asset.duration,
                sourceSize: asset.sourceSize,
                photoLibraryIdentifier: mappedFields.photoLibraryVideoIdentifier
            )
        }

        for clip in mappedFields.clips {
            append(
                identity: mediaIdentity(for: clip, mappedFields: mappedFields),
                kind: clip.kind,
                url: clip.sourceURL,
                displayName: clip.displayName,
                duration: clip.sourceDuration > 0 ? clip.sourceDuration : nil,
                sourceSize: clip.sourceSize,
                photoLibraryIdentifier: clip.sourceURL?.scheme == "ph" ? mappedFields.photoLibraryVideoIdentifier : nil
            )
        }

        return nodes.sorted { lhs, rhs in
            if lhs.displayName == rhs.displayName {
                return lhs.id < rhs.id
            }
            return lhs.displayName < rhs.displayName
        }
    }

    private nonisolated static func captionTrackNodes(
        for mappedFields: AISSProjectMappedFields,
        editableSegmentCountOverride: Int?,
        referenceSegmentCountOverrides: [String: Int]
    ) -> [CaptionTrackNode] {
        var tracks: [CaptionTrackNode] = []
        if let editable = mappedFields.editableFinalTrack {
            tracks.append(
                captionTrackNode(
                    for: editable,
                    segmentCountOverride: editableSegmentCountOverride
                )
            )
        }
        tracks.append(
            contentsOf: mappedFields.referenceTextTracks.map {
                captionTrackNode(
                    for: $0,
                    segmentCountOverride: referenceSegmentCountOverrides[$0.key]
                )
            }
        )
        return tracks.sorted { lhs, rhs in
            if lhs.role == rhs.role {
                return lhs.id < rhs.id
            }
            return lhs.role == .editable
        }
    }

    private nonisolated static func captionTrackNode(
        for track: AISSProjectResolvedTextTrack,
        segmentCountOverride: Int?
    ) -> CaptionTrackNode {
        CaptionTrackNode(
            id: stableID(prefix: "caption", parts: [
                track.role.rawValue,
                track.key,
                track.path,
                track.source
            ]),
            key: track.key,
            source: track.source,
            role: track.role,
            path: track.path,
            url: track.url,
            format: track.format,
            segmentCount: segmentCountOverride ?? track.segmentCount,
            signature: track.signature
        )
    }

    private nonisolated static func captionSegmentNodes(
        for tracks: [CaptionTrackNode],
        captionSegmentsByTrackKey: [String: [SubtitleSegment]],
        fps: Double
    ) -> [CaptionSegmentNode] {
        tracks.flatMap { track in
            var duplicateOrdinals: [String: Int] = [:]
            return (captionSegmentsByTrackKey[track.key] ?? []).map { segment in
                let startFrame = frame(for: segment.start, fps: fps)
                let endFrame = frame(for: segment.end, fps: fps)
                let duplicateKey = "\(segment.index)|\(startFrame)|\(endFrame)"
                let ordinal = duplicateOrdinals[duplicateKey, default: 0]
                duplicateOrdinals[duplicateKey] = ordinal + 1
                return CaptionSegmentNode(
                    id: stableID(prefix: "caption-segment", parts: [
                        track.id,
                        "\(segment.index)",
                        "\(startFrame)",
                        "\(endFrame)",
                        "\(ordinal)"
                    ]),
                    trackNodeID: track.id,
                    trackKey: track.key,
                    role: track.role,
                    cueIndex: segment.index,
                    duplicateOrdinal: ordinal,
                    start: segment.start,
                    end: segment.end,
                    startFrame: startFrame,
                    endFrame: endFrame,
                    isGap: segment.isGap,
                    textCharacterCount: segment.text.count,
                    speaker: segment.speaker,
                    source: segment.source
                )
            }
        }
        .sorted { lhs, rhs in
            if lhs.trackNodeID == rhs.trackNodeID {
                if lhs.startFrame == rhs.startFrame {
                    if lhs.endFrame == rhs.endFrame {
                        return lhs.duplicateOrdinal < rhs.duplicateOrdinal
                    }
                    return lhs.endFrame < rhs.endFrame
                }
                return lhs.startFrame < rhs.startFrame
            }
            return lhs.trackNodeID < rhs.trackNodeID
        }
    }

    private nonisolated static func edges(
        project: ProjectNode,
        mediaNodes: [MediaNode],
        timelineTrackNodes: [TimelineTrackNode],
        clipNodes: [ClipNode],
        clipTrimHandleNodes: [ClipTrimHandleNode],
        clipOperationCandidateNodes: [ClipOperationCandidateNode],
        timelineOrderedClipGroups: [[ClipNode]],
        captionTrackNodes: [CaptionTrackNode],
        captionSegmentNodes: [CaptionSegmentNode],
        captionSegmentClipSpanNodes: [CaptionSegmentClipSpanNode],
        cutBoundaryNodes: [CutBoundaryNode],
        clipSeamNodes: [ClipSeamNode],
        timelineGapNodes: [TimelineGapNode],
        speechArtifactNodes: [SpeechArtifactNode],
        speechArtifactClipSpanNodes: [SpeechArtifactClipSpanNode]
    ) -> [Edge] {
        var result: [Edge] = []
        let orderedCutBoundaryNodes = cutBoundaryNodesSortedForFrameScan(cutBoundaryNodes)
        let orderedSpeechArtifactNodes = speechArtifactNodesSortedForRangeScan(speechArtifactNodes)
        let orderedSpeechArtifactClipSpanNodes = speechArtifactClipSpanNodesSortedForRangeScan(speechArtifactClipSpanNodes)
        result.reserveCapacity(
            estimatedEdgeCapacity(
                mediaNodes: mediaNodes,
                timelineTrackNodes: timelineTrackNodes,
                clipNodes: clipNodes,
                clipTrimHandleNodes: clipTrimHandleNodes,
                clipOperationCandidateNodes: clipOperationCandidateNodes,
                timelineOrderedClipGroups: timelineOrderedClipGroups,
                captionTrackNodes: captionTrackNodes,
                captionSegmentNodes: captionSegmentNodes,
                captionSegmentClipSpanNodes: captionSegmentClipSpanNodes,
                cutBoundaryNodes: cutBoundaryNodes,
                clipSeamNodes: clipSeamNodes,
                timelineGapNodes: timelineGapNodes,
                speechArtifactNodes: speechArtifactNodes,
                speechArtifactClipSpanNodes: speechArtifactClipSpanNodes
            )
        )
        for mediaNode in mediaNodes {
            result.append(Edge(sourceID: project.id, targetID: mediaNode.id, kind: .projectContainsMedia))
        }
        for timelineTrackNode in timelineTrackNodes {
            result.append(Edge(sourceID: project.id, targetID: timelineTrackNode.id, kind: .projectContainsTimelineTrack))
        }
        for clipNode in clipNodes {
            result.append(Edge(sourceID: project.id, targetID: clipNode.id, kind: .projectContainsClip))
            result.append(Edge(sourceID: clipNode.timelineTrackNodeID, targetID: clipNode.id, kind: .timelineTrackContainsClip))
            result.append(Edge(sourceID: clipNode.id, targetID: clipNode.mediaNodeID, kind: .clipUsesMedia))
        }
        for trimHandleNode in clipTrimHandleNodes {
            result.append(Edge(sourceID: project.id, targetID: trimHandleNode.id, kind: .projectContainsClipTrimHandle))
            result.append(Edge(sourceID: trimHandleNode.timelineTrackNodeID, targetID: trimHandleNode.id, kind: .timelineTrackContainsClipTrimHandle))
            result.append(Edge(sourceID: trimHandleNode.clipNodeID, targetID: trimHandleNode.id, kind: .clipOwnsTrimHandle))
        }
        for operationCandidateNode in clipOperationCandidateNodes {
            result.append(Edge(sourceID: project.id, targetID: operationCandidateNode.id, kind: .projectContainsClipOperationCandidate))
            result.append(Edge(sourceID: operationCandidateNode.timelineTrackNodeID, targetID: operationCandidateNode.id, kind: .timelineTrackContainsClipOperationCandidate))
            result.append(Edge(sourceID: operationCandidateNode.primaryClipNodeID, targetID: operationCandidateNode.id, kind: .clipOffersOperationCandidate))
            if let secondaryClipNodeID = operationCandidateNode.secondaryClipNodeID {
                result.append(Edge(sourceID: secondaryClipNodeID, targetID: operationCandidateNode.id, kind: .clipOffersOperationCandidate))
            }
            if let trimHandleNodeID = operationCandidateNode.trimHandleNodeID {
                result.append(Edge(sourceID: operationCandidateNode.id, targetID: trimHandleNodeID, kind: .clipOperationUsesTrimHandle))
            }
            if let clipSeamNodeID = operationCandidateNode.clipSeamNodeID {
                result.append(Edge(sourceID: operationCandidateNode.id, targetID: clipSeamNodeID, kind: .clipOperationUsesClipSeam))
            }
            if let timelineGapNodeID = operationCandidateNode.timelineGapNodeID {
                result.append(Edge(sourceID: operationCandidateNode.id, targetID: timelineGapNodeID, kind: .clipOperationUsesTimelineGap))
            }
            for cutBoundaryNodeID in operationCandidateNode.cutBoundaryNodeIDs {
                result.append(Edge(sourceID: operationCandidateNode.id, targetID: cutBoundaryNodeID, kind: .clipOperationUsesCutBoundary))
            }
        }
        for captionTrackNode in captionTrackNodes {
            result.append(Edge(sourceID: project.id, targetID: captionTrackNode.id, kind: .projectContainsCaptionTrack))
        }
        for captionSegmentNode in captionSegmentNodes {
            result.append(Edge(sourceID: captionSegmentNode.trackNodeID, targetID: captionSegmentNode.id, kind: .trackContainsCaptionSegment))
        }
        for spanNode in captionSegmentClipSpanNodes {
            result.append(Edge(sourceID: project.id, targetID: spanNode.id, kind: .projectContainsCaptionSegmentClipSpan))
            result.append(Edge(sourceID: spanNode.timelineTrackNodeID, targetID: spanNode.id, kind: .timelineTrackContainsCaptionSegmentClipSpan))
            result.append(Edge(sourceID: spanNode.captionSegmentNodeID, targetID: spanNode.id, kind: .captionSegmentProjectsToClipSpan))
            result.append(Edge(sourceID: spanNode.captionSegmentNodeID, targetID: spanNode.clipNodeID, kind: .captionSegmentOverlapsClip))
            result.append(Edge(sourceID: spanNode.clipNodeID, targetID: spanNode.id, kind: .clipContainsCaptionSegmentSpan))
        }
        for cutBoundaryNode in cutBoundaryNodes {
            result.append(Edge(sourceID: project.id, targetID: cutBoundaryNode.id, kind: .projectContainsCutBoundary))
        }
        for clipSeamNode in clipSeamNodes {
            result.append(Edge(sourceID: project.id, targetID: clipSeamNode.id, kind: .projectContainsClipSeam))
            result.append(Edge(sourceID: clipSeamNode.timelineTrackNodeID, targetID: clipSeamNode.id, kind: .timelineTrackContainsClipSeam))
            result.append(Edge(sourceID: clipSeamNode.leftClipNodeID, targetID: clipSeamNode.id, kind: .clipEndsAtClipSeam))
            result.append(Edge(sourceID: clipSeamNode.rightClipNodeID, targetID: clipSeamNode.id, kind: .clipStartsAtClipSeam))
            result.append(Edge(sourceID: clipSeamNode.id, targetID: clipSeamNode.cutBoundaryNodeID, kind: .clipSeamUsesCutBoundary))
        }
        for timelineGapNode in timelineGapNodes {
            result.append(Edge(sourceID: project.id, targetID: timelineGapNode.id, kind: .projectContainsTimelineGap))
            result.append(Edge(sourceID: timelineGapNode.timelineTrackNodeID, targetID: timelineGapNode.id, kind: .timelineTrackContainsTimelineGap))
            result.append(Edge(sourceID: timelineGapNode.leftClipNodeID, targetID: timelineGapNode.id, kind: .clipPrecedesTimelineGap))
            result.append(Edge(sourceID: timelineGapNode.id, targetID: timelineGapNode.rightClipNodeID, kind: .timelineGapPrecedesClip))
            result.append(Edge(sourceID: timelineGapNode.id, targetID: timelineGapNode.leftCutBoundaryNodeID, kind: .timelineGapStartsAtCutBoundary))
            result.append(Edge(sourceID: timelineGapNode.id, targetID: timelineGapNode.rightCutBoundaryNodeID, kind: .timelineGapEndsAtCutBoundary))
        }
        for speechArtifactNode in speechArtifactNodes {
            result.append(Edge(sourceID: project.id, targetID: speechArtifactNode.id, kind: .projectContainsSpeechArtifact))
        }
        for spanNode in speechArtifactClipSpanNodes {
            result.append(Edge(sourceID: project.id, targetID: spanNode.id, kind: .projectContainsSpeechArtifactClipSpan))
            result.append(Edge(sourceID: spanNode.timelineTrackNodeID, targetID: spanNode.id, kind: .timelineTrackContainsSpeechArtifactClipSpan))
            result.append(Edge(sourceID: spanNode.speechArtifactNodeID, targetID: spanNode.id, kind: .speechArtifactProjectsToClipSpan))
            result.append(Edge(sourceID: spanNode.speechArtifactNodeID, targetID: spanNode.clipNodeID, kind: .speechArtifactOverlapsClip))
            result.append(Edge(sourceID: spanNode.clipNodeID, targetID: spanNode.id, kind: .clipContainsSpeechArtifactSpan))
        }
        let canonicalCutIDByFrame = canonicalCutBoundaryIDsByFrame(cutBoundaryNodes)
        let seamIDByTrimHandleKey = clipSeamIDsByTrimHandleKey(clipSeamNodes)
        let gapIDByTrimHandleKey = timelineGapIDsByTrimHandleKey(timelineGapNodes)
        for clip in clipNodes {
            if let startCutID = canonicalCutIDByFrame[clip.timelineStartFrame] {
                result.append(Edge(sourceID: clip.id, targetID: startCutID, kind: .clipStartsAtCutBoundary))
            }
            if let endCutID = canonicalCutIDByFrame[clip.timelineEndFrame] {
                result.append(Edge(sourceID: clip.id, targetID: endCutID, kind: .clipEndsAtCutBoundary))
            }
        }
        for trimHandle in clipTrimHandleNodes {
            if let cutID = canonicalCutIDByFrame[trimHandle.frame] {
                result.append(Edge(sourceID: trimHandle.id, targetID: cutID, kind: .clipTrimHandleAnchorsCutBoundary))
            }
            let key = trimHandleAnchorKey(clipNodeID: trimHandle.clipNodeID, edge: trimHandle.edge)
            if let seamID = seamIDByTrimHandleKey[key] {
                result.append(Edge(sourceID: trimHandle.id, targetID: seamID, kind: .clipTrimHandleAnchorsClipSeam))
            }
            if let gapID = gapIDByTrimHandleKey[key] {
                result.append(Edge(sourceID: trimHandle.id, targetID: gapID, kind: .clipTrimHandleAnchorsTimelineGap))
            }
        }

        for timelineOrderedClips in timelineOrderedClipGroups {
            for pair in zip(timelineOrderedClips, timelineOrderedClips.dropFirst())
                where pair.0.timelineEndFrame == pair.1.timelineStartFrame {
                result.append(Edge(sourceID: pair.0.id, targetID: pair.1.id, kind: .clipPrecedesClip))
            }
        }

        for caption in captionSegmentNodes where !caption.isGap {
            forEachCrossedCutBoundary(
                startFrame: caption.startFrame,
                endFrame: caption.endFrame,
                in: orderedCutBoundaryNodes
            ) { cutBoundary in
                if let canonicalCutID = canonicalCutIDByFrame[cutBoundary.frame] {
                    result.append(Edge(sourceID: caption.id, targetID: canonicalCutID, kind: .captionSegmentCrossesCutBoundary))
                }
            }
            forEachOverlappingSpeechArtifact(
                startFrame: caption.startFrame,
                endFrame: caption.endFrame,
                in: orderedSpeechArtifactNodes
            ) { speechArtifact in
                result.append(Edge(sourceID: caption.id, targetID: speechArtifact.id, kind: .captionSegmentOverlapsSpeechArtifact))
            }
            forEachOverlappingSpeechArtifactClipSpan(
                startFrame: caption.startFrame,
                endFrame: caption.endFrame,
                in: orderedSpeechArtifactClipSpanNodes
            ) { span in
                result.append(Edge(sourceID: caption.id, targetID: span.id, kind: .captionSegmentOverlapsSpeechArtifactClipSpan))
            }
        }

        for speechArtifact in speechArtifactNodes {
            forEachCrossedCutBoundary(
                startFrame: speechArtifact.startFrame,
                endFrame: speechArtifact.endFrame,
                in: orderedCutBoundaryNodes
            ) { cutBoundary in
                if let canonicalCutID = canonicalCutIDByFrame[cutBoundary.frame] {
                    result.append(Edge(sourceID: speechArtifact.id, targetID: canonicalCutID, kind: .speechArtifactCrossesCutBoundary))
                }
            }
        }
        return deduplicatedEdges(result)
    }

    private nonisolated static func clipSeamNodes(
        for timelineOrderedClipGroups: [[ClipNode]],
        cutBoundaryNodes: [CutBoundaryNode],
        fps: Double
    ) -> [ClipSeamNode] {
        let canonicalCutIDByFrame = canonicalCutBoundaryIDsByFrame(cutBoundaryNodes)
        return timelineOrderedClipGroups.flatMap { timelineOrderedClips in
            zip(timelineOrderedClips, timelineOrderedClips.dropFirst()).compactMap { leftClip, rightClip in
                let seamFrame = leftClip.timelineEndFrame
                guard seamFrame == rightClip.timelineStartFrame,
                      let cutBoundaryNodeID = canonicalCutIDByFrame[seamFrame] else {
                    return nil
                }
                return ClipSeamNode(
                    id: stableID(prefix: "clip-seam", parts: [
                        leftClip.id,
                        rightClip.id,
                        "\(seamFrame)",
                        cutBoundaryNodeID
                    ]),
                    frame: seamFrame,
                    time: time(for: seamFrame, fps: fps),
                    fps: fps,
                    timelineTrackNodeID: leftClip.timelineTrackNodeID,
                    leftClipNodeID: leftClip.id,
                    rightClipNodeID: rightClip.id,
                    cutBoundaryNodeID: cutBoundaryNodeID
                )
            }
        }
        .sorted { lhs, rhs in
            if lhs.timelineTrackNodeID == rhs.timelineTrackNodeID {
                if lhs.frame == rhs.frame {
                    return lhs.id < rhs.id
                }
                return lhs.frame < rhs.frame
            }
            if lhs.frame == rhs.frame {
                return lhs.id < rhs.id
            }
            return lhs.frame < rhs.frame
        }
    }

    private nonisolated static func timelineGapNodes(
        for timelineOrderedClipGroups: [[ClipNode]],
        cutBoundaryNodes: [CutBoundaryNode],
        fps: Double
    ) -> [TimelineGapNode] {
        let canonicalCutIDByFrame = canonicalCutBoundaryIDsByFrame(cutBoundaryNodes)
        return timelineOrderedClipGroups.flatMap { timelineOrderedClips in
            zip(timelineOrderedClips, timelineOrderedClips.dropFirst()).compactMap { leftClip, rightClip in
                let startFrame = leftClip.timelineEndFrame
                let endFrame = rightClip.timelineStartFrame
                guard endFrame > startFrame,
                      let leftCutID = canonicalCutIDByFrame[startFrame],
                      let rightCutID = canonicalCutIDByFrame[endFrame] else {
                    return nil
                }
                return TimelineGapNode(
                    id: stableID(prefix: "timeline-gap", parts: [
                        leftClip.id,
                        rightClip.id,
                        "\(startFrame)",
                        "\(endFrame)",
                        leftCutID,
                        rightCutID
                    ]),
                    startFrame: startFrame,
                    endFrame: endFrame,
                    start: time(for: startFrame, fps: fps),
                    end: time(for: endFrame, fps: fps),
                    fps: fps,
                    timelineTrackNodeID: leftClip.timelineTrackNodeID,
                    leftClipNodeID: leftClip.id,
                    rightClipNodeID: rightClip.id,
                    leftCutBoundaryNodeID: leftCutID,
                    rightCutBoundaryNodeID: rightCutID
                )
            }
        }
        .sorted { lhs, rhs in
            if lhs.timelineTrackNodeID == rhs.timelineTrackNodeID {
                if lhs.startFrame == rhs.startFrame {
                    if lhs.endFrame == rhs.endFrame {
                        return lhs.id < rhs.id
                    }
                    return lhs.endFrame < rhs.endFrame
                }
                return lhs.startFrame < rhs.startFrame
            }
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    return lhs.id < rhs.id
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }
    }

    private nonisolated static func clipTrimHandleNodes(
        for clipNodes: [ClipNode],
        fps: Double
    ) -> [ClipTrimHandleNode] {
        clipNodes.flatMap { clip -> [ClipTrimHandleNode] in
            [
                clipTrimHandleNode(for: clip, edge: .leading, fps: fps),
                clipTrimHandleNode(for: clip, edge: .trailing, fps: fps)
            ]
        }
        .sorted { lhs, rhs in
            if lhs.timelineTrackNodeID == rhs.timelineTrackNodeID {
                if lhs.frame == rhs.frame {
                    if lhs.edge == rhs.edge {
                        return lhs.id < rhs.id
                    }
                    return lhs.edge.sortOrder < rhs.edge.sortOrder
                }
                return lhs.frame < rhs.frame
            }
            if lhs.frame == rhs.frame {
                return lhs.id < rhs.id
            }
            return lhs.frame < rhs.frame
        }
    }

    private nonisolated static func clipTrimHandleNode(
        for clip: ClipNode,
        edge: ClipTrimHandleEdge,
        fps: Double
    ) -> ClipTrimHandleNode {
        let frame = edge == .leading ? clip.timelineStartFrame : clip.timelineEndFrame
        let clipRelativeFrame = max(0, frame - clip.timelineStartFrame)
        return ClipTrimHandleNode(
            id: stableID(prefix: "clip-trim-handle", parts: [
                clip.id,
                edge.rawValue,
                "\(frame)"
            ]),
            clipNodeID: clip.id,
            timelineTrackNodeID: clip.timelineTrackNodeID,
            mediaNodeID: clip.mediaNodeID,
            edge: edge,
            frame: frame,
            time: time(for: frame, fps: fps),
            fps: fps,
            clipRelativeFrame: clipRelativeFrame,
            clipRelativeTime: time(for: clipRelativeFrame, fps: fps)
        )
    }

    private nonisolated static func clipOperationCandidateNodes(
        clipTrimHandleNodes: [ClipTrimHandleNode],
        clipSeamNodes: [ClipSeamNode],
        timelineGapNodes: [TimelineGapNode],
        cutBoundaryNodes: [CutBoundaryNode],
        fps: Double
    ) -> [ClipOperationCandidateNode] {
        let canonicalCutIDByFrame = canonicalCutBoundaryIDsByFrame(cutBoundaryNodes)
        let trimCandidates = clipTrimHandleNodes.map { trimHandle in
            let kind: ClipOperationCandidateKind = trimHandle.edge == .leading ? .trimLeadingEdge : .trimTrailingEdge
            return ClipOperationCandidateNode(
                id: stableID(prefix: "clip-operation", parts: [
                    kind.rawValue,
                    trimHandle.id,
                    "\(trimHandle.frame)"
                ]),
                kind: kind,
                timelineTrackNodeID: trimHandle.timelineTrackNodeID,
                primaryClipNodeID: trimHandle.clipNodeID,
                secondaryClipNodeID: nil,
                trimHandleNodeID: trimHandle.id,
                clipSeamNodeID: nil,
                timelineGapNodeID: nil,
                cutBoundaryNodeIDs: canonicalCutIDByFrame[trimHandle.frame].map { [$0] } ?? [],
                startFrame: trimHandle.frame,
                endFrame: trimHandle.frame,
                start: trimHandle.time,
                end: trimHandle.time,
                fps: fps
            )
        }
        let joinCandidates = clipSeamNodes.map { seam in
            ClipOperationCandidateNode(
                id: stableID(prefix: "clip-operation", parts: [
                    ClipOperationCandidateKind.joinAdjacentClips.rawValue,
                    seam.id,
                    seam.cutBoundaryNodeID,
                    "\(seam.frame)"
                ]),
                kind: .joinAdjacentClips,
                timelineTrackNodeID: seam.timelineTrackNodeID,
                primaryClipNodeID: seam.leftClipNodeID,
                secondaryClipNodeID: seam.rightClipNodeID,
                trimHandleNodeID: nil,
                clipSeamNodeID: seam.id,
                timelineGapNodeID: nil,
                cutBoundaryNodeIDs: [seam.cutBoundaryNodeID],
                startFrame: seam.frame,
                endFrame: seam.frame,
                start: seam.time,
                end: seam.time,
                fps: fps
            )
        }
        let closeGapCandidates = timelineGapNodes.map { gap in
            ClipOperationCandidateNode(
                id: stableID(prefix: "clip-operation", parts: [
                    ClipOperationCandidateKind.closeTimelineGap.rawValue,
                    gap.id,
                    gap.leftCutBoundaryNodeID,
                    gap.rightCutBoundaryNodeID,
                    "\(gap.startFrame)",
                    "\(gap.endFrame)"
                ]),
                kind: .closeTimelineGap,
                timelineTrackNodeID: gap.timelineTrackNodeID,
                primaryClipNodeID: gap.leftClipNodeID,
                secondaryClipNodeID: gap.rightClipNodeID,
                trimHandleNodeID: nil,
                clipSeamNodeID: nil,
                timelineGapNodeID: gap.id,
                cutBoundaryNodeIDs: [gap.leftCutBoundaryNodeID, gap.rightCutBoundaryNodeID],
                startFrame: gap.startFrame,
                endFrame: gap.endFrame,
                start: gap.start,
                end: gap.end,
                fps: fps
            )
        }
        return (trimCandidates + joinCandidates + closeGapCandidates)
            .sorted { lhs, rhs in
                if lhs.timelineTrackNodeID == rhs.timelineTrackNodeID {
                    if lhs.startFrame == rhs.startFrame {
                        if lhs.endFrame == rhs.endFrame {
                            if lhs.kind == rhs.kind {
                                return lhs.id < rhs.id
                            }
                            return lhs.kind.sortOrder < rhs.kind.sortOrder
                        }
                        return lhs.endFrame < rhs.endFrame
                    }
                    return lhs.startFrame < rhs.startFrame
                }
                if lhs.startFrame == rhs.startFrame {
                    return lhs.id < rhs.id
                }
                return lhs.startFrame < rhs.startFrame
            }
    }

    private nonisolated static func timelineOrderedClipGroups(fromOrderedClipNodes orderedClipNodes: [ClipNode]) -> [[ClipNode]] {
        var clipsByTrackID: [String: [ClipNode]] = [:]
        for clip in orderedClipNodes {
            clipsByTrackID[clip.timelineTrackNodeID, default: []].append(clip)
        }
        return clipsByTrackID.keys.sorted().compactMap { clipsByTrackID[$0] }
    }

    private nonisolated static func captionSegmentClipSpanNodes(
        for captionSegmentNodes: [CaptionSegmentNode],
        orderedClipNodes: [ClipNode],
        fps: Double
    ) -> [CaptionSegmentClipSpanNode] {
        var result: [CaptionSegmentClipSpanNode] = []
        for caption in captionSegmentNodes where !caption.isGap {
            forEachOverlappingClip(
                startFrame: caption.startFrame,
                endFrame: caption.endFrame,
                in: orderedClipNodes
            ) { clip in
                let startFrame = max(caption.startFrame, clip.timelineStartFrame)
                let endFrame = min(caption.endFrame, clip.timelineEndFrame)
                guard endFrame > startFrame else { return }
                result.append(
                    CaptionSegmentClipSpanNode(
                        id: stableID(prefix: "caption-segment-clip-span", parts: [
                            caption.id,
                            clip.id,
                            "\(startFrame)",
                            "\(endFrame)"
                        ]),
                        captionSegmentNodeID: caption.id,
                        clipNodeID: clip.id,
                        timelineTrackNodeID: clip.timelineTrackNodeID,
                        trackNodeID: caption.trackNodeID,
                        role: caption.role,
                        cueIndex: caption.cueIndex,
                        start: time(for: startFrame, fps: fps),
                        end: time(for: endFrame, fps: fps),
                        startFrame: startFrame,
                        endFrame: endFrame,
                        clipRelativeStartFrame: startFrame - clip.timelineStartFrame,
                        clipRelativeEndFrame: endFrame - clip.timelineStartFrame
                    )
                )
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.trackNodeID == rhs.trackNodeID {
                if lhs.captionSegmentNodeID == rhs.captionSegmentNodeID {
                    if lhs.startFrame == rhs.startFrame {
                        if lhs.endFrame == rhs.endFrame {
                            return lhs.clipNodeID < rhs.clipNodeID
                        }
                        return lhs.endFrame < rhs.endFrame
                    }
                    return lhs.startFrame < rhs.startFrame
                }
                return lhs.captionSegmentNodeID < rhs.captionSegmentNodeID
            }
            return lhs.trackNodeID < rhs.trackNodeID
        }
    }

    private nonisolated static func speechArtifactClipSpanNodes(
        for speechArtifactNodes: [SpeechArtifactNode],
        orderedClipNodes: [ClipNode],
        fps: Double
    ) -> [SpeechArtifactClipSpanNode] {
        var result: [SpeechArtifactClipSpanNode] = []
        for speechArtifact in speechArtifactNodes {
            forEachOverlappingClip(
                startFrame: speechArtifact.startFrame,
                endFrame: speechArtifact.endFrame,
                in: orderedClipNodes
            ) { clip in
                let startFrame = max(speechArtifact.startFrame, clip.timelineStartFrame)
                let endFrame = min(speechArtifact.endFrame, clip.timelineEndFrame)
                guard endFrame > startFrame else { return }
                result.append(
                    SpeechArtifactClipSpanNode(
                        id: stableID(prefix: "speech-artifact-clip-span", parts: [
                            speechArtifact.id,
                            clip.id,
                            "\(startFrame)",
                            "\(endFrame)"
                        ]),
                        speechArtifactNodeID: speechArtifact.id,
                        clipNodeID: clip.id,
                        timelineTrackNodeID: clip.timelineTrackNodeID,
                        start: time(for: startFrame, fps: fps),
                        end: time(for: endFrame, fps: fps),
                        startFrame: startFrame,
                        endFrame: endFrame,
                        clipRelativeStartFrame: startFrame - clip.timelineStartFrame,
                        clipRelativeEndFrame: endFrame - clip.timelineStartFrame
                    )
                )
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    if lhs.clipNodeID == rhs.clipNodeID {
                        return lhs.speechArtifactNodeID < rhs.speechArtifactNodeID
                    }
                    return lhs.clipNodeID < rhs.clipNodeID
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }
    }

    private nonisolated static func speechArtifactNodes(
        for ranges: [SpeechArtifactRange],
        fps: Double
    ) -> [SpeechArtifactNode] {
        var duplicateOrdinals: [String: Int] = [:]
        return ranges.compactMap { range in
            let startFrame = frame(for: range.start, fps: fps)
            let endFrame = frame(for: range.end, fps: fps)
            guard endFrame > startFrame else { return nil }
            let duplicateKey = [
                range.kind.rawValue,
                range.source,
                "\(startFrame)",
                "\(endFrame)",
                range.signature,
                range.path
            ].joined(separator: "|")
            let ordinal = duplicateOrdinals[duplicateKey, default: 0]
            duplicateOrdinals[duplicateKey] = ordinal + 1
            return SpeechArtifactNode(
                id: stableID(prefix: "speech-artifact", parts: [
                    range.kind.rawValue,
                    range.source,
                    "\(startFrame)",
                    "\(endFrame)",
                    "\(ordinal)",
                    range.signature,
                    range.path
                ]),
                kind: range.kind,
                source: range.source,
                start: range.start,
                end: range.end,
                startFrame: startFrame,
                endFrame: endFrame,
                duplicateOrdinal: ordinal,
                signature: range.signature,
                path: range.path
            )
        }
        .sorted { lhs, rhs in
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    if lhs.kind == rhs.kind {
                        return lhs.duplicateOrdinal < rhs.duplicateOrdinal
                    }
                    return lhs.kind.rawValue < rhs.kind.rawValue
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }
    }

    private nonisolated static func cutBoundaryNodes(
        for mappedFields: AISSProjectMappedFields,
        clipNodes: [ClipNode]
    ) -> [CutBoundaryNode] {
        let explicit = mappedFields.cutBoundaries.map {
            CutBoundaryNode(
                id: stableID(prefix: "cut", parts: [
                    "\($0.frame)",
                    $0.kind.rawValue,
                    $0.source,
                    $0.detector,
                    $0.status
                ]),
                frame: $0.frame,
                time: $0.time,
                fps: $0.fps,
                kind: $0.kind,
                source: $0.source,
                detector: $0.detector,
                status: $0.status
            )
        }
        let explicitFrames = Set(explicit.map(\.frame))
        let internalBoundaryFrames = Set(
            clipNodes.flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] }
                .filter { $0 > 0 && $0 < mappedFields.totalFrames }
        )
        let derived = internalBoundaryFrames
            .filter { !explicitFrames.contains($0) }
            .map { frame in
                CutBoundaryNode(
                    id: stableID(prefix: "cut", parts: [
                        "\(frame)",
                        AISSProjectCutBoundaryKind.exact.rawValue,
                        "timeline_clip_boundary",
                        "clip_boundary_derived",
                        "derived"
                    ]),
                    frame: frame,
                    time: time(for: frame, fps: mappedFields.primaryFPS),
                    fps: mappedFields.primaryFPS,
                    kind: .exact,
                    source: "timeline_clip_boundary",
                    detector: "clip_boundary_derived",
                    status: "derived"
                )
            }
        return (explicit + derived).sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                if lhs.kind == rhs.kind {
                    return lhs.id < rhs.id
                }
                return lhs.kind == .exact
            }
            return lhs.frame < rhs.frame
        }
    }

    private nonisolated static func canonicalCutBoundaryIDsByFrame(
        _ cutBoundaryNodes: [CutBoundaryNode]
    ) -> [Int: String] {
        Dictionary(
            grouping: cutBoundaryNodes,
            by: \.frame
        ).mapValues { nodes in
            nodes.sorted { lhs, rhs in
                if lhs.kind == rhs.kind {
                    return lhs.id < rhs.id
                }
                return lhs.kind == .exact
            }[0].id
        }
    }

    private nonisolated static func clipSeamIDsByTrimHandleKey(
        _ clipSeamNodes: [ClipSeamNode]
    ) -> [String: String] {
        var result: [String: String] = [:]
        for seam in clipSeamNodes.sorted(by: { lhs, rhs in
            if lhs.frame == rhs.frame {
                return lhs.id < rhs.id
            }
            return lhs.frame < rhs.frame
        }) {
            result[trimHandleAnchorKey(clipNodeID: seam.leftClipNodeID, edge: .trailing)] = seam.id
            result[trimHandleAnchorKey(clipNodeID: seam.rightClipNodeID, edge: .leading)] = seam.id
        }
        return result
    }

    private nonisolated static func timelineGapIDsByTrimHandleKey(
        _ timelineGapNodes: [TimelineGapNode]
    ) -> [String: String] {
        var result: [String: String] = [:]
        for gap in timelineGapNodes.sorted(by: { lhs, rhs in
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    return lhs.id < rhs.id
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }) {
            result[trimHandleAnchorKey(clipNodeID: gap.leftClipNodeID, edge: .trailing)] = gap.id
            result[trimHandleAnchorKey(clipNodeID: gap.rightClipNodeID, edge: .leading)] = gap.id
        }
        return result
    }

    private nonisolated static func trimHandleAnchorKey(
        clipNodeID: String,
        edge: ClipTrimHandleEdge
    ) -> String {
        "\(clipNodeID)|\(edge.rawValue)"
    }

    private nonisolated static func clipNodesSortedForRangeScan(_ clipNodes: [ClipNode]) -> [ClipNode] {
        clipNodes.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                if lhs.timelineEndFrame == rhs.timelineEndFrame {
                    return lhs.id < rhs.id
                }
                return lhs.timelineEndFrame < rhs.timelineEndFrame
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
    }

    private nonisolated static func cutBoundaryNodesSortedForFrameScan(
        _ cutBoundaryNodes: [CutBoundaryNode]
    ) -> [CutBoundaryNode] {
        cutBoundaryNodes.sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                return lhs.id < rhs.id
            }
            return lhs.frame < rhs.frame
        }
    }

    private nonisolated static func speechArtifactNodesSortedForRangeScan(
        _ speechArtifactNodes: [SpeechArtifactNode]
    ) -> [SpeechArtifactNode] {
        speechArtifactNodes.sorted { lhs, rhs in
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    return lhs.id < rhs.id
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }
    }

    private nonisolated static func speechArtifactClipSpanNodesSortedForRangeScan(
        _ speechArtifactClipSpanNodes: [SpeechArtifactClipSpanNode]
    ) -> [SpeechArtifactClipSpanNode] {
        speechArtifactClipSpanNodes.sorted { lhs, rhs in
            if lhs.startFrame == rhs.startFrame {
                if lhs.endFrame == rhs.endFrame {
                    return lhs.id < rhs.id
                }
                return lhs.endFrame < rhs.endFrame
            }
            return lhs.startFrame < rhs.startFrame
        }
    }

    private nonisolated static func forEachOverlappingClip(
        startFrame: Int,
        endFrame: Int,
        in orderedClipNodes: [ClipNode],
        _ body: (ClipNode) -> Void
    ) {
        guard endFrame > startFrame else { return }
        for clip in orderedClipNodes {
            if clip.timelineEndFrame <= startFrame { continue }
            if clip.timelineStartFrame >= endFrame { break }
            body(clip)
        }
    }

    private nonisolated static func forEachCrossedCutBoundary(
        startFrame: Int,
        endFrame: Int,
        in orderedCutBoundaryNodes: [CutBoundaryNode],
        _ body: (CutBoundaryNode) -> Void
    ) {
        guard endFrame > startFrame else { return }
        for cutBoundary in orderedCutBoundaryNodes {
            if cutBoundary.frame <= startFrame { continue }
            if cutBoundary.frame >= endFrame { break }
            body(cutBoundary)
        }
    }

    private nonisolated static func forEachOverlappingSpeechArtifact(
        startFrame: Int,
        endFrame: Int,
        in orderedSpeechArtifactNodes: [SpeechArtifactNode],
        _ body: (SpeechArtifactNode) -> Void
    ) {
        guard endFrame > startFrame else { return }
        for speechArtifact in orderedSpeechArtifactNodes {
            if speechArtifact.endFrame <= startFrame { continue }
            if speechArtifact.startFrame >= endFrame { break }
            body(speechArtifact)
        }
    }

    private nonisolated static func forEachOverlappingSpeechArtifactClipSpan(
        startFrame: Int,
        endFrame: Int,
        in orderedSpeechArtifactClipSpanNodes: [SpeechArtifactClipSpanNode],
        _ body: (SpeechArtifactClipSpanNode) -> Void
    ) {
        guard endFrame > startFrame else { return }
        for speechArtifactClipSpan in orderedSpeechArtifactClipSpanNodes {
            if speechArtifactClipSpan.endFrame <= startFrame { continue }
            if speechArtifactClipSpan.startFrame >= endFrame { break }
            body(speechArtifactClipSpan)
        }
    }

    private nonisolated static func estimatedEdgeCapacity(
        mediaNodes: [MediaNode],
        timelineTrackNodes: [TimelineTrackNode],
        clipNodes: [ClipNode],
        clipTrimHandleNodes: [ClipTrimHandleNode],
        clipOperationCandidateNodes: [ClipOperationCandidateNode],
        timelineOrderedClipGroups: [[ClipNode]],
        captionTrackNodes: [CaptionTrackNode],
        captionSegmentNodes: [CaptionSegmentNode],
        captionSegmentClipSpanNodes: [CaptionSegmentClipSpanNode],
        cutBoundaryNodes: [CutBoundaryNode],
        clipSeamNodes: [ClipSeamNode],
        timelineGapNodes: [TimelineGapNode],
        speechArtifactNodes: [SpeechArtifactNode],
        speechArtifactClipSpanNodes: [SpeechArtifactClipSpanNode]
    ) -> Int {
        let adjacentClipUpperBound = timelineOrderedClipGroups.reduce(0) { partial, clips in
            addingEdgeCapacity(partial, max(0, clips.count - 1))
        }
        var capacity = 0
        capacity = addingEdgeCapacity(capacity, mediaNodes.count)
        capacity = addingEdgeCapacity(capacity, timelineTrackNodes.count)
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(clipNodes.count, by: 5))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(clipTrimHandleNodes.count, by: 6))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(clipOperationCandidateNodes.count, by: 8))
        capacity = addingEdgeCapacity(capacity, captionTrackNodes.count)
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(captionSegmentNodes.count, by: 2))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(captionSegmentClipSpanNodes.count, by: 5))
        capacity = addingEdgeCapacity(capacity, cutBoundaryNodes.count)
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(clipSeamNodes.count, by: 5))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(timelineGapNodes.count, by: 6))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(speechArtifactNodes.count, by: 2))
        capacity = addingEdgeCapacity(capacity, multiplyingEdgeCapacity(speechArtifactClipSpanNodes.count, by: 5))
        return addingEdgeCapacity(capacity, adjacentClipUpperBound)
    }

    private nonisolated static func addingEdgeCapacity(_ lhs: Int, _ rhs: Int) -> Int {
        let result = lhs.addingReportingOverflow(rhs)
        return result.overflow ? Int.max : result.partialValue
    }

    private nonisolated static func multiplyingEdgeCapacity(_ value: Int, by multiplier: Int) -> Int {
        let result = value.multipliedReportingOverflow(by: multiplier)
        return result.overflow ? Int.max : result.partialValue
    }

    private nonisolated static func deduplicatedEdges(_ edges: [Edge]) -> [Edge] {
        var seen = Set<Edge>()
        var result: [Edge] = []
        seen.reserveCapacity(edges.count)
        result.reserveCapacity(edges.count)
        for edge in edges.sorted() {
            guard seen.insert(edge).inserted else { continue }
            result.append(edge)
        }
        return result
    }

    private nonisolated static func mediaIdentity(for asset: MediaAsset, photoLibraryIdentifier: String?) -> String {
        if let photoLibraryIdentifier, !photoLibraryIdentifier.isEmpty {
            return "ph:\(photoLibraryIdentifier)"
        }
        return asset.url.stableGraphIdentity
    }

    private nonisolated static func mediaIdentity(
        for clip: AISSProjectMappedClip,
        mappedFields: AISSProjectMappedFields
    ) -> String {
        if clip.sourceURL?.scheme == "ph",
           let identifier = mappedFields.photoLibraryVideoIdentifier,
           !identifier.isEmpty {
            return "ph:\(identifier)"
        }
        if let sourceURL = clip.sourceURL {
            return sourceURL.stableGraphIdentity
        }
        return "clip-source:\(clip.displayName):\(clip.order)"
    }

    private nonisolated static func timelineTrackKey(for clip: AISSProjectMappedClip) -> String {
        [
            clip.timelineTrackID,
            "\(clip.timelineTrackOrder)",
            clip.timelineTrackType
        ].joined(separator: "|")
    }

    private nonisolated static func timelineTrackNodeID(for clip: AISSProjectMappedClip) -> String {
        stableID(prefix: "timeline-track", parts: [
            clip.timelineTrackID,
            "\(clip.timelineTrackOrder)",
            clip.timelineTrackType
        ])
    }

    private nonisolated static func stableID(prefix: String, parts: [String]) -> String {
        let payload = parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "|")
        let digest = SHA256.hash(data: Data(payload.utf8))
        let hash = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        return "\(prefix):\(hash)"
    }

    private nonisolated static func frame(for time: TimeInterval, fps: Double) -> Int {
        guard fps.isFinite, fps > 0, time.isFinite else { return 0 }
        return max(0, Int((time * fps).rounded()))
    }

    private nonisolated static func time(for frame: Int, fps: Double) -> TimeInterval {
        guard fps.isFinite, fps > 0 else { return 0 }
        return TimeInterval(max(0, frame)) / fps
    }
}

extension NLEProjectGraphSnapshot {
    nonisolated enum SpeechArtifactKind: String, Equatable, Sendable {
        case vadSpeechRange
        case recognitionWindow
    }

    nonisolated struct SpeechArtifactRange: Equatable, Sendable {
        let kind: SpeechArtifactKind
        let source: String
        let start: TimeInterval
        let end: TimeInterval
        let signature: String
        let path: String

        nonisolated init(
            kind: SpeechArtifactKind,
            source: String,
            start: TimeInterval,
            end: TimeInterval,
            signature: String = "",
            path: String = ""
        ) {
            self.kind = kind
            self.source = source
            self.start = start
            self.end = end
            self.signature = signature
            self.path = path
        }
    }

    nonisolated struct ProjectNode: Equatable, Sendable {
        let id: String
        let title: String
        let sourceURL: URL?
        let storageSchema: String
        let mode: String
        let primaryFPS: Double
        let frameDuration: TimeInterval
        let totalFrames: Int
        let totalDuration: TimeInterval
        let lastPlayheadFrame: Int
    }

    nonisolated struct MediaNode: Equatable, Sendable {
        let id: String
        let stableIdentity: String
        let kind: MediaAssetKind
        let url: URL?
        let displayName: String
        let duration: TimeInterval?
        let sourceSize: CGSize?
        let photoLibraryIdentifier: String?
    }

    nonisolated struct TimelineTrackNode: Equatable, Sendable {
        let id: String
        let trackID: String
        let order: Int
        let type: String
        let startFrame: Int
        let endFrame: Int
        let start: TimeInterval
        let end: TimeInterval
        let fps: Double
        let clipCount: Int
    }

    nonisolated struct ClipNode: Equatable, Sendable {
        let id: String
        let clipID: String
        let timelineTrackNodeID: String
        let order: Int
        let kind: MediaAssetKind
        let mediaNodeID: String
        let displayName: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineStart: TimeInterval
        let timelineEnd: TimeInterval
        let sourceFrameCount: Int
        let sourceDuration: TimeInterval
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceStart: TimeInterval
        let sourceEnd: TimeInterval
        let sourceMediaFrameCount: Int
        let sourceMediaDuration: TimeInterval
        let fps: Double
        let sourceSize: CGSize?
    }

    nonisolated enum ClipTrimHandleEdge: String, Equatable, Sendable {
        case leading
        case trailing

        fileprivate var sortOrder: Int {
            switch self {
            case .leading:
                return 0
            case .trailing:
                return 1
            }
        }
    }

    nonisolated struct ClipTrimHandleNode: Equatable, Sendable {
        let id: String
        let clipNodeID: String
        let timelineTrackNodeID: String
        let mediaNodeID: String
        let edge: ClipTrimHandleEdge
        let frame: Int
        let time: TimeInterval
        let fps: Double
        let clipRelativeFrame: Int
        let clipRelativeTime: TimeInterval
    }

    nonisolated enum ClipOperationCandidateKind: String, Equatable, Sendable {
        case trimLeadingEdge
        case trimTrailingEdge
        case joinAdjacentClips
        case closeTimelineGap

        fileprivate var sortOrder: Int {
            switch self {
            case .trimLeadingEdge:
                return 0
            case .trimTrailingEdge:
                return 1
            case .joinAdjacentClips:
                return 2
            case .closeTimelineGap:
                return 3
            }
        }
    }

    nonisolated struct ClipOperationCandidateNode: Equatable, Sendable {
        let id: String
        let kind: ClipOperationCandidateKind
        let timelineTrackNodeID: String
        let primaryClipNodeID: String
        let secondaryClipNodeID: String?
        let trimHandleNodeID: String?
        let clipSeamNodeID: String?
        let timelineGapNodeID: String?
        let cutBoundaryNodeIDs: [String]
        let startFrame: Int
        let endFrame: Int
        let start: TimeInterval
        let end: TimeInterval
        let fps: Double
    }

    nonisolated struct CaptionTrackNode: Equatable, Sendable {
        let id: String
        let key: String
        let source: String
        let role: AISSProjectTextTrackRole
        let path: String
        let url: URL?
        let format: String
        let segmentCount: Int
        let signature: String
    }

    nonisolated struct CaptionSegmentNode: Equatable, Sendable {
        let id: String
        let trackNodeID: String
        let trackKey: String
        let role: AISSProjectTextTrackRole
        let cueIndex: Int
        let duplicateOrdinal: Int
        let start: TimeInterval
        let end: TimeInterval
        let startFrame: Int
        let endFrame: Int
        let isGap: Bool
        let textCharacterCount: Int
        let speaker: String?
        let source: String?
    }

    nonisolated struct CaptionSegmentClipSpanNode: Equatable, Sendable {
        let id: String
        let captionSegmentNodeID: String
        let clipNodeID: String
        let timelineTrackNodeID: String
        let trackNodeID: String
        let role: AISSProjectTextTrackRole
        let cueIndex: Int
        let start: TimeInterval
        let end: TimeInterval
        let startFrame: Int
        let endFrame: Int
        let clipRelativeStartFrame: Int
        let clipRelativeEndFrame: Int
    }

    nonisolated struct CutBoundaryNode: Equatable, Sendable {
        let id: String
        let frame: Int
        let time: TimeInterval
        let fps: Double
        let kind: AISSProjectCutBoundaryKind
        let source: String
        let detector: String
        let status: String
    }

    nonisolated struct ClipSeamNode: Equatable, Sendable {
        let id: String
        let frame: Int
        let time: TimeInterval
        let fps: Double
        let timelineTrackNodeID: String
        let leftClipNodeID: String
        let rightClipNodeID: String
        let cutBoundaryNodeID: String
    }

    nonisolated struct TimelineGapNode: Equatable, Sendable {
        let id: String
        let startFrame: Int
        let endFrame: Int
        let start: TimeInterval
        let end: TimeInterval
        let fps: Double
        let timelineTrackNodeID: String
        let leftClipNodeID: String
        let rightClipNodeID: String
        let leftCutBoundaryNodeID: String
        let rightCutBoundaryNodeID: String
    }

    nonisolated struct SpeechArtifactNode: Equatable, Sendable {
        let id: String
        let kind: SpeechArtifactKind
        let source: String
        let start: TimeInterval
        let end: TimeInterval
        let startFrame: Int
        let endFrame: Int
        let duplicateOrdinal: Int
        let signature: String
        let path: String
    }

    nonisolated struct SpeechArtifactClipSpanNode: Equatable, Sendable {
        let id: String
        let speechArtifactNodeID: String
        let clipNodeID: String
        let timelineTrackNodeID: String
        let start: TimeInterval
        let end: TimeInterval
        let startFrame: Int
        let endFrame: Int
        let clipRelativeStartFrame: Int
        let clipRelativeEndFrame: Int
    }

    nonisolated enum EdgeKind: String, Equatable, Sendable {
        case projectContainsMedia
        case projectContainsTimelineTrack
        case projectContainsClip
        case projectContainsClipTrimHandle
        case projectContainsClipOperationCandidate
        case projectContainsCaptionTrack
        case projectContainsCaptionSegmentClipSpan
        case projectContainsCutBoundary
        case projectContainsClipSeam
        case projectContainsTimelineGap
        case projectContainsSpeechArtifact
        case projectContainsSpeechArtifactClipSpan
        case clipUsesMedia
        case clipPrecedesClip
        case timelineTrackContainsClip
        case timelineTrackContainsClipTrimHandle
        case timelineTrackContainsClipOperationCandidate
        case timelineTrackContainsClipSeam
        case timelineTrackContainsTimelineGap
        case timelineTrackContainsCaptionSegmentClipSpan
        case timelineTrackContainsSpeechArtifactClipSpan
        case clipStartsAtCutBoundary
        case clipEndsAtCutBoundary
        case clipStartsAtClipSeam
        case clipEndsAtClipSeam
        case clipPrecedesTimelineGap
        case clipOwnsTrimHandle
        case clipTrimHandleAnchorsCutBoundary
        case clipTrimHandleAnchorsClipSeam
        case clipTrimHandleAnchorsTimelineGap
        case clipOffersOperationCandidate
        case clipOperationUsesTrimHandle
        case clipOperationUsesClipSeam
        case clipOperationUsesTimelineGap
        case clipOperationUsesCutBoundary
        case clipContainsCaptionSegmentSpan
        case clipContainsSpeechArtifactSpan
        case clipSeamUsesCutBoundary
        case timelineGapPrecedesClip
        case timelineGapStartsAtCutBoundary
        case timelineGapEndsAtCutBoundary
        case trackContainsCaptionSegment
        case captionSegmentOverlapsClip
        case captionSegmentCrossesCutBoundary
        case captionSegmentProjectsToClipSpan
        case captionSegmentOverlapsSpeechArtifact
        case captionSegmentOverlapsSpeechArtifactClipSpan
        case speechArtifactOverlapsClip
        case speechArtifactCrossesCutBoundary
        case speechArtifactProjectsToClipSpan
    }

    nonisolated struct Edge: Comparable, Hashable, Sendable {
        let sourceID: String
        let targetID: String
        let kind: EdgeKind

        nonisolated static func < (lhs: Edge, rhs: Edge) -> Bool {
            if lhs.sourceID == rhs.sourceID {
                if lhs.targetID == rhs.targetID {
                    return lhs.kind.rawValue < rhs.kind.rawValue
                }
                return lhs.targetID < rhs.targetID
            }
            return lhs.sourceID < rhs.sourceID
        }
    }
}

private extension URL {
    nonisolated var stableGraphIdentity: String {
        if isFileURL {
            return standardizedFileURL.path
        }
        return absoluteString
    }
}
