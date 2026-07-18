import CoreGraphics
import Testing
@testable import Taption

struct PlayheadVisualStateTests {
    @Test func normalPlayheadUsesFluorescentGreenAccent() {
        #expect(PlayheadVisualState.resolve(isSelected: false).accentName == "fluorescent_green")
    }

    @Test func selectedPlayheadKeepsFluorescentGreenAccent() {
        #expect(PlayheadVisualState.resolve(isSelected: true).accentName == "fluorescent_green")
    }

    @Test func movingPlayheadUsesFluorescentPurpleAccent() {
        #expect(PlayheadVisualState.moving.accentName == "fluorescent_purple")
    }

    @Test func subtitleWidgetWidthMeasurementCanRecoverDuringPlayback() {
        #expect(PlayheadSubtitleMeasurementPolicy.fallbackWidth == 240)
        #expect(PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(120, isPlaying: false))
        #expect(PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(120, isPlaying: true))
        #expect(!PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(0, isPlaying: false))
        #expect(!PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(-12, isPlaying: false))
        #expect(!PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(.nan, isPlaying: false))
    }

    @Test func subtitleWidgetTextLayoutKeepsSingleLineUnwrappedAndTwoLineWrapped() {
        #expect(PlayheadSubtitleTextLayoutPolicy.lineLimit(for: "Dense validation subtitle 36") == 1)
        #expect(PlayheadSubtitleTextLayoutPolicy.usesFixedHorizontalSize(for: "Dense validation subtitle 36"))
        #expect(PlayheadSubtitleTextLayoutPolicy.lineLimit(for: "Dense validation\nsubtitle 36") == 2)
        #expect(!PlayheadSubtitleTextLayoutPolicy.usesFixedHorizontalSize(for: "Dense validation\nsubtitle 36"))
    }

    @Test func subtitlePreviewUsesFluorescentYellowOnlyForActiveText() {
        #expect(PlayheadSubtitlePreviewColorPolicy.activeSubtitleForegroundHex == "#FFF200")
        #expect(PlayheadSubtitlePreviewColorPolicy.usesActiveSubtitleForeground(for: "Active subtitle"))
        #expect(!PlayheadSubtitlePreviewColorPolicy.usesActiveSubtitleForeground(for: ""))
    }

    @Test func playheadPlacementTransactionKeepsHandleLineAndGripUnifiedWhenIdle() {
        let diagnostics = PlayheadPlacementTransactionDiagnostics(
            lineX: 220,
            handleCenterX: 220,
            handleCenterY: 155,
            gripCenterX: 220,
            gripCenterY: 155,
            gripRestingCenterY: 155,
            handleTouchCenterY: 155,
            expectedRailMinY: 120,
            expectedRailMaxY: 210,
            dragIntent: "idle"
        )

        #expect(diagnostics.handleLineDesyncPx == 0)
        #expect(diagnostics.gripLineDesyncPx == 0)
        #expect(!diagnostics.handleYOutOfRail)
        #expect(!diagnostics.gripDetachedWhileIdle)
    }

    @Test func playheadPlacementTransactionDetectsFlyingHandleAndDetachedIdleGrip() {
        let diagnostics = PlayheadPlacementTransactionDiagnostics(
            lineX: 220,
            handleCenterX: 224,
            handleCenterY: 240,
            gripCenterX: 221,
            gripCenterY: 148,
            gripRestingCenterY: 155,
            handleTouchCenterY: 240,
            expectedRailMinY: 120,
            expectedRailMaxY: 210,
            dragIntent: "idle"
        )

        #expect(diagnostics.handleLineDesyncPx == 4)
        #expect(diagnostics.gripLineDesyncPx == 1)
        #expect(diagnostics.handleYOutOfRail)
        #expect(diagnostics.gripDetachedWhileIdle)
    }

