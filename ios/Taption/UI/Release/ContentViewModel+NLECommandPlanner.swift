import Foundation
import TaptionCoreEngine

enum NLECommandProposalApplyResult: Equatable {
    case applied(TaptionEditingChangeReceipt)
    case rejected(TaptionEditingCommandRejection)
    case invalidAppMapping
}

extension ContentViewModel {
    func currentTaptionEditingSnapshot() -> TaptionEditingSnapshot {
        TaptionEditingSnapshot(
            identity: TaptionEditingDocumentIdentity(
                generationID: taptionEditingDocumentGenerationID,
                revision: nleTimelineClipsRevision
            ),
            clips: nleTimelineClips.map(packageClip),
            timelineFPS: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
    }

    func planTaptionEditingCommands(
        _ commands: [NLESingleVideoTrackCommand],
        batchID: String = UUID().uuidString.lowercased()
    ) -> TaptionEditingCommandPlan {
        let snapshot = currentTaptionEditingSnapshot()
        return TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: batchID,
                expectedIdentity: snapshot.identity,
                commands: commands
            ),
            against: snapshot
        )
    }

    @discardableResult
    func applyTaptionEditingProposal(
        _ proposal: TaptionEditingProposal
    ) -> NLECommandProposalApplyResult {
        let currentSnapshot = currentTaptionEditingSnapshot()
        switch TaptionEditingCommandPlanner.accept(proposal, against: currentSnapshot) {
        case .rejected(let rejection):
            return .rejected(rejection)
        case .accepted(_, let receipt) where receipt.isNoOp:
            return .applied(receipt)
        case .accepted:
            break
        }
        guard let rebuilt = NLESingleVideoTrackEngineAdapter.rebuild(
            proposal.proposedClips,
            originals: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            return .invalidAppMapping
        }

        let beforeTimeline = currentNLETimelineEditSnapshot()
        let beforeSubtitles = subtitles
        let previousClips = nleTimelineClips
        let focusFrame = proposal.receipt.changes.compactMap(\.after?.timelineStartFrame).min()
            ?? videoState.currentFrame

        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: rebuilt)
        nleTimelineClips = rebuilt
        _ = applyNLETimelineSpeechRangeRemap(previousClips: previousClips, updatedClips: rebuilt)
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: rebuilt,
            subtitles: beforeSubtitles,
            fps: nleTimelinePrimaryFPS
        )
        if let selectedNLEClipID,
           !rebuilt.contains(where: { $0.id == selectedNLEClipID }) {
            self.selectedNLEClipID = rebuilt.first?.id
        }
        registerNLETimelineEdit(before: beforeTimeline, beforeSubtitles: beforeSubtitles)
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: rebuilt.first(where: { $0.id == selectedNLEClipID })?.displayName
                ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "editing_command_batch",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true
        )
        return .applied(proposal.receipt)
    }

    private var taptionEditingDocumentGenerationID: String {
        if let url = loadedAISSProjectURL?.standardizedFileURL {
            return "project:\(url.path)"
        }
        let sourceIDs = nleTimelineClips.map(\.sourceInstanceID).sorted().joined(separator: ",")
        return "session:\(sourceIDs)"
    }
}
