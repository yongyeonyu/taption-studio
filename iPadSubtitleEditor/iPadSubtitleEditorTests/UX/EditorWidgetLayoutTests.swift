import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct EditorWidgetLayoutTests {
    @Test func padLandscapeLayoutUsesSeparateMovableWidgetSpecs() {
        let size = CGSize(width: 1200, height: 800)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocused: false)
        let subtitleEditorFrame = specs.first(where: { $0.kind == .subtitleEditor })?.frame
        let videoPlayerFrame = specs.first(where: { $0.kind == .videoPlayer })?.frame
        let waveformFrame = specs.first(where: { $0.kind == .waveform })?.frame
        let subtitleSegmentsFrame = specs.first(where: { $0.kind == .subtitleSegments })?.frame

        #expect(specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(abs((subtitleEditorFrame?.width ?? 0) - 672) < 0.001)
        #expect(videoPlayerFrame?.minX == (subtitleEditorFrame?.maxX ?? 0) + EditorLayoutSplitHandleMetrics.thickness)
        #expect(specs.first(where: { $0.kind == .waveform })?.frame.height == 96)
        #expect((subtitleSegmentsFrame?.minY ?? 0) - (waveformFrame?.maxY ?? 0) == EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing)
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == size.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
    }

    @Test func phonePortraitLayoutStacksSameWidgetsForFutureReassembly() {
        let size = CGSize(width: 393, height: 852)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocused: false)

        #expect(EditorWidgetLayoutBuilder.mode(for: size, keyboardFocused: false) == .phonePortrait)
        #expect(specs.map(\.kind) == [
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .subtitleEditor,
            .bottomMenu
        ])
        #expect(specs.allSatisfy { $0.frame.width == size.width })
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == size.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
    }

    @Test func keyboardFocusedLayoutKeepsEditingWidgetsAboveKeyboardBar() {
        let size = CGSize(width: 1200, height: 800)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocused: true)
        let waveformFrame = specs.first(where: { $0.kind == .waveform })?.frame
        let subtitleSegmentsFrame = specs.first(where: { $0.kind == .subtitleSegments })?.frame

        #expect(EditorWidgetLayoutBuilder.mode(for: size, keyboardFocused: true) == .keyboardFocused)
        #expect(specs.map(\.kind) == [
            .waveform,
            .subtitleSegments,
            .keyboardEditBar
        ])
        #expect(specs.contains(where: { $0.kind == .bottomMenu }) == false)
        #expect(specs.first(where: { $0.kind == .waveform })?.frame.height == 128)
        #expect((subtitleSegmentsFrame?.minY ?? 0) - (waveformFrame?.maxY ?? 0) == EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing)
        #expect(specs.first(where: { $0.kind == .keyboardEditBar })?.frame.maxY == size.height)
    }

    @Test func subtitleEditorKeyboardFocusKeepsEditorLayoutStable() {
        let size = CGSize(width: 1200, height: 800)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocus: .subtitleEditor)

        #expect(EditorWidgetLayoutBuilder.mode(for: size, keyboardFocus: .subtitleEditor) == .padLandscape)
        #expect(specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(specs.first(where: { $0.kind == .subtitleEditor })?.frame.minY == 0)
        #expect(specs.contains(where: { $0.kind == .keyboardEditBar }) == false)
    }

    @Test func timelineKeyboardFocusUsesStablePadLayoutForEditorCanvas() {
        let size = CGSize(width: 1200, height: 800)
        let layoutFocus = EditorWidgetLayoutBuilder.layoutFocusContextForEditorCanvas(
            keyboardFocus: .timeline,
            size: size
        )
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocus: layoutFocus)

        #expect(layoutFocus == .none)
        #expect(specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
    }

    @Test func timelineKeyboardFocusKeepsKeyboardFocusedLayoutOnPhone() {
        let size = CGSize(width: 393, height: 852)
        let layoutFocus = EditorWidgetLayoutBuilder.layoutFocusContextForEditorCanvas(
            keyboardFocus: .timeline,
            size: size
        )
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocus: layoutFocus)

        #expect(layoutFocus == .timeline)
        #expect(specs.map(\.kind) == [
            .waveform,
            .subtitleSegments,
            .keyboardEditBar
        ])
    }

    @Test func keyboardFreeLayoutKeepsAllTouchEditingWidgetsVisible() {
        let size = CGSize(width: 1200, height: 800)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocus: .none)

        #expect(specs.contains(where: { $0.kind == .subtitleEditor }))
        #expect(specs.contains(where: { $0.kind == .videoPlayer }))
        #expect(specs.contains(where: { $0.kind == .waveform }))
        #expect(specs.contains(where: { $0.kind == .subtitleSegments }))
        #expect(specs.contains(where: { $0.kind == .bottomMenu }))
        #expect(specs.contains(where: { $0.kind == .keyboardEditBar }) == false)
    }

    @Test func topBannerReservedHeightReducesWidgetCanvasWithoutOverflow() {
        let size = CGSize(width: 1200, height: 800)
        let bannerHeight = EditorTopBannerLayout.reservedHeight(for: size)
        let available = EditorWidgetLayoutBuilder.availableSize(
            for: size,
            topReservedHeight: bannerHeight
        )
        let specs = EditorWidgetLayoutBuilder.specs(
            for: size,
            keyboardFocus: .none,
            topReservedHeight: bannerHeight
        )
        let subtitleEditorFrame = specs.first(where: { $0.kind == .subtitleEditor })?.frame
        let videoPlayerFrame = specs.first(where: { $0.kind == .videoPlayer })?.frame

        #expect(bannerHeight == 72)
        #expect(available.height == 728)
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == available.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
        #expect(specs.allSatisfy { $0.frame.maxY <= available.height })
        #expect(subtitleEditorFrame?.minX ?? 0 == 0)
        #expect(abs((videoPlayerFrame?.maxX ?? 0) - available.width) < 0.001)
        #expect(subtitleEditorFrame?.width ?? 0 < size.width * 0.56)
        #expect((videoPlayerFrame?.minX ?? 0) >= (subtitleEditorFrame?.maxX ?? 0) + EditorLayoutSplitHandleMetrics.thickness)
        #expect(videoPlayerFrame?.width ?? 0 > size.width * 0.42)
    }

    @Test func padLandscapeLayoutExposesSeparateHorizontalAndVerticalSplitHandles() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))

        #expect(abs(layout.horizontalSplitX - 678) < 0.001)
        #expect(layout.verticalSplitY == 344)
        #expect(abs(layout.horizontalHandleCenter.x - 678) < 0.001)
        #expect(layout.horizontalHandleCenter.y == 172)
        #expect(
            layout.verticalHandleCenter.x
                == layout.topHorizontalInset + layout.subtitleWidth + layout.splitHandleReservedWidth + layout.videoWidth
                - (EditorLayoutSplitHandleMetrics.horizontalHandleLength / 2)
        )
        #expect(layout.verticalHandleCenter.y == 344)
        #expect(layout.horizontalHandleFrame.width == 12)
        #expect(layout.horizontalHandleFrame.height == 92)
        #expect(layout.horizontalHandleFrame.minX == layout.topHorizontalInset + layout.subtitleWidth)
        #expect(layout.horizontalHandleFrame.maxX == layout.topHorizontalInset + layout.subtitleWidth + EditorLayoutSplitHandleMetrics.thickness)
        #expect(layout.verticalHandleFrame.width == EditorLayoutSplitHandleMetrics.horizontalHandleLength)
        #expect(layout.verticalHandleFrame.height == 12)
        #expect(layout.preference.subtitleWidthFraction == 0.56)
        #expect(layout.preference.topHeightFraction == 0.43)
    }

    @Test func padLandscapeSplitHandleHitRegionsStayLimitedToTheirRectangles() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))

        #expect(EditorLayoutSplitHandleMetrics.thickness == 12)
        #expect(layout.containsHorizontalHandleInteraction(at: layout.horizontalHandleCenter))
        #expect(layout.containsHorizontalHandleInteraction(at: CGPoint(x: layout.horizontalHandleCenter.x + 5, y: layout.horizontalHandleCenter.y + 40)))
        #expect(layout.containsHorizontalHandleInteraction(at: CGPoint(x: layout.horizontalHandleCenter.x + 7, y: layout.horizontalHandleCenter.y)) == false)
        #expect(layout.containsVerticalHandleInteraction(at: layout.verticalHandleCenter))
        #expect(layout.containsVerticalHandleInteraction(at: CGPoint(x: layout.verticalHandleCenter.x + 20, y: layout.verticalHandleCenter.y + 5)))
        #expect(layout.containsVerticalHandleInteraction(at: CGPoint(x: layout.verticalHandleCenter.x, y: layout.verticalHandleCenter.y + 7)) == false)
    }

    @Test func padLandscapeLayoutClampsSavedPreferenceToMinimumPanelSizes() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(
            EditorWidgetLayoutBuilder.padLandscapeLayout(
                for: size,
                layoutPreference: EditorWidgetLayoutPreference(
                    subtitleWidthFraction: 0.95,
                    topHeightFraction: 0.95
                )
            )
        )

        #expect(layout.videoWidth == 336)
        #expect(layout.segmentsHeight == 204)
        #expect(layout.subtitleWidth == 852)
        #expect(layout.topHeight == layout.maxTopHeight)
        #expect(layout.topHeight == 445)
    }

    @Test func padLandscapeHorizontalHandleDragGeneratesClampedPreferenceWithinBounds() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let preference = layout.preference(forHorizontalHandleCenterX: -100)

        #expect(preference.subtitleWidthFraction == 0.3)
        #expect(preference.topHeightFraction == 0.43)
    }

    @Test func padLandscapeVerticalHandleDragGeneratesClampedPreferenceWithinBounds() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let preference = layout.preference(forVerticalHandleCenterY: -100)

        #expect(preference.subtitleWidthFraction == 0.56)
        #expect(preference.topHeightFraction == 0.3)
    }

    @Test func largeAdaptiveTopBannerHeightIsCappedForTabletLandscape() {
        let size = CGSize(width: 1366, height: 1024)

        #expect(EditorTopBannerLayout.reservedHeight(for: size) == 90)
    }

    @Test func subtitleSegmentPanelMetricsKeepGlobalCanvasAttachedAndReserveTrackpad() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240)

        #expect(metrics.globalCanvasHeight <= 44)
        #expect(metrics.trackpadHeight >= 120)
        #expect(SubtitleSegmentsPanelLayoutMetrics.trackpadToolTopInset == 5)
        #expect(metrics.trackHeight + metrics.globalCanvasHeight + metrics.trackpadHeight == 240)
        #expect(metrics.trackHeight > metrics.globalCanvasHeight)
    }

    @Test func subtitleSegmentPanelLeavesLargeLowerTrackpadLikeEditedReference() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 520)

        #expect(metrics.trackHeight < metrics.trackpadHeight)
        #expect(metrics.trackpadHeight >= 340)
        #expect(metrics.globalCanvasHeight <= 44)
        #expect(metrics.trackHeight + metrics.globalCanvasHeight + metrics.trackpadHeight == 520)
    }

    @Test func splitHandleVisualPolicyDefaultsToIdleGray() {
        let state = EditorLayoutSplitHandleVisualPolicy.resolve(isActive: false)

        #expect(state.fillRed == 0.36)
        #expect(state.fillGreen == 0.38)
        #expect(state.fillBlue == 0.41)
        #expect(state.strokeOpacity == 0.22)
        #expect(state.accessibilityValue == "idle")
    }

    @Test func splitHandleVisualPolicySwitchesToFluorescentPurpleWhenActive() {
        let state = EditorLayoutSplitHandleVisualPolicy.resolve(isActive: true)

        #expect(state.fillRed == 196.0 / 255.0)
        #expect(state.fillGreen == 96.0 / 255.0)
        #expect(state.fillBlue == 1.0)
        #expect(state.strokeOpacity == 0.64)
        #expect(state.accessibilityValue == "active")
    }
}