    @Test func playheadDetachmentDiagnosticSuppressesLivePlaybackProjectionLead() {
        let diagnostics = PlayheadOverlayDetachmentDiagnostic(
            baseX: 683,
            visualX: 683,
            liveProjectionX: 1_114,
            viewportWidth: 1_366,
            currentFrame: 17,
            totalFrames: 5_400,
            sliceOffsetY: 0,
            isLivePlaybackProjection: true,
            isPlaying: true
        )

        #expect(!diagnostics.isAnomalous)
        #expect(diagnostics.automationFields["visual_delta_x"] == .double(0))
        #expect(diagnostics.automationFields["live_projection_delta_x"] == .double(431))
        #expect(diagnostics.automationFields["playhead_widget_position_source"] == .string("base_visible_playhead"))
        #expect(diagnostics.automationFields["live_projection_visual_position_suppressed"] == .bool(true))
    }

    @Test func playheadDetachmentDiagnosticStillFlagsIdleBaseLiveSeparation() {
        let diagnostics = PlayheadOverlayDetachmentDiagnostic(
            baseX: 683,
            visualX: 1_114,
            liveProjectionX: 1_114,
            viewportWidth: 1_366,
            currentFrame: 17,
            totalFrames: 5_400,
            sliceOffsetY: 0,
            isLivePlaybackProjection: false,
            isPlaying: false
        )

        #expect(diagnostics.isAnomalous)
    }

    @Test func playheadPlacementTransactionAllowsGripMovementDuringSliceVisualOffset() {
        let gripCenterY = PlayheadPlacementTransactionDiagnosticPolicy.redGripCenterY(
            gripRestingCenterY: 155,
            dragOffsetY: -12
        )
        let diagnostics = PlayheadPlacementTransactionDiagnostics(
            lineX: 220,
            handleCenterX: 220,
            handleCenterY: 155,
            gripCenterX: 220,
            gripCenterY: gripCenterY,
            gripRestingCenterY: 155,
            handleTouchCenterY: 155,
            expectedRailMinY: 120,
            expectedRailMaxY: 210,
            dragIntent: PlayheadPlacementTransactionDiagnosticPolicy.dragIntent(
                visualState: .normal,
                sliceOffsetY: -12
            )
        )

        #expect(gripCenterY == 143)
        #expect(diagnostics.dragIntent == "slice_visual_offset")
        #expect(!diagnostics.gripDetachedWhileIdle)
    }

    @Test func playheadPlacementTransactionAlsoMovesGripForDownwardSliceVisualOffset() {
        let gripCenterY = PlayheadPlacementTransactionDiagnosticPolicy.redGripCenterY(
            gripRestingCenterY: 155,
            dragOffsetY: 12
        )

        #expect(gripCenterY == 167)
    }

