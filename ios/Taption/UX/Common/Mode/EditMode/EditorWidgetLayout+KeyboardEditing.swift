import CoreGraphics

extension EditorWidgetLayoutBuilder {
    nonisolated static func keyboardFocusedSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        let editBarHeight: CGFloat = 54
        let waveformHeight = min(max(102, size.height * 0.16), 136)
        let segmentsY = waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        let segmentsHeight = max(1, size.height - editBarHeight - segmentsY)

        return [
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: 0, width: size.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: size.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .keyboardEditBar,
                frame: CGRect(x: 0, y: size.height - editBarHeight, width: size.width, height: editBarHeight)
            )
        ]
    }

    nonisolated static func keyboardEditingFrames(
        containerHeight: CGFloat,
        keyboardHeight: CGFloat,
        topReservedHeight: CGFloat,
        liftedSegmentsFrame: CGRect,
        subtitleEditorFrame: CGRect,
        videoPlayerFrame: CGRect,
        waveformFrame: CGRect,
        bottomMenuFrame: CGRect,
        usesLandscapeEditingDensity: Bool = false
    ) -> [EditorWidgetKind: CGRect] {
        if containerHeight > bottomMenuFrame.width,
           keyboardHeight > EditorKeyboardLayoutPolicy.presentedSoftwareKeyboardMinimumHeight {
            let visibleBottom = max(topReservedHeight + 1, containerHeight - keyboardHeight)
            let availableHeight = max(1, visibleBottom - topReservedHeight)
            let bottomHeight = min(bottomMenuFrame.height, max(36, availableHeight * 0.06))
            let waveformHeight = waveformFrame.height
            let minimumSegmentsHeight: CGFloat = 1
            let maximumTopHeight = max(
                1,
                visibleBottom
                    - topReservedHeight
                    - bottomHeight
                    - waveformHeight
                    - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
                    - minimumSegmentsHeight
            )
            // Portrait keyboard presentation must not resize the upper editor
            // or video surface while there is room to preserve it. Recomputing
            // this height from the keyboard-visible viewport made the upper
            // surface grow/shrink during the keyboard animation; the subtitle
            // list then temporarily rendered an empty editing row even though
            // the selected segment and its text were still present.
            //
            // Keep the keyboard-free portrait frame as the canonical frame and
            // consume space from the subtitle-segment panel first. Only an
            // unusually tall keyboard that leaves no segment row at all may
            // compress the upper surface.
            let canonicalTopHeight = min(
                subtitleEditorFrame.height,
                videoPlayerFrame.height
            )
            let topHeight = min(max(1, canonicalTopHeight), maximumTopHeight)
            let segmentsY = topReservedHeight + topHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
            let segmentsHeight = max(1, visibleBottom - bottomHeight - segmentsY)
            return [
                .subtitleEditor: CGRect(
                    x: subtitleEditorFrame.minX,
                    y: topReservedHeight,
                    width: subtitleEditorFrame.width,
                    height: topHeight
                ),
                .videoPlayer: CGRect(
                    x: videoPlayerFrame.minX,
                    y: topReservedHeight,
                    width: videoPlayerFrame.width,
                    height: topHeight
                ),
                .waveform: CGRect(
                    x: waveformFrame.minX,
                    y: topReservedHeight + topHeight,
                    width: waveformFrame.width,
                    height: waveformHeight
                ),
                .subtitleSegments: CGRect(
                    x: liftedSegmentsFrame.minX,
                    y: segmentsY,
                    width: liftedSegmentsFrame.width,
                    height: segmentsHeight
                ),
                .bottomMenu: CGRect(
                    x: bottomMenuFrame.minX,
                    y: visibleBottom - bottomHeight,
                    width: bottomMenuFrame.width,
                    height: bottomHeight
                )
            ]
        }

        let availableTopHeight = max(
            2,
            liftedSegmentsFrame.minY
                - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
                - topReservedHeight
        )
        let waveformHeight = waveformFrame.height
            * (usesLandscapeEditingDensity ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingWaveformHeightScale : 1)
        let minimumTopPanelHeight: CGFloat = usesLandscapeEditingDensity ? 44 : 1
        let visibleBottom = max(topReservedHeight + 1, containerHeight - max(0, keyboardHeight))
        let bottomHeight = usesLandscapeEditingDensity
            ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingBottomMenuHeight
            : min(bottomMenuFrame.height, max(36, visibleBottom - topReservedHeight))
        let unclampedTopPanelHeight = max(minimumTopPanelHeight, availableTopHeight - waveformHeight)
        // External-keyboard editing (keyboardHeight <= 80) drives the top
        // player/subtitle-editor height from the resize anchor; without an upper
        // bound a large player resize (segments anchor past the visible bottom)
        // grows the top panel + waveform down over the transport (bottomMenu)
        // controls. Bound the top panel so waveform.maxY stays at or above the
        // transport top, reserving only waveform + spacing (segments still floor
        // to their existing minimum, so the normal compressed-segments layout is
        // unchanged and this is a no-op unless the resize would actually overlap).
        // Landscape density keeps its existing behavior (its video explicitly
        // extends to the transport top, so no overlap and no clamp).
        let topPanelHeight: CGFloat
        if usesLandscapeEditingDensity {
            topPanelHeight = unclampedTopPanelHeight
        } else {
            let maximumTopPanelHeight = max(
                minimumTopPanelHeight,
                visibleBottom
                    - topReservedHeight
                    - bottomHeight
                    - waveformHeight
                    - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
            )
            topPanelHeight = min(unclampedTopPanelHeight, maximumTopPanelHeight)
        }
        let topPanelY = topReservedHeight
        let waveformY = topPanelY + topPanelHeight
        let bottomMenuY = max(topReservedHeight, visibleBottom - bottomHeight)
        let subtitleSegmentsY = min(
            liftedSegmentsFrame.minY,
            max(topReservedHeight, bottomMenuY - 1)
        )
        let subtitleSegmentsBaseHeight = max(
            1,
            min(liftedSegmentsFrame.height, bottomMenuY - subtitleSegmentsY)
        )
        let subtitleSegmentsHeight = max(
            1,
            subtitleSegmentsBaseHeight
                * (usesLandscapeEditingDensity ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale : 1)
        )
        let landscapeControlColumnWidth = usesLandscapeEditingDensity
            ? TimelineTrackpadSurfaceLayout.controlColumnWidth
            : 0
        let landscapeTimelineEndpointX = usesLandscapeEditingDensity
            ? min(
                waveformFrame.maxX,
                max(waveformFrame.minX + 1, videoPlayerFrame.minX - landscapeControlColumnWidth)
            )
            : waveformFrame.maxX
        let landscapeControlColumnMinX = usesLandscapeEditingDensity
            ? landscapeTimelineEndpointX
            : waveformFrame.maxX
        let landscapeVideoMinX = usesLandscapeEditingDensity
            ? max(videoPlayerFrame.minX, landscapeControlColumnMinX + landscapeControlColumnWidth)
            : videoPlayerFrame.minX
        let landscapeSurfaceEndpointX = usesLandscapeEditingDensity
            ? landscapeTimelineEndpointX
            : waveformFrame.maxX
        let waveformWidth = usesLandscapeEditingDensity
            ? max(1, landscapeSurfaceEndpointX - waveformFrame.minX)
            : waveformFrame.width
        let subtitleSegmentsEndpointX = usesLandscapeEditingDensity
            ? min(
                liftedSegmentsFrame.maxX,
                max(liftedSegmentsFrame.minX + 1, landscapeControlColumnMinX + landscapeControlColumnWidth)
            )
            : liftedSegmentsFrame.maxX
        let subtitleSegmentsWidth = usesLandscapeEditingDensity
            ? max(1, subtitleSegmentsEndpointX - liftedSegmentsFrame.minX)
            : liftedSegmentsFrame.width
        let videoHeight = usesLandscapeEditingDensity
            ? max(topPanelHeight, bottomMenuY - topPanelY)
            : topPanelHeight
        let videoWidth = usesLandscapeEditingDensity
            ? max(1, videoPlayerFrame.maxX - landscapeVideoMinX)
            : videoPlayerFrame.width
        let subtitleEditorEndpointX = usesLandscapeEditingDensity
            ? min(
                subtitleEditorFrame.maxX,
                max(subtitleEditorFrame.minX + 1, landscapeControlColumnMinX)
            )
            : subtitleEditorFrame.maxX
        let subtitleEditorWidth = max(1, subtitleEditorEndpointX - subtitleEditorFrame.minX)

        return [
            .subtitleEditor: CGRect(
                x: subtitleEditorFrame.minX,
                y: topPanelY,
                width: subtitleEditorWidth,
                height: topPanelHeight
            ),
            .videoPlayer: CGRect(
                x: landscapeVideoMinX,
                y: topPanelY,
                width: videoWidth,
                height: videoHeight
            ),
            .waveform: CGRect(
                x: waveformFrame.minX,
                y: waveformY,
                width: waveformWidth,
                height: waveformHeight
            ),
            .subtitleSegments: CGRect(
                x: liftedSegmentsFrame.minX,
                y: subtitleSegmentsY,
                width: subtitleSegmentsWidth,
                height: subtitleSegmentsHeight
            ),
            .bottomMenu: CGRect(
                x: bottomMenuFrame.minX,
                y: bottomMenuY,
                width: bottomMenuFrame.width,
                height: bottomHeight
            )
        ]
    }
}
