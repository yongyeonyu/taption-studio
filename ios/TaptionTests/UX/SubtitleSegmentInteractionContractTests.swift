import Foundation
import Testing
@testable import Taption

@Suite("Protected subtitle segment interaction")
struct SubtitleSegmentInteractionContractTests {
    @Test func onlyDirectlyMovedSubtitleUsesMoveModeChrome() {
        let movingID = UUID()
        let crossedID = UUID()
        let replacements: Set<UUID> = [movingID, crossedID]

        #expect(
            SubtitleWholeSegmentMoveVisualPolicy.usesDirectMovingStyle(
                segmentID: movingID,
                selectedSegmentID: movingID,
                visualKind: .segmentReorder,
                replacementSegmentIDs: replacements
            )
        )
        #expect(
            !SubtitleWholeSegmentMoveVisualPolicy.usesDirectMovingStyle(
                segmentID: crossedID,
                selectedSegmentID: movingID,
                visualKind: .segmentReorder,
                replacementSegmentIDs: replacements
            )
        )
    }

    private let fps = 30.0

    @Test func engineAdapterOwnsTrimAndMergeFrameMath() throws {
        let source = SubtitleBoundaryFrameRange(
            startFrame: 10,
            endFrame: 30
        )

        #expect(
            SubtitleSegmentInteractionEngineAdapter.trimRange(
                source,
                edge: .start,
                targetFrame: 20,
                totalFrames: 100,
                minimumDurationFrames: 1
            ) == SubtitleBoundaryFrameRange(
                startFrame: 20,
                endFrame: 30
            )
        )
        #expect(
            SubtitleSegmentInteractionEngineAdapter.trimRange(
                source,
                edge: .end,
                targetFrame: 25,
                totalFrames: 100,
                minimumDurationFrames: 1
            ) == SubtitleBoundaryFrameRange(
                startFrame: 10,
                endFrame: 25
            )
        )
        #expect(
            SubtitleSegmentInteractionEngineAdapter.mergedRange([
                SubtitleBoundaryFrameRange(startFrame: 20, endFrame: 30),
                SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 10)
            ]) == SubtitleBoundaryFrameRange(
                startFrame: 0,
                endFrame: 30
            )
        )
    }

    @Test func overwriteSweepNoOpPreservesTheAnchorAndCreatesNoProposal() {
        let anchor = segment(index: 1, startFrame: 30, endFrame: 60, text: "Anchor")
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(
            from: [anchor],
            fps: fps
        )

        let index = SubtitleOverwriteSweepIndex(
            source: [anchor],
            segmentID: anchor.id,
            sourceFrameRanges: ranges
        )
        var state = SubtitleOverwriteSweepState()
        let resolution = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: ranges[anchor.id]!
        )

        #expect(resolution.proposal == nil)
        #expect(resolution.crossedSegmentIDs.isEmpty)
        #expect(resolution.crossedBoundaryFrames.isEmpty)
        #expect(state.proposalBuildCount == 0)
        #expect(state.addedSegmentIDs.isEmpty)
        #expect(state.removedSegmentIDs.isEmpty)

        let finished = SubtitleOverwriteSweepResolver.finish(
            index: index,
            state: &state,
            targetRange: ranges[anchor.id]!
        )
        #expect(finished.proposal == nil)
        #expect(finished.crossedSegmentIDs.isEmpty)
        #expect(finished.crossedBoundaryFrames.isEmpty)
        #expect(state.proposalBuildCount == 0)
    }

    @Test func overwriteSweepPushesOneThenThreeRealRowsAndExcludesGap() throws {
        let anchor = segment(index: 1, startFrame: 0, endFrame: 30, text: "Anchor")
        let first = segment(index: 2, startFrame: 30, endFrame: 60, text: "One")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 60,
            endFrame: 90,
            fps: fps,
            index: 3
        )
        let second = segment(index: 4, startFrame: 90, endFrame: 120, text: "Two")
        let third = segment(index: 5, startFrame: 120, endFrame: 150, text: "Three")
        let source = [anchor, first, gap, second, third]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)

        var controller = SubtitleSegmentUXController()
        controller.begin(
            SubtitleSegmentUXSession(
                segmentID: anchor.id,
                phase: .overwriteSweep,
                sourceRange: try #require(ranges[anchor.id]),
                sourceFrameRanges: ranges,
                source: source
            )
        )
        let one = controller.updateOverwriteSweep(
            targetRange: SubtitleBoundaryFrameRange(startFrame: 45, endFrame: 75)
        )
        #expect(one.crossedSegmentIDs == [first.id])
        #expect(one.crossedBoundaryFrames == [30])
        #expect(one.proposal == nil)
        #expect(controller.latestDelta?.addedDimmedSegmentIDs == [first.id])
        #expect(controller.latestDelta?.removedDimmedSegmentIDs == [])

        let three = controller.updateOverwriteSweep(
            targetRange: SubtitleBoundaryFrameRange(startFrame: 105, endFrame: 135)
        )
        #expect(three.crossedSegmentIDs == [first.id, second.id, third.id])
        #expect(three.crossedBoundaryFrames == [30, 90, 120])
        #expect(three.proposal == nil)
        #expect(controller.latestDelta?.addedDimmedSegmentIDs == [second.id, third.id])
        #expect(controller.latestDelta?.removedDimmedSegmentIDs == [])

        _ = controller.updateOverwriteSweep(
            targetRange: SubtitleBoundaryFrameRange(startFrame: 105, endFrame: 135)
        )
        #expect(controller.latestDelta?.addedDimmedSegmentIDs == [])
        #expect(controller.latestDelta?.removedDimmedSegmentIDs == [])

        let plan = controller.endOverwriteSweep(
            targetRange: SubtitleBoundaryFrameRange(startFrame: 105, endFrame: 135)
        )
        guard case let .requestOverwriteConfirmation(proposal, seams, _)? = plan else {
            Issue.record("Expected end-only overwrite proposal")
            return
        }
        #expect(proposal.coveredSegmentIDs == [first.id, second.id, third.id])
        #expect(proposal.presentation == .overwriteSweep)
        #expect(seams == [30, 90, 120])
    }

    @Test func overwriteSweepRemovesTargetsImmediatelyWhenDirectionReverses() {
        let anchor = segment(index: 1, startFrame: 0, endFrame: 30, text: "Anchor")
        let first = segment(index: 2, startFrame: 30, endFrame: 60, text: "One")
        let second = segment(index: 3, startFrame: 60, endFrame: 90, text: "Two")
        let third = segment(index: 4, startFrame: 90, endFrame: 120, text: "Three")
        let source = [anchor, first, second, third]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)

        let index = SubtitleOverwriteSweepIndex(
            source: source,
            segmentID: anchor.id,
            sourceFrameRanges: ranges
        )
        var state = SubtitleOverwriteSweepState()
        let forward = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 75, endFrame: 105)
        )
        #expect(forward.crossedSegmentIDs == [first.id, second.id, third.id])
        #expect(state.addedSegmentIDs == [first.id, second.id, third.id])

        let reversed = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        )

        #expect(reversed.crossedSegmentIDs == [first.id])
        #expect(reversed.crossedBoundaryFrames == [30])
        #expect(state.addedSegmentIDs.isEmpty)
        #expect(state.removedSegmentIDs == [second.id, third.id])
        #expect(state.removedBoundaryFrames == [60, 90])
        #expect(state.proposalBuildCount == 0)
    }

    @Test func overwriteSweepAccumulatesAndReversesTowardPreviousRows() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "One")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: fps,
            index: 2
        )
        let second = segment(index: 3, startFrame: 60, endFrame: 90, text: "Two")
        let third = segment(index: 4, startFrame: 90, endFrame: 120, text: "Three")
        let anchor = segment(index: 5, startFrame: 120, endFrame: 150, text: "Anchor")
        let source = [first, gap, second, third, anchor]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)
        let index = SubtitleOverwriteSweepIndex(
            source: source,
            segmentID: anchor.id,
            sourceFrameRanges: ranges
        )

        var state = SubtitleOverwriteSweepState()
        let all = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 15, endFrame: 45)
        )
        #expect(all.crossedSegmentIDs == [first.id, second.id, third.id])
        #expect(all.crossedBoundaryFrames == [30, 90, 120])
        #expect(all.proposal == nil)

        let reversed = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 130)
        )

        #expect(reversed.crossedSegmentIDs == [third.id])
        #expect(reversed.crossedBoundaryFrames == [120])
        #expect(Set(state.removedSegmentIDs) == [first.id, second.id])
        #expect(state.proposalBuildCount == 0)
    }

    @Test func overwriteSweepHandlesTenRowsWithoutIncludingTheAnchor() {
        let anchor = segment(index: 1, startFrame: 0, endFrame: 30, text: "Anchor")
        let crossed = (0..<10).map { offset in
            segment(
                index: offset + 2,
                startFrame: 30 + offset * 30,
                endFrame: 60 + offset * 30,
                text: "S\(offset)"
            )
        }
        let source = [anchor] + crossed
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)
        let index = SubtitleOverwriteSweepIndex(
            source: source,
            segmentID: anchor.id,
            sourceFrameRanges: ranges
        )
        var state = SubtitleOverwriteSweepState()
        let resolution = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 300, endFrame: 330)
        )

        #expect(resolution.crossedSegmentIDs == crossed.map(\.id))
        #expect(!resolution.crossedSegmentIDs.contains(anchor.id))
        #expect(resolution.crossedBoundaryFrames.count == 10)
        #expect(resolution.proposal == nil)
        #expect(state.addedSegmentIDs == crossed.map(\.id))
        #expect(state.proposalBuildCount == 0)

        let reversed = SubtitleOverwriteSweepResolver.update(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 120)
        )
        #expect(reversed.crossedSegmentIDs == Array(crossed.prefix(3)).map(\.id))
        #expect(state.removedSegmentIDs == Array(crossed.suffix(7)).map(\.id))
        #expect(state.proposalBuildCount == 0)

        let finished = SubtitleOverwriteSweepResolver.finish(
            index: index,
            state: &state,
            targetRange: SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 120)
        )
        #expect(finished.proposal?.coveredSegmentIDs == Array(crossed.prefix(3)).map(\.id))
        #expect(state.proposalBuildCount == 1)
    }

    @Test func controllerEndsInExplicitOverwriteConfirmationPlan() throws {
        let anchor = segment(index: 1, startFrame: 0, endFrame: 30, text: "Anchor")
        let next = segment(index: 2, startFrame: 30, endFrame: 60, text: "Next")
        let source = [anchor, next]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)
        let expectedRevision = SubtitleSegmentUXSourceRevision.resolve(
            source: source,
            sourceFrameRanges: ranges
        )
        var controller = SubtitleSegmentUXController()
        controller.begin(
            SubtitleSegmentUXSession(
                segmentID: anchor.id,
                phase: .overwriteSweep,
                sourceRange: try #require(ranges[anchor.id]),
                sourceFrameRanges: ranges,
                source: source
            )
        )

        let resolvedPlan = controller.endOverwriteSweep(
            targetRange: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        )
        let plan = try #require(resolvedPlan)
        guard case let .requestOverwriteConfirmation(proposal, seams, revision) = plan else {
            Issue.record("Expected overwrite confirmation")
            return
        }
        #expect(proposal.coveredSegmentIDs == [next.id])
        #expect(proposal.sourceRevision == expectedRevision)
        #expect(seams == [30])
        #expect(revision == expectedRevision)
        #expect(controller.session == nil)
    }

    @Test func visualAndSeamContractsStayCentralized() {
        #expect(SubtitleSegmentVisualContract.sourceGhostOpacity == 0.30)
        #expect(SubtitleSegmentVisualContract.normalSegmentZ < SubtitleSegmentVisualContract.sourceGhostZ)
        #expect(SubtitleSegmentVisualContract.sourceGhostZ < SubtitleSegmentVisualContract.movingSegmentZ)
        #expect(SubtitleSegmentVisualContract.movingSegmentZ < SubtitleSegmentVisualContract.overwriteBoundaryZ)
        #expect(SubtitleSegmentVisualContract.overwriteBoundaryZ < SubtitleSegmentVisualContract.inactiveHandleZ)
        #expect(SubtitleSegmentVisualContract.inactiveHandleZ < SubtitleSegmentVisualContract.activeHandleZ)
        #expect(SubtitleSegmentVisualContract.boundaryDashPattern == [4, 3])

        let left = UUID()
        let right = UUID()
        #expect(SubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
            segmentID: left,
            nextSegmentID: right,
            selectedSegmentID: left
        ))
        #expect(!SubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
            segmentID: right,
            previousSegmentID: left,
            selectedSegmentID: left
        ))
        #expect(!SubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
            segmentID: left,
            nextSegmentID: right,
            selectedSegmentID: right
        ))
        #expect(SubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
            segmentID: right,
            previousSegmentID: left,
            selectedSegmentID: right
        ))
    }

    @Test func sharedSeamHandlesDefaultToTheLeftEndAtFirstMiddleAndLastPositions() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "First")
        let middle = segment(index: 2, startFrame: 30, endFrame: 60, text: "Middle")
        let last = segment(index: 3, startFrame: 60, endFrame: 90, text: "Last")
        let attachedKeys = attachedHandleKeys(first, middle, last)

        let owners = SubtitleSharedSeamHandleOwnershipPolicy.resolve(
            orderedRealSegments: [first, middle, last],
            attachedBoundaryHandleKeys: attachedKeys,
            selectedSegmentID: nil
        )

        #expect(owners.count == 2)
        #expect(owners.contains(handle(first, .end)))
        #expect(owners.contains(handle(middle, .end)))
        #expect(!owners.contains(handle(middle, .start)))
        #expect(!owners.contains(handle(last, .start)))
    }

    @Test func sharedSeamHandlesPreferTheSelectedFirstSubtitle() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "First")
        let middle = segment(index: 2, startFrame: 30, endFrame: 60, text: "Middle")
        let last = segment(index: 3, startFrame: 60, endFrame: 90, text: "Last")

        let owners = SubtitleSharedSeamHandleOwnershipPolicy.resolve(
            orderedRealSegments: [first, middle, last],
            attachedBoundaryHandleKeys: attachedHandleKeys(first, middle, last),
            selectedSegmentID: first.id
        )

        #expect(owners == [
            handle(first, .start),
            handle(first, .end),
            handle(middle, .end),
        ])
    }

    @Test func sharedSeamHandlesPreferBothSidesOfTheSelectedMiddleSubtitle() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "First")
        let middle = segment(index: 2, startFrame: 30, endFrame: 60, text: "Middle")
        let last = segment(index: 3, startFrame: 60, endFrame: 90, text: "Last")

        let owners = SubtitleSharedSeamHandleOwnershipPolicy.resolve(
            orderedRealSegments: [first, middle, last],
            attachedBoundaryHandleKeys: attachedHandleKeys(first, middle, last),
            selectedSegmentID: middle.id
        )

        #expect(owners == [handle(middle, .start), handle(middle, .end)])
    }

    @Test func sharedSeamHandlesPreferTheSelectedLastSubtitle() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "First")
        let middle = segment(index: 2, startFrame: 30, endFrame: 60, text: "Middle")
        let last = segment(index: 3, startFrame: 60, endFrame: 90, text: "Last")

        let owners = SubtitleSharedSeamHandleOwnershipPolicy.resolve(
            orderedRealSegments: [first, middle, last],
            attachedBoundaryHandleKeys: attachedHandleKeys(first, middle, last),
            selectedSegmentID: last.id
        )

        #expect(owners == [
            handle(first, .end),
            handle(last, .start),
            handle(last, .end),
        ])
    }

    @Test func sharedSeamHandlesKeepBothDetachedEdgesOfTheSelectedSubtitle() {
        let first = segment(index: 1, startFrame: 0, endFrame: 30, text: "First")
        let last = segment(index: 2, startFrame: 30, endFrame: 60, text: "Last")

        let owners = SubtitleSharedSeamHandleOwnershipPolicy.resolve(
            orderedRealSegments: [first, last],
            attachedBoundaryHandleKeys: [handle(first, .end)],
            selectedSegmentID: first.id
        )

        #expect(owners == [handle(first, .start), handle(first, .end)])
    }

    @Test func overwriteSourceRevisionChangesWhenAnyCoveredBoundaryChanges() {
        let anchor = segment(index: 1, startFrame: 0, endFrame: 30, text: "Anchor")
        let covered = segment(index: 2, startFrame: 30, endFrame: 60, text: "Covered")
        let source = [anchor, covered]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: source, fps: fps)
        let original = SubtitleSegmentUXSourceRevision.resolve(
            source: source,
            sourceFrameRanges: ranges
        )
        var changedRanges = ranges
        changedRanges[covered.id] = SubtitleBoundaryFrameRange(
            startFrame: 31,
            endFrame: 61
        )
        let changed = SubtitleSegmentUXSourceRevision.resolve(
            source: source,
            sourceFrameRanges: changedRanges
        )

        #expect(original != changed)
    }

    @Test func renderingAndOverwriteDecisionsStayBehindTheProtectedUXAPI() throws {
        let host = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")
        #expect(host.contains("SubtitleSegmentVisualContract.sourceGhostOpacity"))
        #expect(host.contains("SubtitleSegmentVisualContract.boundaryLayerDashPattern"))
        #expect(host.contains("SubtitleSegmentVisualContract.inactiveHandleZ"))
        #expect(host.contains("SubtitleSegmentVisualContract.activeHandleZ"))
        #expect(!host.contains("withAlphaComponent(0.30)"))
        #expect(!host.contains("lineDashPattern = [4, 3]"))

        let swiftUISurface = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        #expect(swiftUISurface.contains("SubtitleSegmentVisualContract.inactiveHandleZ"))
        #expect(swiftUISurface.contains("SubtitleSegmentVisualContract.activeHandleZ"))
        #expect(swiftUISurface.contains("SubtitleSegmentVisualContract.movingSegmentZ"))
        #expect(swiftUISurface.contains("allowsSubtitleSegmentMovement"))
        #expect(swiftUISurface.contains("usesZoomIndependentMoveOverlay"))
        #expect(!swiftUISurface.contains("promoteBoundaryHandleDragToSegmentReorder("))
        #expect(!swiftUISurface.contains("boundaryHandleSegmentReorderTargetStartFrame("))
        let arrowHandle = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        #expect(arrowHandle.contains("onBeginDrag(.singleEdge)"))
        #expect(!arrowHandle.contains("singleEdgeMove"))
        #expect(!arrowHandle.contains("DispatchWorkItem"))

        let gestureOwner = try sourceText(
            "Taption/UX/Release/SubtitleFrameTrackGestureManager+Drag.swift"
        )
        #expect(gestureOwner.contains("subtitleSegmentUXController.begin("))
        #expect(gestureOwner.contains(".updateOverwriteSweep("))
        #expect(gestureOwner.contains("subtitleSegmentUXController.endOverwriteSweep("))
        #expect(!gestureOwner.contains("SubtitleOverwriteSweepResolver.resolve("))
        #expect(gestureOwner.contains("?? boundaryDragRealRowsContext?.ranges[segmentID]"))
        #expect(gestureOwner.contains("phase: .mergeProposal"))
        #expect(gestureOwner.contains("visualKind: .segmentMove"))
        #expect(gestureOwner.contains("proposal.proposedStartFrame"))

        let popupOwner = try sourceText(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        let cancelPopup = try #require(
            popupOwner.components(
                separatedBy: "func cancelSubtitleMergeProposalPopup()"
            ).last?.components(
                separatedBy: "func confirmSubtitleMergeProposal("
            ).first
        )
        #expect(cancelPopup.contains("publishCanonicalRestore("))
        #expect(!cancelPopup.contains("proposal.presentation == .overwriteSweep"))
        #expect(popupOwner.contains("phase: .cancelled"))

        let controller = try sourceText(
            "Taption/UX/Release/SubtitleSegmentInteraction/SubtitleSegmentUXController.swift"
        )
        #expect(controller.contains("packaged.updateOverwriteSweep("))
        #expect(controller.contains("packaged.endOverwriteSweep("))
        #expect(controller.contains("SubtitleOverwriteSweepResolver.map("))
        #expect(!controller.contains("SubtitleOverwriteSweepResolver.update("))
        #expect(!controller.contains("SubtitleOverwriteSweepResolver.finish("))
        #expect(!controller.contains("SubtitleOverwriteSweepResolver.resolve("))
        #expect(!controller.contains("source: [SubtitleSegment]"))

        let resolver = try sourceText(
            "Taption/UX/Release/SubtitleSegmentInteraction/SubtitleOverwriteSweepResolver.swift"
        )
        let hotPath = try #require(
            resolver.components(separatedBy: "static func update(").last?
                .components(separatedBy: "static func finish(").first
        )
        #expect(!hotPath.contains(".sorted"))
        #expect(!hotPath.contains(".filter"))
        #expect(!hotPath.contains("SubtitleSegmentMergeProposal("))

        let dragCommit = try sourceText(
            "Taption/UX/Release/ContentViewModel+SubtitleDrag.swift"
        )
        #expect(dragCommit.contains("func commitSubtitleDragRows("))
        #expect(dragCommit.contains("after: stagedRows"))
        #expect(dragCommit.contains("writeBack.projectionApplied"))
        #expect(dragCommit.contains("subtitleSourceRevision - revisionBefore == 1"))
        #expect(!dragCommit.contains("defersNextTransientSourceSubtitlePresentation"))

        let viewModel = try sourceText(
            "Taption/UI/Release/ContentViewModel.swift"
        )
        #expect(!viewModel.contains("DeferredSourceSubtitlePresentation"))
        #expect(!viewModel.contains("pendingDeferredSourceSubtitlePresentation"))
    }

    @Test func lowZoomKeepsOnlyWholeSubtitleMovementInteractive() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        let partition = try #require(
            source.components(separatedBy: "let c114PrimitivePartition:")
                .last?.components(
                    separatedBy: "let c114InteractiveBlockLayouts"
                ).first
        )
        // Below the editing zoom only whole-subtitle movement keeps a hit target;
        // a document locked by the queue additionally hit-tests blocks so a tap
        // can still scrub (introduced with the queue document lock).
        let flatPartition = partition.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(flatPartition.contains(
            "(allowsSubtitleSegmentMovement || (isDocumentEditingBlocked && showsTimelineSegmentBlocks)) ? visibleBlockLayouts : []"
        ))

        let overlay = try #require(
            source.components(separatedBy: "if usesC137TrackHitTestOverlay {")
                .last?.components(
                    separatedBy: "ForEach(c114ChromeOverlayBlockLayouts)"
                ).first
        )
        let singleTap = try #require(
            overlay.components(separatedBy: "onSingleTap:").last?
                .components(separatedBy: "onDoubleTap:").first
        )
        let longPress = try #require(
            overlay.components(separatedBy: "onLongPressBegan:").last?
                .components(separatedBy: "onLongPressCancelled:").first
        )
        #expect(singleTap.contains("guard allowsTimelineEditing || isDocumentEditingBlocked else"))
        #expect(longPress.contains("guard allowsSubtitleSegmentMovement"))
        #expect(!longPress.contains("guard allowsTimelineEditing"))
        #expect(!longPress.contains("!hit.layout.block.segment.isGap"))
    }

    @Test func reorderHidesSourceChromeTogetherWithCanonicalPixels() throws {
        let source = try sourceText(
            "Taption/UI/Release/SegmentTimelineBlockView.swift"
        )
        let reorderBody = try #require(
            source.components(
                separatedBy: "// The retained reorder packet is the only visible owner for"
            ).last?.components(separatedBy: ".contentShape(Rectangle())").first
        )
        let chrome = try #require(
            reorderBody.range(of: ".overlay(segmentChromeOverlay)")
        )
        let opacity = try #require(
            reorderBody.range(
                of: ".opacity(suppressesCanonicalPixels ? 0 : 1)"
            )
        )

        // The opacity must wrap the chrome as well as fill/text. Cancellation
        // clears the same `suppressesCanonicalPixels` input and restores it.
        #expect(chrome.lowerBound < opacity.lowerBound)
    }

    private func segment(
        index: Int,
        startFrame: Int,
        endFrame: Int,
        text: String
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: Double(startFrame) / fps,
            end: Double(endFrame) / fps,
            text: text
        )
    }

    private func handle(
        _ segment: SubtitleSegment,
        _ edge: SubtitleBoundaryEdge
    ) -> SubtitleBoundaryHandleKey {
        SubtitleBoundaryHandleKey(segmentID: segment.id, edge: edge)
    }

    private func attachedHandleKeys(
        _ segments: SubtitleSegment...
    ) -> Set<SubtitleBoundaryHandleKey> {
        guard segments.count > 1 else { return [] }
        var keys: Set<SubtitleBoundaryHandleKey> = []
        for (left, right) in zip(segments.dropLast(), segments.dropFirst()) {
            keys.insert(handle(left, .end))
            keys.insert(handle(right, .start))
        }
        return keys
    }

    private func sourceText(_ path: String) throws -> String {
        try EditorSourceContractReader.read(path)
    }
}