    @Test func playheadWidgetPlacementDiagnosticsCoalesceOnlyCleanPlaybackMovement() {
        #expect(
            !PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: false,
                layoutSignatureChanged: false,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: 2
            )
        )
        #expect(
            !PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: false,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: 1.0
            )
        )
        #expect(
            !PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: true,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: nil
            )
        )
        #expect(
            !PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: true,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: 1.0
            )
        )
        #expect(
            PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: false,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: 2.0
            )
        )
        #expect(
            PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: false,
                isPlaying: false,
                isFailure: false,
                elapsedSinceLastLog: 0.1
            )
        )
        #expect(
            PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: false,
                isPlaying: true,
                isFailure: true,
                elapsedSinceLastLog: 0.1
            )
        )
        #expect(
            PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
                signatureChanged: true,
                layoutSignatureChanged: true,
                isPlaying: true,
                isFailure: false,
                elapsedSinceLastLog: 2.0
            )
        )
    }

    @Test func timeFrameWidgetPlacementStaysLeftOfPlayheadWhenSpaceAllows() {
        // Owner 07-18: the time/frame badge hugs the LEFT side of the
        // playhead tail.
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: true,
            showSubtitle: false,
            playheadX: 220,
            viewportWidth: 640,
            measuredTimeWidth: 108,
            measuredSubtitleWidth: 80
        )

        #expect(
            placement.timeX
                == 220
                    - PlayheadUnifiedOverlayPlacementPolicy.playheadGap
                    - placement.timeWidth
        )
        #expect(placement.timeX + placement.timeWidth <= 220)
        #expect(placement.timeX + placement.timeWidth <= 640 - PlayheadUnifiedOverlayPlacementPolicy.sideInset)
    }

    @Test func timeFrameWidgetNeverFallsBackToTinyBootstrapWidth() {
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: true,
            showSubtitle: false,
            playheadX: 220,
            viewportWidth: 640,
            measuredTimeWidth: 0,
            measuredSubtitleWidth: 0
        )

        #expect(placement.timeWidth == PlayheadUnifiedOverlayPlacementPolicy.minimumTimeWidgetWidth)
        #expect(placement.timeWidth == 108)
        #expect(
            !PlayheadUnifiedOverlayPlacementPolicy.hasMinimumWidthViolation(
                appliedWidth: placement.timeWidth,
                requiredMinimumWidth: PlayheadUnifiedOverlayPlacementPolicy.minimumTimeWidgetWidth,
                viewportWidth: 640
            )
        )
    }

    @Test func subtitlePreviewWidgetNeverFallsBackToTinyBootstrapWidth() {
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: false,
            showSubtitle: true,
            playheadX: 220,
            viewportWidth: 640,
            measuredTimeWidth: 0,
            measuredSubtitleWidth: 0
        )

        #expect(placement.subtitleWidth == PlayheadUnifiedOverlayPlacementPolicy.minimumSubtitleWidgetWidth)
        #expect(placement.subtitleWidth == PlayheadSubtitleMeasurementPolicy.fallbackWidth)
        #expect(
            !PlayheadUnifiedOverlayPlacementPolicy.hasMinimumWidthViolation(
                appliedWidth: placement.subtitleWidth,
                requiredMinimumWidth: PlayheadUnifiedOverlayPlacementPolicy.minimumSubtitleWidgetWidth,
                viewportWidth: 640
            )
        )
    }

    @Test func widgetPlacementDiagnosticsWaitForMeasuredWidthExpansion() {
        #expect(
            PlayheadUnifiedOverlayPlacementPolicy.hasPendingMeasuredWidthExpansion(
                appliedWidth: 108,
                measuredWidth: 116.5,
                viewportWidth: 1366
            )
        )
        #expect(
            PlayheadUnifiedOverlayPlacementPolicy.hasPendingMeasuredWidthExpansion(
                appliedWidth: 240,
                measuredWidth: 260,
                viewportWidth: 1366
            )
        )
        #expect(
            !PlayheadUnifiedOverlayPlacementPolicy.hasPendingMeasuredWidthExpansion(
                appliedWidth: 116.5,
                measuredWidth: 116.5,
                viewportWidth: 1366
            )
        )
    }

    @Test func timeFrameWidgetPlacementClampsInvalidWideMeasurementInsideViewport() {
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: true,
            showSubtitle: false,
            playheadX: 300,
            viewportWidth: 320,
            measuredTimeWidth: 900,
            measuredSubtitleWidth: 80
        )

        #expect(placement.timeX == PlayheadUnifiedOverlayPlacementPolicy.sideInset)
        #expect(placement.timeWidth == 312)
        #expect(placement.timeX + placement.timeWidth <= 320 - PlayheadUnifiedOverlayPlacementPolicy.sideInset)
    }

    @Test func pairedPlayheadWidgetsStayInsideNarrowViewport() {
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: true,
            showSubtitle: true,
            playheadX: 78,
            viewportWidth: 120,
            measuredTimeWidth: 88,
            measuredSubtitleWidth: 160
        )

        #expect(placement.timeX >= PlayheadUnifiedOverlayPlacementPolicy.sideInset)
        #expect(placement.subtitleX >= PlayheadUnifiedOverlayPlacementPolicy.sideInset)
        #expect(placement.timeX + placement.timeWidth <= 120 - PlayheadUnifiedOverlayPlacementPolicy.sideInset)
        #expect(placement.subtitleX + placement.subtitleWidth <= 120 - PlayheadUnifiedOverlayPlacementPolicy.sideInset)
    }

    @Test func subtitleTrackPlayheadRestsAboveDiamondVisual() {
        #expect(PlayheadVisualState.subtitleTrackRestingY == 8.0)
        #expect(abs(PlayheadVisualState.playheadHandleWidth - 11.2) < 0.0001)
        #expect(PlayheadVisualState.waveformHandleVisibleWidthScale == 0.90)
        #expect(PlayheadVisualState.waveformHandleVisibleHeightScale == 0.81)
        #expect(PlayheadVisualState.waveformSliceGripCenterYOffset == 0.0)
        #expect(PlayheadVisualState.subtitleTrackHandleVisibleHeight == 15.0)
        #expect(PlayheadVisualState.clearsSubtitleDiamondVisual)
    }

    @Test func subtitleTrackSplitHandleTouchTargetCoversWholeRectHandle() {
        #expect(PlayheadVisualState.subtitleTrackHandleTopY(restingY: 8, dragOffsetY: 0) == 0)
        #expect(PlayheadVisualState.subtitleTrackHandleCenterY(restingY: 8, dragOffsetY: 0) == 7.5)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 0) == 22)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 24) == 46)
    }

    @Test func subtitleTrackSliceKnobCanResolveSegmentEntryAndBodyCenter() {
        #expect(PlayheadVisualState.subtitleTrackSliceKnobCenterY(segmentTopY: 86) == 93)
        #expect(
            PlayheadVisualState.subtitleTrackSliceKnobCenterY(
                segmentTopY: 86,
                segmentBlockHeight: 70
            ) == 121
        )
    }

    @Test func subtitleTrackSliceKnobTracksExternalDragOffsetWithoutMovingPlayheadX() {
        #expect(
            PlayheadVisualState.subtitleTrackSliceKnobCenterY(
                gripRestingCenterY: 52,
                segmentKnobCenterY: 93,
                dragOffsetY: -8
            ) == 44
        )
        #expect(
            PlayheadVisualState.subtitleTrackSliceKnobCenterY(
                gripRestingCenterY: 52,
                segmentKnobCenterY: 93,
                dragOffsetY: 24
            ) == 76
        )
        #expect(
            PlayheadVisualState.subtitleTrackSliceKnobCenterY(
                gripRestingCenterY: 52,
                segmentKnobCenterY: 93,
                dragOffsetY: 80
            ) == 93
        )
    }

    @Test func subtitleTrackSegmentTailUsesHalfStrengthInsideSubtitleBody() {
        #expect(PlayheadVisualState.playheadLineOpacity == 0.72)
        #expect(PlayheadVisualState.subtitleTrackSegmentTailDimOpacityScale == 0.5)
        #expect(PlayheadVisualState.subtitleTrackSegmentTailOpacity == 0.36)
    }

    @Test func waveformTailUsesTheSameDimmedOpacityWhileTheGapKnobStaysIndependent() {
        #expect(PlayheadVisualState.subtitleTrackSegmentTailOpacity == 0.36)
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailOpacity
                < CGFloat(PlayheadVisualState.playheadLineOpacity)
        )
    }

    @Test func subtitleTrackSegmentTailLocalXOnlyExistsWhenPlayheadOverlapsSegment() {
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailLocalX(
                playheadContentX: 180,
                segmentStartX: 140,
                segmentWidth: 80
            ) == 40
        )
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailLocalX(
                playheadContentX: 100,
                segmentStartX: 140,
                segmentWidth: 80
            ) == nil
        )
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailLocalX(
                playheadContentX: 260,
                segmentStartX: 140,
                segmentWidth: 80
            ) == nil
        )
    }

    @Test func subtitleTrackSegmentTailGlobalXMatchesVisibleTailPath() {
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
                playheadContentX: 180,
                segmentStartX: 140,
                segmentWidth: 80
            ) == 180
        )
        #expect(
            PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
                playheadContentX: 100,
                segmentStartX: 140,
                segmentWidth: 80
            ) == nil
        )
    }

    @Test func subtitleTrackTailOverlayPrimitiveOnlyExistsInsideSegment() throws {
        let segmentID = UUID()
        let primitive = try #require(
            SubtitleTrackPlayheadTailOverlayPolicy.primitive(
                id: segmentID,
                playheadContentX: 180,
                segmentStartX: 140,
                segmentWidth: 80,
                segmentTopY: 24,
                segmentHeight: 42
            )
        )

        #expect(primitive.id == segmentID)
        #expect(primitive.x == 180)
        #expect(primitive.topY == 24)
        #expect(primitive.height == 42)
        #expect(primitive.lineWidth == 1)
        #expect(
            SubtitleTrackPlayheadTailOverlayPolicy.primitive(
                id: segmentID,
                playheadContentX: 100,
                segmentStartX: 140,
                segmentWidth: 80,
                segmentTopY: 24,
                segmentHeight: 42
            ) == nil
        )
    }

    @Test func subtitleTrackTailOverlayRectAlignsToPixelGrid() throws {
        let primitive = try #require(
            SubtitleTrackPlayheadTailOverlayPolicy.primitive(
                id: UUID(),
                playheadContentX: 180.37,
                segmentStartX: 140,
                segmentWidth: 80,
                segmentTopY: 24.22,
                segmentHeight: 41.64
            )
        )

        let rect = SubtitleTrackPlayheadTailOverlayPolicy.pixelAlignedRect(
            for: primitive,
            displayScale: 2
        )

        #expect((rect.minX * 2).rounded() == rect.minX * 2)
        #expect((rect.minY * 2).rounded() == rect.minY * 2)
        #expect((rect.maxY * 2).rounded() == rect.maxY * 2)
        #expect(rect.width == 1)
    }

    @Test func playheadSnappedDiamondUsesTipTouchInsteadOfCenterline() {
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                boundaryX: 120,
                edge: .start,
                isSnappedToPlayhead: true
            ) == 127
        )
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                boundaryX: 120,
                edge: .end,
                isSnappedToPlayhead: true
            ) == 113
        )
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                boundaryX: 120,
                edge: .start,
                isSnappedToPlayhead: false
            ) == 120
        )
    }

    @Test func playheadSnappedArrowCentersOnTailWithoutInsetGap() {
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                boundaryX: 220,
                edge: .start,
                inset: 6,
                arrowWidth: 18,
                stackShift: 0,
                isSnappedToPlayhead: true
            ) == 227
        )
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                boundaryX: 220,
                edge: .end,
                inset: 6,
                arrowWidth: 18,
                stackShift: 0,
                isSnappedToPlayhead: true
            ) == 213
        )
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                boundaryX: 220,
                edge: .start,
                inset: 6,
                arrowWidth: 18,
                stackShift: 0,
                isSnappedToPlayhead: false
            ) == 235
        )
    }

    @Test func playheadSnappedArrowCentersOnTailIgnoringStackShift() {
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                boundaryX: 220,
                edge: .start,
                inset: 6,
                arrowWidth: 28,
                stackShift: 8,
                isSnappedToPlayhead: true
            ) == 232
        )
        #expect(
            SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                boundaryX: 220,
                edge: .end,
                inset: 6,
                arrowWidth: 28,
                stackShift: 8,
                isSnappedToPlayhead: true
            ) == 208
        )
    }

    @Test func playheadBridgeStopsInsideSubtitleTrackBeforeGlobalCanvasAndTrackpad() throws {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: CGRect(x: 0, y: 230, width: 800, height: 300),
            editorInterfaceSettings: settings
        )
        let layout = try #require(
            TimelinePlayheadBridgeLayout.resolve(
                waveformFrame: CGRect(x: 0, y: 100, width: 800, height: 110),
                subtitleSegmentsFrame: CGRect(x: 0, y: 230, width: 800, height: 300),
                trackGeometry: trackGeometry
            )
        )

        #expect(layout.topY == 209)
        #expect(layout.bottomY == 233)
        #expect(layout.bottomY < 303)
    }

    @Test func subtitleTrackGeometrySharesSegmentPlacementInputsAcrossPlayheadOwners() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let subtitleSegmentsFrame = CGRect(x: 0, y: 230, width: 900, height: 140)

        let geometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )
        let expectedMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsFrame.height,
            trackHeightOverride: geometry.segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: false
        )

        #expect(geometry.segmentBlockHeight == EditorTextScaleMetrics.timelineSegmentBlockHeight(for: settings))
        #expect(geometry.trackHeight == expectedMetrics.trackHeight)
        #expect(geometry.trackpadHeight == expectedMetrics.trackpadHeight)
        #expect(geometry.segmentTopY == subtitleSegmentsFrame.minY + expectedMetrics.trackHeight / 2 - geometry.segmentBlockHeight / 2)
        #expect(
            abs(
                geometry.segmentKnobCenterY
                    - (geometry.segmentTopY + geometry.segmentBlockHeight / 2)
            ) < 0.0001
        )
    }

    @Test func subtitleTrackGeometryKeepsTopPlaybackPlacementAlignedWithSliceAndBridgeLayouts() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .topOfTouchpad
        let subtitleSegmentsFrame = CGRect(x: 0, y: 230, width: 900, height: 140)

        let geometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )
        let expectedMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsFrame.height,
            trackHeightOverride: geometry.segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: true
        )

        #expect(geometry.segmentBlockHeight == EditorTextScaleMetrics.timelineSegmentBlockHeight(for: settings))
        #expect(geometry.trackHeight == expectedMetrics.trackHeight)
        #expect(geometry.trackpadHeight == expectedMetrics.trackpadHeight)
        #expect(geometry.segmentTopY == subtitleSegmentsFrame.minY + expectedMetrics.trackHeight / 2 - geometry.segmentBlockHeight / 2)
        #expect(
            abs(
                geometry.segmentKnobCenterY
                    - (geometry.segmentTopY + geometry.segmentBlockHeight / 2)
            ) < 0.0001
        )
    }

    @Test func waveformSliceGripRestsInsideOvalHandle() {
        let centerY = TimelineWaveformPlayheadMetrics.resolvedWaveformHandleCenterY(
            waveformWidgetHeight: 110,
            lineEndY: nil
        )
        let gripY = TimelineWaveformPlayheadMetrics.resolvedSliceGripCenterY(
            waveformWidgetHeight: 110,
            lineEndY: nil
        )

        #expect(gripY == centerY)
    }

    @Test func compactWaveformScaleHalvesRulerAndKeepsHandleInsideWaveformArea() {
        #expect(TimelineWaveformPlayheadMetrics.scaledRulerHeight(verticalScale: 0.5) == 23)
        #expect(TimelineWaveformPlayheadMetrics.waveformAreaTopY(verticalScale: 0.5) == 24)

        let handleCenterY = TimelineWaveformPlayheadMetrics.resolvedWaveformHandleCenterY(
            waveformWidgetHeight: 48,
            lineEndY: nil,
            verticalScale: 0.5
        )

        #expect(handleCenterY > TimelineWaveformPlayheadMetrics.waveformAreaTopY(verticalScale: 0.5))
        #expect(handleCenterY < 48)
    }

    @Test func interactiveSliceLayoutUsesSameWaveformAndSegmentCentersAsSharedResolver() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let waveformWidgetFrame = CGRect(x: 0, y: 100, width: 900, height: 110)
        let subtitleSegmentsFrame = CGRect(x: 0, y: 230, width: 900, height: 140)
        let geometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )

        let layout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformWidgetFrame,
            subtitleSegmentsWidgetFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )

        let expectedHandleCenterY = (waveformWidgetFrame.maxY + geometry.segmentTopY) / 2
        #expect(layout.ovalHandleCenterY == expectedHandleCenterY)
        #expect(layout.gripRestingCenterY == layout.ovalHandleCenterY)
        #expect(layout.handleRailMinY == min(waveformWidgetFrame.maxY, geometry.segmentTopY))
        #expect(layout.handleRailMaxY == max(waveformWidgetFrame.maxY, geometry.segmentTopY))
        #expect(layout.handleRailMinY <= layout.ovalHandleCenterY)
        #expect(layout.ovalHandleCenterY <= layout.handleRailMaxY)
        #expect(
            layout.clipTopY == waveformWidgetFrame.minY + TimelineWaveformPlayheadMetrics.waveformAreaTopY()
        )
        #expect(layout.clipBottomY == waveformWidgetFrame.maxY)
        #expect(layout.segmentTopY == geometry.segmentTopY)
        #expect(layout.segmentKnobCenterY == geometry.segmentKnobCenterY)
        #expect(layout.segmentBlockHeight == geometry.segmentBlockHeight)
        #expect(layout.subtitleBottomY == geometry.segmentTopY + geometry.segmentBlockHeight)
        #expect(layout.ovalHandleTouchHeight >= CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize))
    }

    @Test func interactiveSliceLayoutKeepsTrackHeightAwarePlacementWhenPlaybackWidgetMovesToTop() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .topOfTouchpad
        let subtitleSegmentsFrame = CGRect(x: 0, y: 230, width: 900, height: 140)
        let geometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )

        let layout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: CGRect(x: 0, y: 100, width: 900, height: 110),
            subtitleSegmentsWidgetFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )

        #expect(layout.segmentTopY == geometry.segmentTopY)
        #expect(layout.segmentKnobCenterY == geometry.segmentKnobCenterY)
        #expect(layout.gripRestingCenterY == layout.ovalHandleCenterY)
    }

    @Test func interactiveSliceLayoutKeepsHandleBetweenClipAndSubtitleForEitherEditTarget() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let waveformWidgetFrame = CGRect(x: 0, y: 100, width: 900, height: 110)
        let subtitleSegmentsFrame = CGRect(x: 0, y: 230, width: 900, height: 140)
        let geometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings
        )

        let layout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformWidgetFrame,
            subtitleSegmentsWidgetFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings,
            editTarget: .subtitle
        )

        let clipLayout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformWidgetFrame,
            subtitleSegmentsWidgetFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: settings,
            editTarget: .clip
        )
        let expectedRestingY = (waveformWidgetFrame.maxY + geometry.segmentTopY) / 2
        #expect(layout.ovalHandleCenterY == expectedRestingY)
        #expect(layout.gripRestingCenterY == expectedRestingY)
        #expect(clipLayout.ovalHandleCenterY == expectedRestingY)
        #expect(clipLayout.gripRestingCenterY == expectedRestingY)
        #expect(layout.ovalHandleCenterY < subtitleSegmentsFrame.minY)
        #expect(layout.handleRailMinY == min(waveformWidgetFrame.maxY, geometry.segmentTopY))
        #expect(layout.handleRailMaxY == max(waveformWidgetFrame.maxY, geometry.segmentTopY))
        #expect(layout.handleRailMinY <= layout.ovalHandleCenterY)
        #expect(layout.ovalHandleCenterY <= layout.handleRailMaxY)
        #expect(clipLayout.handleRailMinY == layout.handleRailMinY)
        #expect(clipLayout.handleRailMaxY == layout.handleRailMaxY)
        #expect(layout.ovalHandleTouchHeight >= CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize))
        #expect(layout.segmentTopY == geometry.segmentTopY)
        #expect(layout.segmentKnobCenterY == geometry.segmentKnobCenterY)
    }

    @Test func badgePlacementSticksToRightSideOfPlayheadWhenItFits() {
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: 120,
            badgeWidth: 112,
            viewportWidth: 600
        )

        #expect(placement.side == .right)
        #expect(placement.originX == 120)
        #expect(placement.badgeWidth == 112)
    }

    @Test func badgePlacementFlipsLeftBeforeEscapingViewport() {
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: 560,
            badgeWidth: 112,
            viewportWidth: 600
        )

        #expect(placement.side == .left)
        #expect(placement.originX == 448)
    }

    @Test func badgePlacementCompensatesForContentOffsetWhenRenderedInsideTimelineContent() {
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: 220,
            badgeWidth: 112,
            viewportWidth: 600
        )
        let contentOffsetX = CGFloat(-240)

        #expect(placement.contentOriginX(contentOffsetX: contentOffsetX) == 460)
        #expect(placement.contentOriginX(contentOffsetX: contentOffsetX) + contentOffsetX == 220)
    }

    // Legacy-path badge placement (kill-switch only): fixed-center playhead is
    // the product default since 2026-07-07, so off-center playhead screen
    // positions only occur with `usesFixedCenterPlayhead: false`.
    @Test func badgePlacementUsesViewportPlayheadXWhenZoomed() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -503.5),
            usesFixedCenterPlayhead: false
        )
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: layout.playheadScreenX,
            badgeWidth: 112,
            viewportWidth: layout.viewportWidth
        )

        #expect(layout.playheadScreenX == 496.5)
        #expect(placement.side == .right)
        #expect(placement.originX == layout.playheadScreenX)
        #expect(placement.originX + placement.badgeWidth <= layout.viewportWidth - TimelinePlayheadBadgePlacement.sideInset)
    }

    @Test func badgePlacementFlipsInViewportCoordinatesWhenZoomedNearRightEdge() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 375,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -503.5),
            usesFixedCenterPlayhead: false
        )
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: layout.playheadScreenX,
            badgeWidth: 112,
            viewportWidth: layout.viewportWidth
        )

        #expect(layout.playheadScreenX == 964.0)
        #expect(placement.side == .left)
        #expect(placement.originX == 852.0)
        #expect(placement.originX >= TimelinePlayheadBadgePlacement.sideInset)
        #expect(placement.originX + placement.badgeWidth <= layout.viewportWidth - TimelinePlayheadBadgePlacement.sideInset)
    }

    @Test func badgePlacementShrinksToStayInsideNarrowViewport() {
        let placement = TimelinePlayheadBadgePlacement.resolve(
            playheadScreenX: 40,
            badgeWidth: 112,
            viewportWidth: 80
        )

        #expect(placement.badgeWidth == 72)
        #expect(placement.originX == 4)
    }

    @Test func collapsedSubtitlePopupSticksRightOfPlayheadWithHandleMargin() {
        let placement = TimelineCollapsedSubtitlePopupPlacement.resolve(
            playheadScreenX: 120,
            popupWidth: 220,
            viewportWidth: 600,
            playheadHandleMargin: 44
        )

        #expect(placement.side == .right)
        #expect(placement.originX == 164)
        #expect(placement.popupWidth == 220)
    }

    @Test func collapsedSubtitlePopupFlipsLeftBeforeEscapingViewport() {
        let placement = TimelineCollapsedSubtitlePopupPlacement.resolve(
            playheadScreenX: 560,
            popupWidth: 220,
            viewportWidth: 600,
            playheadHandleMargin: 44
        )

        #expect(placement.side == .left)
        #expect(placement.originX == 296)
        #expect(placement.originX >= TimelineCollapsedSubtitlePopupPlacement.sideInset)
        #expect(placement.originX + placement.popupWidth <= 600 - TimelineCollapsedSubtitlePopupPlacement.sideInset)
    }

    @Test func collapsedSubtitlePopupShrinksToStayInsideNarrowViewport() {
        let placement = TimelineCollapsedSubtitlePopupPlacement.resolve(
            playheadScreenX: 42,
            popupWidth: 220,
            viewportWidth: 96,
            playheadHandleMargin: 44
        )

        #expect(placement.popupWidth == 84)
        #expect(placement.originX == 6)
    }

    @Test func playheadDetachmentDiagnosticIgnoresSmallLiveFrameDelta() {
        let diagnostic = PlayheadOverlayDetachmentDiagnostic(
            baseX: 240,
            visualX: 255,
            liveProjectionX: 255,
            viewportWidth: 800,
            currentFrame: 30,
            totalFrames: 1_800,
            sliceOffsetY: 0,
            isLivePlaybackProjection: false,
            isPlaying: false
        )

        #expect(diagnostic.isAnomalous == false)
    }

    @Test func playheadDetachmentDiagnosticFlagsSeparatedOverlayCoordinates() {
        let diagnostic = PlayheadOverlayDetachmentDiagnostic(
            baseX: 120,
            visualX: 260,
            liveProjectionX: 260,
            viewportWidth: 800,
            currentFrame: 360,
            totalFrames: 1_800,
            sliceOffsetY: -12,
            isLivePlaybackProjection: false,
            isPlaying: false
        )

        #expect(diagnostic.isAnomalous == true)
        #expect(diagnostic.automationFields["current_frame"] == .int(360))
        #expect(diagnostic.automationFields["slice_visual_offset_y"] == .double(-12))
    }
}
