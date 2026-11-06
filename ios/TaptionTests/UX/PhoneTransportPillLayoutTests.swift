import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Phase 2 of the iPhone portrait restructure (owner batch 2026-08-04 #10):
/// the transport folds into ONE floating pill anchored above the timeline
/// stack, the zoom controls move into an inline strip under the timeline, and
/// the iPad lane contract (`transportLiftAdjustment`) stays untouched. These
/// tests pin the anchored pill against every phone portrait fixture used by
/// `EditorWidgetLayoutTests`: the pill never overlaps a timeline lane
/// (waveform or the subtitle-segments panel) nor the tab bar.
struct PhoneTransportPillLayoutTests {
    @Test func commonPhoneWidthsKeepNineUnchangedButtonsOnOneRow() throws {
        for width: CGFloat in [375, 390, 393, 430, 480] {
            let size = PhoneTransportPillPlacement.compactTransportButtonSize
            let geometry = PhoneTransportPillPlacement.compactGeometry(containerWidth: width)
            let buttons = PhoneTransportButtonFlowLayoutPolicy.arrange(
                buttonCount: 9,
                buttonSize: CGSize(width: size, height: size),
                spacing: geometry.buttonSpacing,
                availableWidth: min(geometry.intrinsicWidth, width - geometry.barInset * 2)
                    - (geometry.innerPadding + geometry.outerPadding) * 2
            )
            #expect(buttons.frames.count == 9)
            #expect(buttons.frames.allSatisfy { $0.minY == 0 && $0.width == size })
            #expect(buttons.size.width + (geometry.innerPadding + geometry.outerPadding
                + geometry.barInset) * 2 <= width + 0.001)
        }
    }

    @Test func narrowTransportKeepsEveryButtonWholeAndInActionOrder() {
        let buttons = PhoneTransportButtonFlowLayoutPolicy.arrange(
            buttonCount: 9, buttonSize: CGSize(width: 44, height: 44),
            spacing: 4, availableWidth: 280
        )
        #expect(buttons.size == CGSize(width: 280, height: 92))
        #expect(buttons.frames == [
            CGRect(x: 22, y: 0, width: 44, height: 44),
            CGRect(x: 70, y: 0, width: 44, height: 44),
            CGRect(x: 118, y: 0, width: 44, height: 44),
            CGRect(x: 166, y: 0, width: 44, height: 44),
            CGRect(x: 214, y: 0, width: 44, height: 44),
            CGRect(x: 46, y: 48, width: 44, height: 44),
            CGRect(x: 94, y: 48, width: 44, height: 44),
            CGRect(x: 142, y: 48, width: 44, height: 44),
            CGRect(x: 190, y: 48, width: 44, height: 44)
        ])
    }

    @Test func wideTransportRetainsItsSingleRowAndNarrowWidthsNeverShrinkButtons() {
        let size = CGSize(width: 44, height: 44)
        let wide = PhoneTransportButtonFlowLayoutPolicy.arrange(
            buttonCount: 9, buttonSize: size, spacing: 4, availableWidth: 600
        )
        #expect(wide.size == CGSize(width: 428, height: 44))
        #expect(wide.frames.map(\.minX) == [0, 48, 96, 144, 192, 240, 288, 336, 384])
        for width: CGFloat in [224, 280, 320, 348, 375, 390, 430] {
            let arrangement = PhoneTransportButtonFlowLayoutPolicy.arrange(
                buttonCount: 9, buttonSize: size, spacing: 4, availableWidth: width
            )
            #expect(arrangement.frames.count == 9)
            for (index, frame) in arrangement.frames.enumerated() {
                #expect(frame.size == size)
                #expect(CGRect(origin: .zero, size: arrangement.size).contains(frame))
                #expect(!arrangement.frames.dropFirst(index + 1).contains { frame.intersects($0) })
            }
        }
    }

    /// Same fixture set as `phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures`.
    private static let phonePortraitFixtures = [
        CGSize(width: 320, height: 568),
        CGSize(width: 360, height: 780),
        CGSize(width: 393, height: 852),
        CGSize(width: 430, height: 932)
    ]

    private func frames(
        for size: CGSize
    ) throws -> (waveform: CGRect, segments: CGRect, bottomMenu: CGRect, video: CGRect) {
        let specs = EditorWidgetLayoutBuilder.specs(for: size, keyboardFocused: false)
        return (
            waveform: try #require(specs.first { $0.kind == .waveform }?.frame),
            segments: try #require(specs.first { $0.kind == .subtitleSegments }?.frame),
            bottomMenu: try #require(specs.first { $0.kind == .bottomMenu }?.frame),
            video: try #require(specs.first { $0.kind == .videoPlayer }?.frame)
        )
    }

    @Test func pillNeverOverlapsTimelineLanesOrTabBarAcrossPhoneFixtures() throws {
        for size in Self.phonePortraitFixtures {
            let layout = try frames(for: size)
            let pillFrame = try #require(
                PhoneTransportPillPlacement.compactPillFrame(
                    waveformFrame: layout.waveform,
                    bottomMenuFrame: layout.bottomMenu
                ),
                "anchored pill must be viable at \(size)"
            )

            // Anchored ABOVE the timeline: never over the waveform lane, the
            // subtitle-segments panel (track, global canvas, zoom strip lane,
            // touch widget) nor the tab bar.
            #expect(!pillFrame.intersects(layout.waveform), "waveform overlap at \(size)")
            #expect(!pillFrame.intersects(layout.segments), "segments overlap at \(size)")
            #expect(!pillFrame.intersects(layout.bottomMenu), "tab bar overlap at \(size)")

            // Exact anchor: pill bottom clears the timeline top by the gap.
            #expect(
                abs(pillFrame.maxY - (layout.waveform.minY - PhoneTransportPillPlacement.gapAboveTimeline)) < 0.001
            )
            // And it stays on the canvas.
            #expect(pillFrame.minY >= 0)
            #expect(pillFrame.minX >= 0)
            #expect(pillFrame.maxX <= size.width + 0.001)
        }
    }

    @Test func transportLiftReproducesTheAnchoredPillBottom() throws {
        for size in Self.phonePortraitFixtures {
            let layout = try frames(for: size)
            let pillFrame = try #require(
                PhoneTransportPillPlacement.compactPillFrame(
                    waveformFrame: layout.waveform,
                    bottomMenuFrame: layout.bottomMenu
                )
            )
            let lift = try #require(
                PhoneTransportPillPlacement.transportLift(
                    waveformFrame: layout.waveform,
                    bottomMenuFrame: layout.bottomMenu
                )
            )
            // The bar renders the pill's visible bottom at
            // (bar bottom - content inset - transport outer padding) - lift;
            // that must land exactly on the anchored pill frame.
            let restingVisiblePillBottomY = layout.bottomMenu.maxY
                - PhoneTransportPillPlacement.barBottomContentInset
                - PhoneTransportPillPlacement.transportChromeOuterPadding
            #expect(abs((restingVisiblePillBottomY - lift) - pillFrame.maxY) < 0.001)
            #expect(lift > 0)
        }
    }

    @Test func anchoredPlacementIsPhoneNonLandscapeOnly() {
        // Phone portrait resolves EditorUIMode == nil (phonePortrait and
        // keyboardFocused base modes), so nil activates the restructure.
        #expect(PhoneTransportPillPlacement.isActive(isPhoneIdiom: true, editorUIMode: nil))
        // Phone landscape keeps the legacy lane math.
        #expect(!PhoneTransportPillPlacement.isActive(isPhoneIdiom: true, editorUIMode: .landscapeNormal))
        #expect(!PhoneTransportPillPlacement.isActive(isPhoneIdiom: true, editorUIMode: .landscapeEditing))
        // iPad is untouched regardless of mode.
        #expect(!PhoneTransportPillPlacement.isActive(isPhoneIdiom: false, editorUIMode: nil))
        #expect(!PhoneTransportPillPlacement.isActive(isPhoneIdiom: false, editorUIMode: .portraitNormal))
    }

    @Test func pillChromeConstantsMatchTheTransportChrome() {
        // 9 transport buttons at the compact phone size inside the batch-9
        // pill chrome (5pt internal vertical padding + 5pt outer padding).
        #expect(PhoneTransportPillPlacement.compactTransportButtonSize == 58 * 0.62)
        #expect(PhoneTransportPillPlacement.compactTransportButtonSpacing == 5 * 0.7)
        #expect(
            PhoneTransportPillPlacement.compactVisiblePillHeight
                == PhoneTransportPillPlacement.compactTransportButtonSize
                    + PhoneTransportPillPlacement.transportChromeVerticalPadding * 2
        )
        #expect(PhoneTransportPillPlacement.barBottomContentInset == 16)
    }

    @Test func unviableLayoutFallsBackToTheLegacyLanePath() {
        // Missing frames: no anchored pill, caller keeps the legacy lanes.
        #expect(PhoneTransportPillPlacement.transportLift(
            waveformFrame: nil,
            bottomMenuFrame: CGRect(x: 0, y: 800, width: 390, height: 42)
        ) == nil)
        #expect(PhoneTransportPillPlacement.transportLift(
            waveformFrame: CGRect(x: 0, y: 300, width: 390, height: 72),
            bottomMenuFrame: nil
        ) == nil)
        // No room above the timeline (waveform hugs the top edge).
        #expect(PhoneTransportPillPlacement.compactPillFrame(
            waveformFrame: CGRect(x: 0, y: 20, width: 390, height: 72),
            bottomMenuFrame: CGRect(x: 0, y: 800, width: 390, height: 42)
        ) == nil)
    }

    // MARK: - inline zoom strip lane

    @Test func zoomStripLaneReservesTouchTargetHeightAndKeepsATouchWidgetRemainder() throws {
        for size in Self.phonePortraitFixtures {
            let layout = try #require(EditorWidgetLayoutBuilder.phonePortraitLayout(for: size))
            let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: layout.segmentsHeight)
            let laneHeight = PhoneTimelineZoomStripPresentation.laneHeight(
                isPhoneIdiom: true,
                editorUIMode: nil,
                showsEmbeddedTouchControls: true,
                putsTouchWidgetAboveTimeline: false,
                trackpadHeight: metrics.touchWidgetHeight
            )
            if laneHeight > 0 {
                #expect(laneHeight == PhoneTimelineZoomStripPresentation.stripLaneHeight)
                #expect(
                    metrics.touchWidgetHeight - laneHeight
                        >= PhoneTimelineZoomStripPresentation.minimumRemainingTouchWidgetHeight
                )
            } else {
                // The strip refuses to starve the touch widget; the zoom row
                // stays in the control column instead.
                #expect(
                    metrics.touchWidgetHeight
                        < PhoneTimelineZoomStripPresentation.stripLaneHeight
                            + PhoneTimelineZoomStripPresentation.minimumRemainingTouchWidgetHeight
                )
            }
        }
    }

    @MainActor
    @Test func zoomStripControlsSatisfyTheSharedMinimumTouchTarget() {
        #expect(
            PhoneTimelineZoomStripPresentation.controlHitTarget
                == TaptionControlMetrics.minimumTouchTargetHeight
        )
        #expect(
            PhoneTimelineZoomStripPresentation.stripLaneHeight
                >= TaptionControlMetrics.minimumTouchTargetHeight
        )
    }

    @Test func zoomStripStaysOffOutsideTheRestructuredPhonePortraitSurface() {
        let tallTrackpad: CGFloat = 400
        // iPad and phone landscape keep the control column zoom row.
        #expect(PhoneTimelineZoomStripPresentation.laneHeight(
            isPhoneIdiom: false,
            editorUIMode: .portraitNormal,
            showsEmbeddedTouchControls: true,
            putsTouchWidgetAboveTimeline: false,
            trackpadHeight: tallTrackpad
        ) == 0)
        #expect(PhoneTimelineZoomStripPresentation.laneHeight(
            isPhoneIdiom: true,
            editorUIMode: .landscapeNormal,
            showsEmbeddedTouchControls: true,
            putsTouchWidgetAboveTimeline: false,
            trackpadHeight: tallTrackpad
        ) == 0)
        // Touch widget above the timeline (portrait editing arrangement) and
        // panels without embedded touch controls keep the strip off too.
        #expect(PhoneTimelineZoomStripPresentation.laneHeight(
            isPhoneIdiom: true,
            editorUIMode: nil,
            showsEmbeddedTouchControls: true,
            putsTouchWidgetAboveTimeline: true,
            trackpadHeight: tallTrackpad
        ) == 0)
        #expect(PhoneTimelineZoomStripPresentation.laneHeight(
            isPhoneIdiom: true,
            editorUIMode: nil,
            showsEmbeddedTouchControls: false,
            putsTouchWidgetAboveTimeline: false,
            trackpadHeight: tallTrackpad
        ) == 0)
    }

    // MARK: - contract scans

    /// The iPad lane math is a frozen contract: the phone branch lives at the
    /// bottom-menu CALL SITE, never inside `transportLiftAdjustment` (whose
    /// bottom-lane zero drives `usesTopPlaybackLane` inference).
    @Test func phoneBranchLivesAtTheCallSiteNotInTheIPadLiftContract() throws {
        let widgetLayout = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+WidgetLayout.swift"
        )
        #expect(!widgetLayout.contains("PhoneTransportPillPlacement"))

        let callSite = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )
        #expect(callSite.contains("PhoneTransportPillPlacement.isActive("))
        #expect(callSite.contains("PhoneTransportPillPlacement.transportLift("))

        // One pill: reposition between lanes is disabled while anchored, and
        // the anchored lift replaces (not augments) the legacy composition.
        let phoneBar = try Self.sourceText(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )
        #expect(phoneBar.contains("guard anchoredPillLift == nil,"))
        #expect(phoneBar.contains("if let anchoredPillLift { return -anchoredPillLift }"))
        #expect(phoneBar.contains("let transportVerticalLift = -transportOffsetY"))
    }

    /// The inline strip reuses the EXISTING zoom actions and accessibility ids
    /// (`button.trackpad.zoom_in` …) and suppresses the control column's zoom
    /// row while mounted, so every id keeps a single live owner.
    @Test func inlineZoomStripKeepsTheTrackpadZoomIdentifiers() throws {
        let panels = try Self.sourceText(
            "Taption/UI/Release/VideoTimelinePanels.swift"
        )
        #expect(panels.contains("private func phoneZoomStrip("))
        #expect(panels.contains("PhoneTimelineZoomStripPresentation.laneHeight("))
        #expect(panels.contains("showsZoomToolbar: !showsPhoneZoomStrip"))
        for identifier in [
            "button.trackpad.zoom_in",
            "button.trackpad.zoom_out",
            "button.trackpad.one_frame_scale",
            "button.trackpad.fit_timeline",
            "toolbar.trackpad.zoom"
        ] {
            #expect(panels.contains(identifier), "\(identifier) left VideoTimelinePanels")
        }
    }

    /// The phone volume corner toggle presents the EXISTING slider overlay;
    /// SystemVolumeBridge stays untouched and the iPad rail keeps mounting
    /// unconditionally.
    @Test func phoneVolumeCornerTogglePresentsTheExistingSliderOverlay() throws {
        let player = try Self.sourceText(
            "Taption/UI/Release/VideoPlayerPanelView.swift"
        )
        #expect(player.contains("button.video_panel.volume_toggle"))
        #expect(player.contains("!isPhone || isPhoneVolumeSliderPresented"))
        #expect(player.contains("TaptionControlMetrics.minimumTouchTargetHeight"))

        let volume = try Self.sourceText(
            "Taption/UI/Release/VideoPlayerPanelVolume.swift"
        )
        // The slider overlay manager and the system bridge are unchanged
        // owners; the toggle only gates the slider's mount.
        #expect(volume.contains("final class SystemVolumeBridge"))
        #expect(volume.contains("VolumeSliderWindowOverlayManager.shared.uninstall(owner: overlayOwnerToken)"))
    }

    private static func sourceText(_ path: String) throws -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosDirectory.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    @Test func keyboardEdgeLiftRestsThePillAboveTheKeyboard() {
        let bar = CGRect(x: 0, y: 790, width: 402, height: 84)
        let lift = PhoneTransportPillPlacement.keyboardEdgeLift(
            bottomMenuFrame: bar,
            containerHeight: 874,
            keyboardHeight: 328
        )
        let pillBottom = bar.maxY - PhoneTransportPillPlacement.barBottomContentInset - lift
        #expect(pillBottom == 874 - 328 - PhoneTransportPillPlacement.keyboardEdgeGap)
    }

    @Test func keyboardLockCountsThePhonePencilEditOnly() {
        typealias P = PhoneTransportPillPlacement
        #expect(P.locksToKeyboardEdge(keyboardHeight: 328, isEditingTimelineSubtitle: false,
                                      isEditingSubtitleEditor: true, isPhoneIdiom: true))
        #expect(P.locksToKeyboardEdge(keyboardHeight: 328, isEditingTimelineSubtitle: true,
                                      isEditingSubtitleEditor: false, isPhoneIdiom: false))
        // iPad keeps its timeline-only condition.
        #expect(!P.locksToKeyboardEdge(keyboardHeight: 328, isEditingTimelineSubtitle: false,
                                       isEditingSubtitleEditor: true, isPhoneIdiom: false))
        // A hardware-keyboard accessory bar is not an on-screen keyboard.
        #expect(!P.locksToKeyboardEdge(keyboardHeight: 60, isEditingTimelineSubtitle: true,
                                       isEditingSubtitleEditor: true, isPhoneIdiom: true))
    }

    @Test func keyboardEdgeLiftIsPhonePortraitOnly() {
        typealias P = PhoneTransportPillPlacement
        #expect(P.usesKeyboardEdgeLift(locksToKeyboardEdge: true, isPhoneIdiom: true, editorUIMode: nil))
        #expect(!P.usesKeyboardEdgeLift(locksToKeyboardEdge: true, isPhoneIdiom: true, editorUIMode: .landscapeNormal))
        #expect(!P.usesKeyboardEdgeLift(locksToKeyboardEdge: true, isPhoneIdiom: true, editorUIMode: .landscapeEditing))
        #expect(!P.usesKeyboardEdgeLift(locksToKeyboardEdge: true, isPhoneIdiom: false, editorUIMode: nil))
        #expect(!P.usesKeyboardEdgeLift(locksToKeyboardEdge: false, isPhoneIdiom: true, editorUIMode: nil))
    }

    @Test func keyboardLockedPillKeepsUndoAndWiresIt() throws {
        #expect(PhoneTransportCompactActions.buttonCount(isExpanded: false, keepsUndo: true)
            == PhoneTransportCompactActions.buttonCount(isExpanded: false) + 1)
        let bar = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        #expect(bar.contains("keepsUndo: locksPlaybackTransportToKeyboardEdge"))
        #expect(bar.contains("onUndo: locksPlaybackTransportToKeyboardEdge ? onUndo : nil"))
    }

    @Test func exportCardSharesTheOpenFilesWidthRule() throws {
        let export = try Self.sourceText("Taption/UI/Release/SubtitleStylePanelView+Export.swift")
        #expect(export.contains("ProjectMenuPopupPlacement.cardWidth(containerWidth: proxy.size.width)"))
        #expect(!export.contains("horizontalSizeClass"))
        // Non-Max iPhone landscape (≥ 520 pt) keeps the 300 pt card.
        #expect(ProjectMenuPopupPlacement.cardWidth(containerWidth: 852) == ProjectMenuPopupPlacement.cardWidth)
    }
}
