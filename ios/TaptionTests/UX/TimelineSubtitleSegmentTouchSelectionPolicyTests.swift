import Testing
import CoreGraphics

@testable import Taption

struct TimelineSubtitleSegmentTouchSelectionPolicyTests {
    private let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private let thirdID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

    @Test func segmentBodyIdentityDoesNotDependOnKeyboardPreservingMode() {
        let bodyID = TimelineSegmentBodyIdentity.bodyID(for: firstID)

        #expect(bodyID == TimelineSegmentBodyIdentity.bodyID(for: firstID))
        #expect(bodyID == "\(firstID.uuidString)-body")
        #expect(!bodyID.contains("editing"))
        #expect(!bodyID.contains("normal"))
    }

    @Test func textFocusRequestPolicyCoalescesPendingAndFocusedRequests() {
        #expect(TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: true,
            suppressesTextFocusAcquisition: false,
            isTextFocused: false,
            isRequestPending: false
        ))
        #expect(!TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: true,
            suppressesTextFocusAcquisition: false,
            isTextFocused: false,
            isRequestPending: true
        ))
        #expect(!TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: true,
            suppressesTextFocusAcquisition: false,
            isTextFocused: true,
            isRequestPending: false
        ))
        #expect(!TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: true,
            suppressesTextFocusAcquisition: true,
            isTextFocused: false,
            isRequestPending: false
        ))
        #expect(!TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: false,
            suppressesTextFocusAcquisition: false,
            isTextFocused: false,
            isRequestPending: false
        ))
    }

    @Test func primeSelectionRequiresInteractiveUnselectedSubtitle() {
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
                isGap: false,
                isTextEditing: false,
                isSelected: false,
                didPrimeCurrentTouch: false
            )
        )
    }

    @Test func primeSelectionSkipsGapEditingAndRepeatedTouches() {
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
                isGap: true,
                isTextEditing: false,
                isSelected: false,
                didPrimeCurrentTouch: false
            )
        )
        #expect(
            !TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
                isGap: false,
                isTextEditing: true,
                isSelected: false,
                didPrimeCurrentTouch: false
            )
        )
        #expect(
            !TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
                isGap: false,
                isTextEditing: false,
                isSelected: true,
                didPrimeCurrentTouch: false
            )
        )
        #expect(
            !TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
                isGap: false,
                isTextEditing: false,
                isSelected: false,
                didPrimeCurrentTouch: true
            )
        )
    }

    @Test func accessibilityValuePrefixesSelectionState() {
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.accessibilityValue(
                isSelected: true,
                text: "Hello"
            ) == "selected yes | Hello"
        )
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.accessibilityValue(
                isSelected: false,
                text: "  "
            ) == "selected no"
        )
    }

    @Test func gapCenterTapPrefersAddSubtitleAction() {
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
                locationX: 100,
                blockWidth: 200
            )
        )
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
                locationX: 40,
                blockWidth: 80
            )
        )
    }

    @Test func gapEdgeTapKeepsSelectionAction() {
        #expect(
            !TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
                locationX: 20,
                blockWidth: 200
            )
        )
        #expect(
            !TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
                locationX: 180,
                blockWidth: 200
            )
        )
    }

    @Test func collapsedBlockVisibilityHidesTextBelowReadableWidth() {
        #expect(
            !TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: TimelineSubtitleSegmentContentVisibilityPolicy.collapsedBlockMaximumWidth - 0.1,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
        #expect(
            TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: TimelineSubtitleSegmentContentVisibilityPolicy.collapsedBlockMaximumWidth,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
    }

    @Test func collapsedBlockVisibilityKeepsTextVisibleWhileEditing() {
        #expect(
            TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: 1,
                isTextEditing: true,
                usesAggressivePhoneSegmentSimplification: true
            )
        )
    }

    @Test func collapsedBlockVisibilityPreservesPhoneSimplification() {
        #expect(
            !TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: TimelineSubtitleSegmentContentVisibilityPolicy.collapsedBlockMaximumWidth + 12,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: true
            )
        )
    }

    @Test func collapsedSubtitlePopupAppearsWhenTextIsHidden() {
        #expect(
            TimelineSubtitleSegmentContentVisibilityPolicy.shouldShowCurrentSubtitlePopup(
                text: "Hidden line",
                blockDisplayWidth: TimelineSubtitleSegmentContentVisibilityPolicy.collapsedBlockMaximumWidth - 1,
                textEdgeInset: 46,
                timelineFontSize: 15,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
    }

    @Test func collapsedSubtitlePopupAppearsWhenRenderedTextWouldTruncate() {
        #expect(
            TimelineSubtitleSegmentContentVisibilityPolicy.shouldShowCurrentSubtitlePopup(
                text: "This subtitle is much longer than the visible segment lane",
                blockDisplayWidth: 180,
                textEdgeInset: 46,
                timelineFontSize: 15,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
    }

    @Test func collapsedSubtitlePopupStaysHiddenForReadableOrEditingText() {
        #expect(
            !TimelineSubtitleSegmentContentVisibilityPolicy.shouldShowCurrentSubtitlePopup(
                text: "Short",
                blockDisplayWidth: 220,
                textEdgeInset: 46,
                timelineFontSize: 15,
                isTextEditing: false,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
        #expect(
            !TimelineSubtitleSegmentContentVisibilityPolicy.shouldShowCurrentSubtitlePopup(
                text: "Editing text should stay in the field",
                blockDisplayWidth: 80,
                textEdgeInset: 46,
                timelineFontSize: 15,
                isTextEditing: true,
                usesAggressivePhoneSegmentSimplification: false
            )
        )
    }

    @Test func segmentIDForFrameReturnsContainingSegmentWhenInsideRange() {
        let blocks: [TimelineSubtitleSegmentTouchSelectionPolicy.FrameBlock] = [
            .init(id: firstID, startFrame: 0, endFrame: 60),
            .init(id: secondID, startFrame: 60, endFrame: 120),
            .init(id: thirdID, startFrame: 120, endFrame: 180)
        ]

        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(75, blocks: blocks) == secondID
        )
    }

    @Test func segmentIndexForFrameReturnsContainingIndexWithOnSegmentFlag() {
        let blocks: [TimelineSubtitleSegmentTouchSelectionPolicy.FrameBlock] = [
            .init(id: firstID, startFrame: 0, endFrame: 60),
            .init(id: secondID, startFrame: 60, endFrame: 120),
            .init(id: thirdID, startFrame: 120, endFrame: 180)
        ]

        let insideHit = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            75,
            blocks: blocks
        )
        #expect(insideHit?.index == 1)
        #expect(insideHit?.isInside == true)

        let outsideHit = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            -4,
            blocks: blocks
        )
        #expect(outsideHit?.index == 0)
        #expect(outsideHit?.isInside == false)

        let outsideRightHit = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            181,
            blocks: blocks
        )
        #expect(outsideRightHit?.index == 2)
        #expect(outsideRightHit?.isInside == false)
    }

    @Test func segmentIDForFrameReturnsNearestNeighborWhenBetweenSegments() {
        let blocks: [TimelineSubtitleSegmentTouchSelectionPolicy.FrameBlock] = [
            .init(id: firstID, startFrame: 0, endFrame: 50),
            .init(id: secondID, startFrame: 80, endFrame: 130),
            .init(id: thirdID, startFrame: 140, endFrame: 200)
        ]

        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(64, blocks: blocks) == firstID
        )
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(74, blocks: blocks) == secondID
        )
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(2, blocks: blocks) == firstID
        )
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(260, blocks: blocks) == thirdID
        )
    }

    @Test func resolutionInvalidationSignatureIgnoresTextOnlyChanges() {
        let base = SubtitleSegment(index: 1, start: 0, end: 2, text: "Line A")
        let editedText = SubtitleSegment(
            id: base.id,
            index: base.index,
            start: base.start,
            end: base.end,
            text: "Line A edited"
        )
        let before = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionInvalidationSignature(
            for: [base],
            fps: 30
        )
        let after = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionInvalidationSignature(
            for: [editedText],
            fps: 30
        )

        #expect(before == after)
    }

    @Test func resolutionRefreshTokenIgnoresTextOnlyChanges() {
        let base = SubtitleSegment(index: 1, start: 0, end: 2, text: "Line A")
        let editedText = SubtitleSegment(
            id: base.id,
            index: base.index,
            start: base.start,
            end: base.end,
            text: "Line A edited"
        )

        let before = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [base],
            fps: 30
        )
        let after = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [editedText],
            fps: 30
        )

        #expect(before == after)
    }

    @Test func resolutionInvalidationSignatureChangesWhenTimingOrFPSChanges() {
        let base = SubtitleSegment(index: 1, start: 0, end: 2, text: "Line")
        let moved = SubtitleSegment(
            id: base.id,
            index: base.index,
            start: 0.1,
            end: 2.1,
            text: base.text
        )

        let baseSignature = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionInvalidationSignature(
            for: [base],
            fps: 30
        )
        let timingChangedSignature = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionInvalidationSignature(
            for: [moved],
            fps: 30
        )
        let fpsChangedSignature = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionInvalidationSignature(
            for: [base],
            fps: 29.97
        )

        #expect(baseSignature != timingChangedSignature)
        #expect(baseSignature != fpsChangedSignature)
    }

    @Test func resolutionRefreshTokenChangesWhenStructureOrFPSChanges() {
        let base = SubtitleSegment(index: 1, start: 0, end: 2, text: "Line")
        let moved = SubtitleSegment(
            id: base.id,
            index: base.index,
            start: 0.1,
            end: 2.1,
            text: base.text
        )
        let gapChanged = SubtitleSegment(
            id: base.id,
            index: base.index,
            start: base.start,
            end: base.end,
            text: base.text,
            detail: nil,
            isGap: true
        )

        let baseToken = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [base],
            fps: 30
        )
        let timingChangedToken = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [moved],
            fps: 30
        )
        let fpsChangedToken = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [base],
            fps: 29.97
        )
        let gapChangedToken = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: [gapChanged],
            fps: 30
        )

        #expect(baseToken != timingChangedToken)
        #expect(baseToken != fpsChangedToken)
        #expect(baseToken != gapChangedToken)
    }

    @Test func prepareSelectionResolutionBuildsMatchingSignatureAndContextRows() {
        let first = SubtitleSegment(index: 1, start: 4.0, end: 5.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let preparation = TimelineSubtitleSegmentTouchSelectionPolicy.prepareSelectionResolution(
            for: [first, second, third],
            fps: 30
        )

        #expect(preparation.context.rows.map(\.id) == [second.id, third.id, first.id])
        #expect(preparation.signature.entries.map(\.id) == [second.id, third.id, first.id])
        #expect(preparation.signature.entries.map(\.start) == [1.0, 2.0, 4.0])
        #expect(preparation.context.rowIndexByID[first.id] == 2)
    }
}
