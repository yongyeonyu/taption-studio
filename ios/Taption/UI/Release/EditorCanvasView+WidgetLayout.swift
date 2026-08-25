import SwiftUI

extension EditorCanvasView {
    func widgetFrame(
        for kind: EditorWidgetKind,
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        specs.first { spec in
            spec.kind == kind
        }.map { spec in
            spec.frame.offsetBy(dx: 0, dy: topReservedHeight)
        }
    }

    func keyboardLiftedWidgetSpecs(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> [EditorWidgetSpec] {
        let liftedSegmentsFrame = subtitleSegmentsWidgetFrame(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight
        )
        let liftedEditorFrame = subtitleEditorWidgetFrame(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            liftedSegmentsFrame: liftedSegmentsFrame
        )
        let keyboardEditingFrames = keyboardEditingWidgetFrames(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            liftedSegmentsFrame: liftedSegmentsFrame,
            liftedEditorFrame: liftedEditorFrame
        )

        return specs.map { spec in
            if let frame = keyboardEditingFrames[spec.kind] {
                let liftedHostFrame = frame.offsetBy(dx: 0, dy: -topReservedHeight)
                return EditorWidgetSpec(
                    kind: spec.kind,
                    frame: liftedHostFrame,
                    opacity: spec.opacity,
                    allowsHitTesting: spec.allowsHitTesting,
                    accessibilityHidden: spec.accessibilityHidden
                )
            } else {
                return spec
            }
        }
    }

    func keyboardEditingWidgetFrames(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        liftedSegmentsFrame: CGRect?,
        liftedEditorFrame: CGRect?
    ) -> [EditorWidgetKind: CGRect] {
        var frames: [EditorWidgetKind: CGRect] = [:]
        if let liftedSegmentsFrame {
            frames[.subtitleSegments] = liftedSegmentsFrame
        }
        if let liftedEditorFrame {
            frames[.subtitleEditor] = liftedEditorFrame
        }

        guard layoutKeyboardHeight > 80,
              editingTimelineSubtitleID != nil,
              let liftedSegmentsFrame,
              let subtitleEditorFrame = widgetFrame(
                for: .subtitleEditor,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let videoPlayerFrame = widgetFrame(
                for: .videoPlayer,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let waveformFrame = widgetFrame(
                for: .waveform,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let bottomMenuFrame = widgetFrame(
                for: .bottomMenu,
                from: specs,
                topReservedHeight: topReservedHeight
              ) else {
            return frames
        }

        let usesLandscapeEditingDensity = usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        )
        frames.merge(
            EditorWidgetLayoutBuilder.keyboardEditingFrames(
                containerHeight: containerHeight,
                keyboardHeight: layoutKeyboardHeight,
                topReservedHeight: topReservedHeight,
                liftedSegmentsFrame: liftedSegmentsFrame,
                subtitleEditorFrame: subtitleEditorFrame,
                videoPlayerFrame: videoPlayerFrame,
                waveformFrame: waveformFrame,
                bottomMenuFrame: bottomMenuFrame,
                usesLandscapeEditingDensity: usesLandscapeEditingDensity
            )
        ) { _, new in new }

        return frames
    }

    func usesLandscapeKeyboardEditingDensity(
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> Bool {
        layoutKeyboardHeight > 80
            && editingTimelineSubtitleID != nil
            && (bottomMenuFrame?.width ?? 0) > containerHeight
    }

    func waveformVerticalScale(
        waveformFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> CGFloat {
        usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        ) && (waveformFrame?.width ?? 0) > containerHeight
            ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingWaveformHeightScale
            : 1
    }

    func waveformWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .waveform, from: specs, topReservedHeight: topReservedHeight)
    }

    func bottomMenuWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .bottomMenu, from: specs, topReservedHeight: topReservedHeight)
    }

    func transportLiftAdjustment(
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> CGFloat {
        guard !clipReorderModePresentation.isActive else { return 0 }
        if usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        ) {
            return 0
        }
        guard effectiveEditorInterfaceSettings.playbackWidgetPosition.usesTopPlaybackLane else {
            return 0
        }
        return prospectiveTopTransportLiftAdjustment(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        )
    }

    /// The lift the transport WOULD take in the top lane, independent of which
    /// lane is currently selected.
    ///
    /// The reposition guide (owner 07-29: "이동할 부분에 미리 1픽셀 점선을 표시")
    /// has to draw the destination lane while the widget still sits in the other
    /// one, and `transportLiftAdjustment` deliberately reports 0 for the bottom
    /// lane — `PhoneBottomMenuBarView` infers `usesTopPlaybackLane` from exactly
    /// that zero, so it must keep returning it.
    func prospectiveTopTransportLiftAdjustment(
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> CGFloat {
        guard !clipReorderModePresentation.isActive else { return 0 }
        if usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        ) {
            return 0
        }
        guard let subtitleSegmentsFrame else { return 0 }
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: effectiveEditorInterfaceSettings
        )
        return trackGeometry.trackpadHeight
            + TimelineTrackpadSurfaceLayout.transportLiftExtension(isPlaybackWidgetAtTop: true)
    }

    func timelinePlayheadBridge(
        waveformFrame: CGRect?,
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> TimelinePlayheadBridge? {
        guard let waveformFrame,
              let subtitleSegmentsFrame,
              videoState.totalFrames > 0 else {
            return nil
        }
        let verticalScale = waveformVerticalScale(
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        )
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: effectiveEditorInterfaceSettings
        )
        guard let bridgeLayout = TimelinePlayheadBridgeLayout.resolve(
            waveformFrame: waveformFrame,
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            trackGeometry: trackGeometry,
            waveformVerticalScale: verticalScale
        ) else { return nil }

        let viewportLayout = TimelineViewportLayout.make(
            viewportWidth: max(1, waveformFrame.width),
            currentFrame: videoState.currentFrame,
            totalFrames: max(timelineTotalFrames, 1),
            zoomState: timelineZoomState
        )
        return TimelinePlayheadBridge(
            xPosition: waveformFrame.minX + viewportLayout.playheadScreenX,
            topY: bridgeLayout.topY,
            bottomY: bridgeLayout.bottomY
        )
    }
}
