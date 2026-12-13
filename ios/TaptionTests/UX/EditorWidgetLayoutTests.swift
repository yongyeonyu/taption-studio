import CoreGraphics
import TaptionCoreEngine
import Testing
@testable import Taption

struct EditorWidgetLayoutTests {
    @Test func topChromePinsDividerFirstAndScalesMenuInsetByPanelHeight() {
        #expect(EditorTopChromePresentation.dividerHeight == 1)
        #expect(EditorTopChromePresentation.interWidgetDividerThickness == 2)
        #expect(EditorTopChromePresentation.controlVisualHeight == 22)
        #expect(EditorTopChromePresentation.topRailVisibleGap == 10)
        #expect(EditorTopChromePresentation.roundControlVisualInset == 3)
        #expect(EditorTopChromePresentation.roundControlFrameSpacing == 4)
        #expect(EditorTopChromePresentation.roundControlTrailingInset == 7)
        #expect(
            EditorTopChromePresentation.roundControlVisualInset
                + EditorTopChromePresentation.roundControlFrameSpacing
                + EditorTopChromePresentation.roundControlVisualInset
                == EditorTopChromePresentation.topRailVisibleGap
        )
        #expect(
            EditorTopChromePresentation.roundControlVisualInset
                + EditorTopChromePresentation.roundControlTrailingInset
                == EditorTopChromePresentation.topRailVisibleGap
        )
        #expect(
            EditorTopChromePresentation.controlVisualHeight
                < EditorTopChromePresentation.topMenuBarHeight
        )
        #expect(EditorTopChromePresentation.controlsTopInsetRatio == 0.01)
        #expect(EditorTopChromePresentation.controlsTopInset(forPanelHeight: 400) == 4)
        #expect(EditorTopChromePresentation.controlsTopInset(forPanelHeight: 200) == 2)
        #expect(EditorTopChromePresentation.menuRailVerticalOffset(topReservedHeight: 44) == -44)
        #expect(EditorTopChromePresentation.menuRailVerticalOffset(topReservedHeight: 24) == -24)
        #expect(EditorTopChromePresentation.menuRailVerticalOffset(topReservedHeight: -24) == 0)
    }

    // Owner 2026-07-18: normal mode always opens on an exact screen-center
    // horizontal split. Source aspect changes only the top-row height, never the
    // shared 50% subtitle-scroll/playhead-tail/ㄴ-handle X anchor.
    @Test func padLandscapeDefaultUsesExactCenterSplitAndSourceAspectHeight() {
        let size = CGSize(width: 1_600, height: 1_000)
        let landscape = EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: size,
            hasTopBanner: false,
            layoutPreference: nil,
            sourceAspectRatio: 16.0 / 9.0
        )
        let portrait = EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: size,
            hasTopBanner: false,
            layoutPreference: nil,
            sourceAspectRatio: 1080.0 / 1920.0
        )
        let unknown = EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: size,
            hasTopBanner: false,
            layoutPreference: nil,
            sourceAspectRatio: nil
        )

        #expect(abs(landscape.horizontalSplitX - size.width / 2) < 0.001)
        #expect(abs(portrait.horizontalSplitX - size.width / 2) < 0.001)
        #expect(abs(unknown.horizontalSplitX - size.width / 2) < 0.001)
        #expect(portrait.subtitleWidth == landscape.subtitleWidth)
        #expect(unknown.subtitleWidth == landscape.subtitleWidth)
        #expect(portrait.topHeight > landscape.topHeight)
        #expect(unknown.topHeight == landscape.topHeight)
        #expect(
            abs(EditorWidgetLayoutBuilder.resolvedPadLandscapeVideoAspectRatio(nil) - 16.0 / 9.0) <= 0.0001
        )
        #expect(
            abs(EditorWidgetLayoutBuilder.resolvedPadLandscapeVideoAspectRatio(0) - 16.0 / 9.0) <= 0.0001
        )
        #expect(
            abs(EditorWidgetLayoutBuilder.resolvedPadLandscapeVideoAspectRatio(0.5625) - 0.5625)
                <= 0.0001
        )
    }

    // The paid-upfront app has no ad banner; only the reserved top-chrome height
    // survives (the HomeBannerAd* sizing enums were removed with the ad engine).
    @Test func topBannerReservedHeightFitsContentSlot() {
        let tabletReservedHeight = EditorTopBannerLayout.reservedHeight(for: CGSize(width: 1366, height: 1024))
        let compactReservedHeight = EditorTopBannerLayout.reservedHeight(for: CGSize(width: 1200, height: 800))

        #expect(tabletReservedHeight == 102)
        #expect(compactReservedHeight == 84)
    }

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
        // Owner default: the split is exactly at screen center and the video
        // panel height-matches a 16:9 source without an outer letterbox.
        #expect(abs((videoPlayerFrame?.minX ?? 0) - size.width / 2 - 1) < 0.5)
        #expect(
            abs(
                (videoPlayerFrame?.width ?? 0)
                    - ((videoPlayerFrame?.height ?? 0) - 12) * 16.0 / 9.0
            ) < 0.5
        )
        #expect(videoPlayerFrame?.minX == (subtitleEditorFrame?.maxX ?? 0) + EditorLayoutSplitHandleMetrics.thickness)
        #expect(specs.first(where: { $0.kind == .waveform })?.frame.height == 96)
        #expect((subtitleSegmentsFrame?.minY ?? 0) - (waveformFrame?.maxY ?? 0) == EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing)
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.height
                == EditorBottomMenuLayoutMetrics.minimumPadHeight
        )
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == size.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
    }

    @Test func editorUIModeKeepsFourIPadLayoutsOnTheirBaseFrameContracts() throws {
        let landscapeSize = CGSize(width: 1200, height: 800)
        let portraitSize = CGSize(width: 768, height: 1024)
        let landscapeLayout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: landscapeSize))
        let portraitLayout = try #require(EditorWidgetLayoutBuilder.padPortraitIntegratedLayout(for: portraitSize))

        #expect(EditorUIMode.resolve(
            baseMode: .padLandscape,
            isEditingOrRetaining: false,
            isSoftwareKeyboardPresented: true
        ) == .landscapeNormal)
        #expect(EditorUIMode.resolve(
            baseMode: .padLandscape,
            isEditingOrRetaining: true,
            isSoftwareKeyboardPresented: true
        ) == .landscapeEditing)
        #expect(EditorUIMode.resolve(
            baseMode: .padPortraitIntegrated,
            isEditingOrRetaining: false,
            isSoftwareKeyboardPresented: true
        ) == .portraitNormal)
        #expect(EditorUIMode.resolve(
            baseMode: .padPortraitIntegrated,
            isEditingOrRetaining: true,
            isSoftwareKeyboardPresented: true
        ) == .portraitEditing)

        #expect(landscapeLayout.specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(landscapeLayout.videoWidth > 0)
        #expect(landscapeLayout.segmentsHeight > 0)
        #expect(portraitLayout.specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(portraitLayout.specs.allSatisfy { $0.frame.maxY <= portraitSize.height })
    }

    @Test func phonePortraitLayoutStacksSameWidgetsForFutureReassembly() {
        let size = CGSize(width: 393, height: 852)
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocused: false)

        #expect(EditorWidgetLayoutBuilder.mode(for: size, keyboardFocused: false) == .phonePortrait)
        #expect(specs.map(\.kind) == [
            .videoPlayer,
            .subtitleEditor,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(specs.allSatisfy { $0.frame.width == size.width })
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.height
                == EditorBottomMenuLayoutMetrics.minimumPhoneHeight
        )
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == size.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
    }

    /// IPHN019A1 stage 4: the preview handle trades preview height for whole
    /// subtitle rows and never leaves less than the minimum preview.
    @Test func phonePortraitExtraSubtitleRowsTradePreviewHeightOneRowAtATime() throws {
        let size = CGSize(width: 393, height: 852)
        let rowHeight = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        let base = EditorWidgetLayoutBuilder.makePhonePortraitLayout(for: size)
        let one = EditorWidgetLayoutBuilder.makePhonePortraitLayout(for: size, extraSubtitleRows: 1)
        #expect(one.subtitleEditorHeight == base.subtitleEditorHeight + rowHeight)
        #expect(one.videoHeight == base.videoHeight - rowHeight)
        #expect(one.waveformHeight == base.waveformHeight)
        let greedy = EditorWidgetLayoutBuilder.makePhonePortraitLayout(for: size, extraSubtitleRows: 99)
        #expect(greedy.videoHeight >= EditorWidgetLayoutBuilder.phoneMinimumVideoHeight)
        #expect((greedy.subtitleEditorHeight - base.subtitleEditorHeight).truncatingRemainder(dividingBy: rowHeight) == 0)
        let negative = EditorWidgetLayoutBuilder.makePhonePortraitLayout(for: size, extraSubtitleRows: -3)
        #expect(negative == base)
    }

    /// Review RVW020M1: the clamp respects the status-bar bleed and the scaled
    /// row height, and the handle and layout agree on the same maximum.
    @Test func phonePortraitAffordableRowsAccountForBleedAndRowHeight() {
        let size = CGSize(width: 393, height: 852)
        let plain = EditorWidgetLayoutBuilder.phoneAffordableExtraRows(for: size)
        let bleed = EditorWidgetLayoutBuilder.phoneAffordableExtraRows(for: size, topBleed: 59)
        #expect(bleed <= plain)
        let tall = EditorWidgetLayoutBuilder.phoneAffordableExtraRows(for: size, rowHeight: 64)
        #expect(tall < plain)
        for rows in [0, 3, 99] {
            let layout = EditorWidgetLayoutBuilder.makePhonePortraitLayout(
                for: size, extraSubtitleRows: rows, topBleed: 59
            )
            #expect(layout.videoHeight - 59 >= EditorWidgetLayoutBuilder.phoneMinimumVideoHeight)
        }
        let small = EditorWidgetLayoutBuilder.phoneAffordableExtraRows(
            for: CGSize(width: 375, height: 667), topBleed: 20
        )
        let layout = EditorWidgetLayoutBuilder.makePhonePortraitLayout(
            for: CGSize(width: 375, height: 667), extraSubtitleRows: 6, topBleed: 20
        )
        let base = EditorWidgetLayoutBuilder.makePhonePortraitLayout(
            for: CGSize(width: 375, height: 667), topBleed: 20
        )
        #expect(layout.subtitleEditorHeight - base.subtitleEditorHeight
            == CGFloat(small) * SubtitleEditorPanelLayoutMetrics.singleLineRowHeight)
    }

    @Test func phonePreviewHandleHitAreaMeetsTheMinimumTouchTarget() {
        #expect(PhoneSubtitleRowsHandle.hitHeight >= TaptionControlMetrics.minimumTouchTargetHeight)
    }

    @Test func phoneSubtitleRowsHandleStepsOneRowPerRowHeight() {
        let row = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        #expect(PhoneSubtitleRowsHandle.extraRows(start: 0, verticalTranslation: -row, rowHeight: row) == 1)
        #expect(PhoneSubtitleRowsHandle.extraRows(start: 2, verticalTranslation: row, rowHeight: row) == 1)
        #expect(PhoneSubtitleRowsHandle.extraRows(start: 0, verticalTranslation: -row * 0.4, rowHeight: row) == 0)
    }

    @MainActor
    @Test func phoneSubtitleRowsStoreClampsToItsRange() {
        let store = PhoneSubtitleRowsStore()
        store.setExtraRows(-4)
        #expect(store.extraRows == 0)
        store.setExtraRows(99)
        #expect(store.extraRows == PhoneSubtitleRowsStore.maximumExtraRows)
    }

    @Test func phoneTimeTagsRenderSmallerAndNarrowerThanPad() {
        let base: CGFloat = 16
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagFontSize(base, isPhone: false) == base)
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagFontSize(base, isPhone: true) < base)
        let pad = SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth(
            fontSize: base, hidesCentiseconds: false, visibleCellCount: 2, isPhone: false
        )
        let phone = SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth(
            fontSize: base, hidesCentiseconds: false, visibleCellCount: 2, isPhone: true
        )
        #expect(phone < pad)
    }

    @Test func phonePillAnchorsToTheTouchWidgetLaneWhenMeasured() throws {
        let waveform = CGRect(x: 0, y: 400, width: 393, height: 90)
        let bar = CGRect(x: 0, y: 810, width: 393, height: 42)
        let legacy = try #require(PhoneTransportPillPlacement.compactPillFrame(
            waveformFrame: waveform, bottomMenuFrame: bar
        ))
        let lane = try #require(PhoneTransportPillPlacement.compactPillFrame(
            waveformFrame: waveform, bottomMenuFrame: bar, trackpadTopY: 640
        ))
        #expect(lane.maxY == 640 - PhoneTransportPillPlacement.gapAboveTrackpad)
        #expect(legacy.maxY == waveform.minY - PhoneTransportPillPlacement.gapAboveTimeline)
        #expect(lane.height == legacy.height)
    }

    @Test func phonePortraitLayoutExposesSharedFrameContract() throws {
        let size = CGSize(width: 393, height: 852)
        let layout = try #require(EditorWidgetLayoutBuilder.phonePortraitLayout(for: size))
        let videoFrame = try #require(layout.specs.first(where: { $0.kind == .videoPlayer })?.frame)
        let subtitleEditorFrame = try #require(layout.specs.first(where: { $0.kind == .subtitleEditor })?.frame)
        let waveformFrame = try #require(layout.specs.first(where: { $0.kind == .waveform })?.frame)

        #expect(layout.videoHeight == max(160, size.height * 0.27))
        #expect(videoFrame.minY == 0)
        #expect(videoFrame.minX == 0)
        #expect(videoFrame.width == size.width)
        #expect(layout.editorY == layout.videoHeight)
        #expect(layout.editorHeight == layout.subtitleEditorHeight)
        // IPHN019A1 stage 4: the panel's top rail sits inside the editor
        // height, on top of the three guaranteed subtitle rows.
        #expect(
            layout.editorHeight
                == EditorTopChromePresentation.topMenuBarHeight
                    + SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
                    * CGFloat(EditorWidgetLayoutBuilder.phoneVisibleSubtitleRowCount)
        )
        #expect(subtitleEditorFrame.minY == videoFrame.maxY)
        #expect(subtitleEditorFrame.height == layout.editorHeight)
        #expect(layout.waveformHeight == min(max(64, size.height * 0.105), 104))
        #expect(layout.waveformY == layout.editorY + layout.editorHeight)
        #expect(waveformFrame.minY == subtitleEditorFrame.maxY)
        #expect(layout.segmentsY == layout.waveformY + layout.waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing)
        let segmentMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: layout.segmentsHeight)
        #expect(segmentMetrics.trackpadHeight >= 150)
        #expect(layout.specs.map(\.kind) == [
            .videoPlayer,
            .subtitleEditor,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
    }

    @Test func phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures() throws {
        let sizes = [
            CGSize(width: 320, height: 568),
            CGSize(width: 360, height: 780),
            CGSize(width: 393, height: 852),
            CGSize(width: 430, height: 932)
        ]

        for size in sizes {
            let layout = try #require(EditorWidgetLayoutBuilder.phonePortraitLayout(for: size))
            let specs = layout.specs
            let bottomMenuFrame = try #require(specs.first(where: { $0.kind == .bottomMenu })?.frame)

            #expect(specs.map(\.kind) == [
                .videoPlayer,
                .subtitleEditor,
                .waveform,
                .subtitleSegments,
                .bottomMenu
            ])
            #expect(specs.allSatisfy { !$0.frame.isNull && !$0.frame.isInfinite })
            #expect(specs.allSatisfy { $0.frame.minX >= 0 })
            #expect(specs.allSatisfy { $0.frame.minY >= 0 })
            #expect(specs.allSatisfy { $0.frame.maxX <= size.width })
            #expect(specs.allSatisfy { $0.frame.maxY <= size.height })
            #expect(specs.allSatisfy { $0.frame.width > 0 && $0.frame.height > 0 })
            #expect(layout.editorHeight > 0)
            #expect(bottomMenuFrame.height == EditorBottomMenuLayoutMetrics.minimumPhoneHeight)
            #expect(bottomMenuFrame.maxY == size.height - EditorBottomMenuLayoutMetrics.verticalLift)
        }
    }

    @Test func phoneLandscapeBudgetPreservesTopAndTimelineSurfaces() throws {
        for size in [CGSize(width: 568, height: 320), CGSize(width: 852, height: 393)] {
            let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
            let specs = layout.specs

            #expect(layout.bottomHeight == EditorBottomMenuLayoutMetrics.minimumPhoneHeight)
            #expect(layout.topHeight >= 120)
            #expect(layout.segmentsHeight >= 90)
            #expect(layout.videoWidth >= 180)
            #expect(layout.subtitleWidth >= 200)
            #expect(specs.allSatisfy { $0.frame.minX >= 0 && $0.frame.minY >= 0 })
            #expect(specs.allSatisfy { $0.frame.maxX <= size.width && $0.frame.maxY <= size.height })
        }
    }

    @Test func padPortraitIntegratedLayoutUsesScreenshotLikeTopAndInputSplit() throws {
        let size = CGSize(width: 768, height: 1024)
        let layout = try #require(EditorWidgetLayoutBuilder.padPortraitIntegratedLayout(for: size))
        let specs = layout.specs
        let subtitleEditorFrame = try #require(specs.first(where: { $0.kind == .subtitleEditor })?.frame)
        let videoPlayerFrame = try #require(specs.first(where: { $0.kind == .videoPlayer })?.frame)
        let segmentsFrame = try #require(specs.first(where: { $0.kind == .subtitleSegments })?.frame)

        #expect(EditorWidgetLayoutBuilder.mode(for: size, keyboardFocused: false) == .padPortraitIntegrated)
        #expect(specs.map(\.kind) == [
            .subtitleEditor,
            .videoPlayer,
            .waveform,
            .subtitleSegments,
            .bottomMenu
        ])
        #expect(subtitleEditorFrame.width > videoPlayerFrame.width)
        #expect(abs((subtitleEditorFrame.width / size.width) - 0.58) < 0.001)
        #expect(segmentsFrame.height >= size.height * 0.45)
        #expect(specs.allSatisfy { $0.frame.maxY <= size.height })
    }

    @Test func timelineKeyboardFocusKeepsStablePadPortraitIntegratedLayoutForEditorCanvas() {
        let size = CGSize(width: 768, height: 1024)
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

    @Test func keyboardEditingFramesShrinkTopPanelsAndKeepWaveformAttachedToSegments() throws {
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 720, height: 344)
        let videoPlayerFrame = CGRect(x: 722, y: 0, width: 478, height: 344)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        let liftedSegmentsFrame = CGRect(x: 0, y: 390, width: 1200, height: 90)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 300,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedWaveform = try #require(frames[.waveform])
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let adjustedBottomMenu = try #require(frames[.bottomMenu])

        #expect(adjustedEditor.height == adjustedVideo.height)
        #expect(adjustedEditor.height < subtitleEditorFrame.height)
        #expect(adjustedVideo.height < videoPlayerFrame.height)
        #expect(adjustedWaveform.height == waveformFrame.height)
        #expect(
            adjustedWaveform.maxY + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
                == liftedSegmentsFrame.minY
        )
        #expect(adjustedBottomMenu.maxY == 500)
        #expect(adjustedSegments.maxY <= adjustedBottomMenu.minY)
    }

    @Test func externalKeyboardEditingClampsPlayerResizeOutOfTransportControls() throws {
        // External-keyboard editing: low keyboard height, so no software lift.
        // A large player resize pushes the lifted segments anchor beyond the
        // visible container; without an upper bound the top player/subtitle
        // panel grows down over the main transport (bottomMenu) controls.
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 720, height: 344)
        let videoPlayerFrame = CGRect(x: 722, y: 0, width: 478, height: 344)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        // minY well past the visible bottom = an aggressive player resize.
        let liftedSegmentsFrame = CGRect(x: 0, y: 900, width: 1200, height: 90)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 0,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let adjustedBottomMenu = try #require(frames[.bottomMenu])

        // The transport controls stay pinned to the visible bottom...
        #expect(adjustedBottomMenu.maxY == 800)
        // ...and the resized player/subtitle-editor panels never grow into them.
        #expect(adjustedVideo.maxY <= adjustedBottomMenu.minY)
        #expect(adjustedEditor.maxY <= adjustedBottomMenu.minY)
        #expect(adjustedEditor.height == adjustedVideo.height)
        // Segments keep at least their reserved minimum and stay above transport.
        #expect(adjustedSegments.maxY <= adjustedBottomMenu.minY)
        #expect(adjustedSegments.height >= 1)
    }

    @Test func landscapeKeyboardEditingFramesNeverCompressWaveformWhenKeyboardCrowdsTopPanels() throws {
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 720, height: 344)
        let videoPlayerFrame = CGRect(x: 722, y: 0, width: 478, height: 344)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        let liftedSegmentsFrame = CGRect(x: 0, y: 72, width: 1200, height: 90)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 720,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedWaveform = try #require(frames[.waveform])
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let adjustedBottomMenu = try #require(frames[.bottomMenu])

        #expect(adjustedEditor.height == adjustedVideo.height)
        #expect(adjustedEditor.height < subtitleEditorFrame.height)
        #expect(adjustedVideo.height < videoPlayerFrame.height)
        #expect(adjustedWaveform.height == waveformFrame.height)
        #expect(adjustedBottomMenu.maxY == 80)
        #expect(adjustedSegments.height >= 1)
        #expect(adjustedSegments.maxY <= adjustedBottomMenu.minY)
    }

    @Test func landscapeKeyboardEditingFramesKeepTouchWidgetSpaceWhenSegmentsLiftAsWholePanel() throws {
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 720, height: 344)
        let videoPlayerFrame = CGRect(x: 722, y: 0, width: 478, height: 344)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        let liftedSegmentsFrame = CGRect(x: 0, y: 140, width: 1200, height: 360)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 300,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            usesLandscapeEditingDensity: true
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedWaveform = try #require(frames[.waveform])
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let adjustedBottomMenu = try #require(frames[.bottomMenu])
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: adjustedSegments.height,
            globalCanvasHeightScale: EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale
        )
        let expectedSegmentsBaseHeight = min(
            liftedSegmentsFrame.height,
            adjustedBottomMenu.minY - adjustedSegments.minY
        )
        let expectedSegmentsHeight = expectedSegmentsBaseHeight
            * EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale
        let expectedControlColumnWidth = TimelineTrackpadSurfaceLayout.controlColumnWidth

        #expect(adjustedWaveform.height == waveformFrame.height * EditorWaveformLayoutMetrics.landscapeKeyboardEditingWaveformHeightScale)
        #expect(abs(adjustedEditor.maxX - (videoPlayerFrame.minX - expectedControlColumnWidth)) < 0.001)
        #expect(adjustedEditor.maxX < adjustedVideo.minX)
        #expect(adjustedWaveform.maxX + expectedControlColumnWidth == videoPlayerFrame.minX)
        #expect(adjustedSegments.maxX == videoPlayerFrame.minX)
        #expect(adjustedVideo.minX == videoPlayerFrame.minX)
        #expect(adjustedVideo.maxY == adjustedBottomMenu.minY)
        #expect(adjustedBottomMenu.height == EditorWaveformLayoutMetrics.landscapeKeyboardEditingBottomMenuHeight)
        #expect(adjustedSegments.maxY <= adjustedBottomMenu.minY)
        #expect(abs(adjustedSegments.height - expectedSegmentsHeight) < 0.001)
        #expect(adjustedSegments.height >= TimelineTrackpadSurfaceLayout.compactControlColumnHeight)
        #expect(metrics.trackpadHeight > 0)
    }

    @Test func padPortraitKeyboardEditingFramesKeepIntegratedSurfaceAboveSoftwareKeyboard() throws {
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 445.44, height: 348.16)
        let videoPlayerFrame = CGRect(x: 447.44, y: 0, width: 320.56, height: 348.16)
        let waveformFrame = CGRect(x: 0, y: 348.16, width: 768, height: 72)
        let liftedSegmentsFrame = CGRect(x: 0, y: 428.16, width: 768, height: 551.84)
        let bottomMenuFrame = CGRect(x: 0, y: 991.232, width: 768, height: 32.768)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 1024,
            keyboardHeight: 360,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedWaveform = try #require(frames[.waveform])
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let adjustedBottomMenu = try #require(frames[.bottomMenu])

        #expect(adjustedEditor == subtitleEditorFrame)
        #expect(adjustedVideo == videoPlayerFrame)
        #expect(adjustedWaveform == waveformFrame)
        // T1: portrait mode must not apply the landscape density waveform scale;
        // usesLandscapeEditingDensity defaults to false, so scale must remain 1.0.
        #expect(adjustedWaveform.height == waveformFrame.height, "Portrait waveform height must not be scaled (landscape density must not activate)")
        #expect(adjustedEditor.maxY < adjustedSegments.minY)
        #expect(adjustedBottomMenu.maxY == 664)
        #expect(adjustedSegments.maxY <= adjustedBottomMenu.minY)
    }

    @Test func landscapeKeyboardDensityWithBannerKeepsSubtitleEditorVisible() throws {
        // T2: topReservedHeight > 0 (ad banner ~84pt) + landscape density mode.
        // The subtitle editor panel must remain at least 44pt tall so it is usable.
        let subtitleEditorFrame = CGRect(x: 0, y: 84, width: 720, height: 260)
        let videoPlayerFrame = CGRect(x: 722, y: 84, width: 478, height: 260)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        let liftedSegmentsFrame = CGRect(x: 0, y: 192, width: 1200, height: 308)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 300,
            topReservedHeight: 84,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            usesLandscapeEditingDensity: true
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        #expect(adjustedEditor.height >= 44, "SubtitleEditor must stay visible (>=44pt) even with banner reserved height in landscape density mode")
    }

    @Test func landscapeKeyboardDensityWithVerySmallSegmentsDoesNotProduceNegativeTrackpadHeight() throws {
        // T3: liftedSegmentsFrame.height=100pt (extremely small) — trackpadHeight must not go negative.
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 720, height: 344)
        let videoPlayerFrame = CGRect(x: 722, y: 0, width: 478, height: 344)
        let waveformFrame = CGRect(x: 0, y: 344, width: 1200, height: 96)
        let liftedSegmentsFrame = CGRect(x: 0, y: 350, width: 1200, height: 100)
        let bottomMenuFrame = CGRect(x: 0, y: 756, width: 1200, height: 44)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 800,
            keyboardHeight: 300,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            usesLandscapeEditingDensity: true
        )
        let adjustedSegments = try #require(frames[.subtitleSegments])
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: adjustedSegments.height)
        #expect(metrics.trackpadHeight >= 0, "trackpadHeight must never be negative even for very small segment panels")
    }

    @Test func padPortraitKeyboardEditingFramesPreserveWaveformBeforeShrinkingSegments() throws {
        let subtitleEditorFrame = CGRect(x: 0, y: 0, width: 445.44, height: 348.16)
        let videoPlayerFrame = CGRect(x: 447.44, y: 0, width: 320.56, height: 348.16)
        let waveformFrame = CGRect(x: 0, y: 348.16, width: 768, height: 72)
        let liftedSegmentsFrame = CGRect(x: 0, y: 428.16, width: 768, height: 551.84)
        let bottomMenuFrame = CGRect(x: 0, y: 991.232, width: 768, height: 32.768)

        let frames = EditorWidgetLayoutBuilder.keyboardEditingFrames(
            containerHeight: 1024,
            keyboardHeight: 800,
            topReservedHeight: 0,
            liftedSegmentsFrame: liftedSegmentsFrame,
            subtitleEditorFrame: subtitleEditorFrame,
            videoPlayerFrame: videoPlayerFrame,
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        )
        let adjustedEditor = try #require(frames[.subtitleEditor])
        let adjustedVideo = try #require(frames[.videoPlayer])
        let adjustedWaveform = try #require(frames[.waveform])

        #expect(adjustedEditor.height == adjustedVideo.height)
        #expect(adjustedEditor.height < subtitleEditorFrame.height)
        #expect(adjustedVideo.height < videoPlayerFrame.height)
        #expect(adjustedWaveform.height == waveformFrame.height)
    }

    @Test func specialTouchAreaReadsAsRoundedCard() {
        // Owner restyle: the special touch widget is a rounded toolbar-tone
        // card (the solid recessed-black policy retired with its constant).
        #expect(TrackpadSpecialTouchAreaStyle.cardCornerRadius == 12)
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

        #expect(EditorTopBannerLayout.contentHeight(for: size) == 72)
        #expect(bannerHeight == 84)
        #expect(available.height == 716)
        #expect(
            specs.first(where: { $0.kind == .bottomMenu })?.frame.maxY
                == available.height - EditorBottomMenuLayoutMetrics.verticalLift
        )
        #expect(specs.allSatisfy { $0.frame.maxY <= available.height })
        #expect(subtitleEditorFrame?.minX ?? 0 == 0)
        #expect(abs((videoPlayerFrame?.maxX ?? 0) - available.width) < 0.001)
        #expect(subtitleEditorFrame?.width ?? 0 <= size.width * 0.60)
        #expect((videoPlayerFrame?.minX ?? 0) >= (subtitleEditorFrame?.maxX ?? 0) + EditorLayoutSplitHandleMetrics.thickness)
        #expect(videoPlayerFrame?.width ?? 0 > size.width * 0.38)
    }

    @Test func paidPublicLayoutDoesNotDoubleReserveTheSafeArea() {
        for safeAreaTop in [CGFloat(24), 0, -10] {
            #expect(
                EditorTopBannerLayout.paidPublicReservedHeight(
                    safeAreaTop: safeAreaTop,
                    legacyBannerVisible: true,
                    usesPhonePortraitTopCompaction: false
                ) == 0
            )
        }
    }

    @Test func phonePortraitPaidPublicLayoutUsesTopCompaction() {
        #expect(
            EditorTopBannerLayout.paidPublicReservedHeight(
                safeAreaTop: 59,
                legacyBannerVisible: true,
                usesPhonePortraitTopCompaction: true
            ) == 0
        )
        #expect(
            EditorTopBannerLayout.paidPublicReservedHeight(
                safeAreaTop: 59,
                legacyBannerVisible: true,
                usesPhonePortraitTopCompaction: false
            ) == 0
        )
    }

    @Test func topPanelsUseSharedHostFrameRuleWithAndWithoutTopBanner() throws {
        let size = CGSize(width: 1200, height: 800)
        let bannerHeight = EditorTopBannerLayout.reservedHeight(for: size)
        let freeSpecs = EditorWidgetLayoutBuilder.specs(
            for: size,
            keyboardFocus: .none,
            topReservedHeight: bannerHeight
        )
        let paidSpecs = EditorWidgetLayoutBuilder.specs(
            for: size,
            keyboardFocus: .none,
            topReservedHeight: 0
        )

        let freeSubtitleFrame = try #require(freeSpecs.first(where: { $0.kind == .subtitleEditor })?.frame)
        let freeVideoFrame = try #require(freeSpecs.first(where: { $0.kind == .videoPlayer })?.frame)
        let paidSubtitleFrame = try #require(paidSpecs.first(where: { $0.kind == .subtitleEditor })?.frame)
        let paidVideoFrame = try #require(paidSpecs.first(where: { $0.kind == .videoPlayer })?.frame)

        #expect(freeSubtitleFrame.minY == 0)
        #expect(freeVideoFrame.minY == freeSubtitleFrame.minY)
        #expect(freeVideoFrame.height == freeSubtitleFrame.height)
        #expect(paidSubtitleFrame.minY == 0)
        #expect(paidVideoFrame.minY == paidSubtitleFrame.minY)
        #expect(paidVideoFrame.height == paidSubtitleFrame.height)
        #expect(freeSubtitleFrame.maxY <= size.height)
        #expect(freeVideoFrame.maxY <= size.height)
        #expect(paidSubtitleFrame.maxY <= size.height)
        #expect(paidVideoFrame.maxY <= size.height)
    }

    @Test func padLandscapeLayoutExposesCornerSplitHandle() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))

        #expect(abs(layout.horizontalSplitX - size.width / 2) < 0.001)
        #expect(abs(layout.videoWidth - (layout.topHeight - 12) * 16.0 / 9.0) < 0.5)
        #expect(layout.verticalSplitY == layout.topHeight)
        #expect(layout.cornerHandleFrame.width == EditorLayoutLHandleTouchTarget.normalSize.width)
        #expect(layout.cornerHandleFrame.height == EditorLayoutLHandleTouchTarget.normalSize.height)
        // The touch frame can extend below the split, but the visible four-point
        // stroke itself ends exactly at the video bottom and never enters the
        // waveform/ruler widget.
        #expect(
            layout.cornerHandleFrame.minX
                == layout.topHorizontalInset + layout.subtitleWidth + layout.splitHandleReservedWidth
                - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftX
        )
        #expect(
            layout.cornerHandleFrame.minY
                == layout.topHeight - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftY
        )
        #expect(layout.cornerHandleFrame.maxY > layout.topHeight)
        let visibleCorner = EditorLayoutLHandleTouchTarget.visibleCorner(
            inTouchTargetFrame: layout.cornerHandleFrame
        )
        #expect(abs(visibleCorner.x - size.width / 2) < 0.001)
        #expect(visibleCorner.y + 2 == layout.topHeight)
        #expect(abs(layout.preference.subtitleWidthFraction - 0.5) < 0.01)

        let timeline = TimelineViewportLayout.make(
            viewportWidth: size.width,
            currentFrame: 600,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            displayScale: 2
        )
        #expect(abs(timeline.playheadScreenX - visibleCorner.x) < 0.001)
    }

    @Test func padLandscapeLayoutHasTopBannerDefaultPreference() throws {
        let size = CGSize(width: 1200, height: 800)
        let layoutWithBanner = try #require(
            EditorWidgetLayoutBuilder.padLandscapeLayout(
                for: size,
                topReservedHeight: EditorTopBannerLayout.reservedHeight(for: size)
            )
        )
        #expect(abs(layoutWithBanner.horizontalSplitX - layoutWithBanner.canvasSize.width / 2) < 0.001)
        #expect(
            abs(
                layoutWithBanner.videoWidth
                    - (layoutWithBanner.topHeight - 12) * 16.0 / 9.0
            ) < 0.5
        )
    }

    @Test func padLandscapeCornerHandleHitRegions() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let touchFrame = EditorLayoutLHandleTouchTarget.normalFrame(at: layout.cornerHandleFrame.origin)
        let verticalStrokePoint = EditorLayoutLHandleTouchTarget.verticalStrokeProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let horizontalStrokePoint = EditorLayoutLHandleTouchTarget.horizontalStrokeProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let cornerPoint = EditorLayoutLHandleTouchTarget.visibleCorner(inTouchTargetFrame: touchFrame)
        let outsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let outsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: touchFrame
        )
        let dragPreference = layout.preferenceForCornerHandleDrag(
            startSubtitleWidth: layout.subtitleWidth,
            startTopHeight: layout.topHeight,
            translation: CGSize(width: 48, height: 32)
        )

        #expect(layout.containsCornerHandleInteraction(at: CGPoint(x: layout.cornerHandleFrame.minX + 15, y: layout.cornerHandleFrame.minY + 15)))
        #expect(layout.containsCornerHandleInteraction(at: CGPoint(x: layout.cornerHandleFrame.maxX - 1, y: layout.cornerHandleFrame.maxY - 1)))
        #expect(layout.containsCornerHandleInteraction(at: CGPoint(x: layout.cornerHandleFrame.minX - 5, y: layout.cornerHandleFrame.minY)) == false)
        #expect(touchFrame.contains(verticalStrokePoint))
        #expect(touchFrame.contains(horizontalStrokePoint))
        #expect(touchFrame.contains(cornerPoint))
        #expect(!touchFrame.contains(outsideLeadingPoint))
        #expect(!touchFrame.contains(outsideTrailingPoint))
        #expect(dragPreference.subtitleWidthFraction > layout.preference.subtitleWidthFraction)
        #expect(dragPreference.topHeightFraction > layout.preference.topHeightFraction)
        #expect(touchFrame.width == EditorLayoutLHandleTouchTarget.normalSize.width)
        #expect(touchFrame.height == EditorLayoutLHandleTouchTarget.normalSize.height)
        #expect(EditorLayoutLHandleTouchTarget.topmostZIndex >= 10_000)
    }

    @Test func padLandscapeHorizontalDragGeneratesClampedPreferenceWithinBounds() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let preference = layout.preference(forHorizontalHandleCenterX: -100)

        #expect(preference.subtitleWidthFraction == 0.3)
        // A horizontal drag only changes the width split — the height split
        // stays at whatever the layout resolved (the waveform-centered
        // default here), not a hardcoded fraction.
        #expect(preference.topHeightFraction == layout.preference.topHeightFraction)
    }

    @Test func padLandscapeCornerHandleDragClampsWidthAndHeightTogether() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))

        let minPreference = layout.preferenceForCornerHandleDrag(
            startSubtitleWidth: layout.subtitleWidth,
            startTopHeight: layout.topHeight,
            translation: CGSize(width: -10_000, height: -10_000)
        )
        let maxPreference = layout.preferenceForCornerHandleDrag(
            startSubtitleWidth: layout.subtitleWidth,
            startTopHeight: layout.topHeight,
            translation: CGSize(width: 10_000, height: 10_000)
        )

        #expect(abs(minPreference.subtitleWidthFraction - Double(layout.minSubtitleWidth / layout.topContentWidth)) < 0.001)
        #expect(abs(minPreference.topHeightFraction - Double(layout.minTopHeight / layout.canvasSize.height)) < 0.001)
        #expect(abs(maxPreference.subtitleWidthFraction - Double(layout.maxSubtitleWidth / layout.topContentWidth)) < 0.001)
        #expect(abs(maxPreference.topHeightFraction - Double(layout.maxTopHeight / layout.canvasSize.height)) < 0.001)
    }

    @Test func padLandscapeEditingBottomLeftDragOnlyChangesHorizontalPreference() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let preference = layout.preferenceForHorizontalWidthDrag(
            startSubtitleWidth: layout.subtitleWidth,
            translationX: 80
        )

        let expectedWidthFraction = Double((layout.subtitleWidth + 80) / layout.topContentWidth)
        #expect(abs(preference.subtitleWidthFraction - expectedWidthFraction) < 0.001)
        #expect(preference.topHeightFraction == layout.preference.topHeightFraction)
    }

    @Test func padLandscapeVerticalDragGeneratesClampedPreferenceWithinBounds() throws {
        let size = CGSize(width: 1200, height: 800)
        let layout = try #require(EditorWidgetLayoutBuilder.padLandscapeLayout(for: size))
        let preference = layout.preference(forVerticalHandleCenterY: -100)

        #expect(preference.subtitleWidthFraction == layout.preference.subtitleWidthFraction)
        #expect(preference.topHeightFraction == 0.3)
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
        #expect(layout.segmentsHeight == 216)
        #expect(layout.subtitleWidth == 862)
        #expect(layout.topHeight == layout.maxTopHeight)
        #expect(layout.topHeight == 436)
    }

    @Test func largeAdaptiveTopBannerHeightIsCappedForTabletLandscape() {
        let size = CGSize(width: 1366, height: 1024)

        #expect(EditorTopBannerLayout.contentHeight(for: size) == 90)
        #expect(EditorTopBannerLayout.reservedHeight(for: size) == 102)
    }

    @Test func subtitleSegmentPanelMetricsKeepGlobalCanvasAttachedAndReserveTrackpad() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240)

        #expect(metrics.globalCanvasHeight <= 44)
        #expect(
            metrics.keyboardLiftVisibleHeight
                == metrics.trackHeight + metrics.trackToGlobalCanvasSpacing + metrics.globalCanvasHeight
        )
        #expect(metrics.landscapeKeyboardLiftVisibleHeight == metrics.landscapeEditingControlColumnHeight)
        #expect(metrics.landscapeKeyboardLiftVisibleHeight - metrics.keyboardLiftVisibleHeight == metrics.trackpadHeight)
        #expect(metrics.landscapeEditingControlColumnHeight == 240)
        #expect(metrics.trackpadHeight >= 120)
        #expect(SubtitleSegmentsPanelLayoutMetrics.trackpadToolTopInset == 5)
        #expect(
            metrics.trackHeight
                + metrics.trackToGlobalCanvasSpacing
                + metrics.globalCanvasHeight
                + metrics.trackpadHeight
                == 240
        )
        #expect(
            metrics.trackToGlobalCanvasSpacing
                == EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        )
        #expect(metrics.trackHeight > metrics.globalCanvasHeight)
    }

    @Test func subtitleSegmentPanelLeavesLargeLowerTrackpadLikeEditedReference() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 520)

        #expect(metrics.trackHeight < metrics.trackpadHeight)
        // EMOCNV1209: the Emoticon Canvas row takes one touch target from
        // the lower area when there is room.
        #expect(metrics.emoticonCanvasHeight == SubtitleSegmentsPanelLayoutMetrics.emoticonCanvasRowHeight)
        #expect(metrics.trackpadHeight + metrics.emoticonCanvasHeight + metrics.emoticonOverviewLaneHeight >= 340)
        #expect(metrics.globalCanvasHeight <= 44)
        #expect(metrics.landscapeEditingControlColumnHeight == 520)
        #expect(
            metrics.trackHeight
                + metrics.trackToGlobalCanvasSpacing
                + metrics.globalCanvasHeight
                + metrics.emoticonCanvasHeight
                + metrics.emoticonOverviewLaneHeight
                + metrics.trackpadHeight
                == 520
        )
    }

    @Test func subtitleSegmentPanelLandscapeEditingScalesGlobalCanvasWithoutShrinkingRows() {
        let regularMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240, trackHeightOverride: 96)
        let landscapeMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: 240,
            trackHeightOverride: 96,
            globalCanvasHeightScale: EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale
        )

        #expect(landscapeMetrics.trackHeight == regularMetrics.trackHeight)
        #expect(
            abs(
                landscapeMetrics.globalCanvasHeight
                    - regularMetrics.globalCanvasHeight * EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale
            ) < 0.001
        )
        #expect(landscapeMetrics.trackpadHeight > regularMetrics.trackpadHeight)
        #expect(
            landscapeMetrics.trackHeight
                + landscapeMetrics.trackToGlobalCanvasSpacing
                + landscapeMetrics.globalCanvasHeight
                + landscapeMetrics.trackpadHeight
                == 240
        )
    }

    @Test func subtitleSegmentPanelMetricsWithPlaybackWidgetAtTopIdenticalToBottom() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240, isPlaybackWidgetAtTop: true)
        let normalMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240, isPlaybackWidgetAtTop: false)

        #expect(metrics.globalCanvasHeight == normalMetrics.globalCanvasHeight)
        #expect(metrics.trackpadHeight == normalMetrics.trackpadHeight)
        #expect(metrics.trackHeight == normalMetrics.trackHeight)
        #expect(
            metrics.trackHeight
                + metrics.trackToGlobalCanvasSpacing
                + metrics.globalCanvasHeight
                + metrics.trackpadHeight
                == 240
        )
    }

    @Test func phoneTopPlaybackTransportOwnsASeparateLaneAboveTouchWidget() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: 300,
            isPlaybackWidgetAtTop: true,
            reservesPlaybackTransportLane: true
        )

        #expect(
            metrics.playbackTransportLaneHeight
                == TimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight
        )
        #expect(metrics.touchWidgetHeight == metrics.trackpadHeight - metrics.playbackTransportLaneHeight)
        #expect(
            metrics.trackHeight
                + metrics.trackToGlobalCanvasSpacing
                + metrics.globalCanvasHeight
                + metrics.emoticonCanvasHeight
                + metrics.emoticonOverviewLaneHeight
                + metrics.trackpadHeight
                == 300
        )
    }

    /// Owner (build 36 revision, "하단 로그를 원래 있던 메뉴 부분 가운데 아래로
    /// 이동"): the status log is back in the bottom-menu band it originally
    /// lived in — horizontally centered and sitting on the band's bottom edge.
    /// Build 36's negative anchor (the strip floating above the band, on the
    /// touch widget) is the placement this replaces.
    @Test func statusLogStripLandsCenteredAtTheBottomMenuBandBottom() throws {
        let size = CGSize(width: 1_366, height: 1_024)
        let layout = EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: size,
            hasTopBanner: false,
            layoutPreference: nil
        )
        let specs = layout.specs
        let segments = try #require(specs.first { $0.kind == .subtitleSegments }).frame
        let bottomMenu = try #require(specs.first { $0.kind == .bottomMenu }).frame

        // The band the bar measures itself against: one shared boundary, no gap.
        #expect(abs(bottomMenu.minY - segments.maxY) < 0.001)

        let statusLayout = BottomMenuStatusPresentation.padFooterLayout
        let stripHeight = BottomMenuStatusPresentation.touchWidgetStripHeight(
            layout: statusLayout
        )
        // Transport in its bottom resting lane, i.e. lifted so its lower rim
        // stops short of the band's bottom edge.
        let stripCenterY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
            layout: statusLayout,
            bandHeight: bottomMenu.height,
            transportTopY: -20,
            transportBottomY: 23
        )
        let stripWidth = BottomMenuStatusPresentation.touchWidgetStripWidth(
            bandWidth: bottomMenu.width
        )
        let stripCenterX = BottomMenuStatusPresentation.touchWidgetStripCenterX(
            bandWidth: bottomMenu.width
        )
        let strip = CGRect(
            x: bottomMenu.minX + stripCenterX - stripWidth / 2,
            y: bottomMenu.minY + stripCenterY - stripHeight / 2,
            width: stripWidth,
            height: stripHeight
        )

        // Fully inside the footer band, never back up on the touch widget.
        #expect(bottomMenu.contains(strip))
        #expect(!strip.intersects(segments))
        #expect(
            strip.maxY
                == bottomMenu.maxY - BottomMenuStatusPresentation.touchWidgetStripBottomGap
        )
        // Centered in the band, and below the menu row's own center anchor.
        #expect(abs(strip.midX - bottomMenu.midX) < 0.001)
        #expect(strip.midY > bottomMenu.midY)
    }

}
