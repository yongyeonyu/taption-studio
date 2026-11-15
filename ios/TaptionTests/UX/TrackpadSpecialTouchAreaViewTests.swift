import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct TrackpadSpecialTouchAreaViewTests {
    @Test func historyButtonsUseOneExtendedRowAndExactUndoBadgeValue() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("rows.count + (showsHistoryRow ? 2 : 1)"))
        #expect(source.contains("if showsHistoryRow {"))
        #expect(source.contains("historyControlRow(rowHeight: rowHeight)"))
        #expect(source.contains("button.trackpad.history.undo"))
        #expect(source.contains("button.trackpad.history.redo"))
        #expect(source.contains("badgeCount > 99 ? \"99+\""))
        #expect(source.contains("AppUIStrings.undoAvailableCountAccessibilityValue"))
        #expect(source.contains("palette.destructiveAccent"))
    }

    /// IPHNUX1107 (owner 2026-11-08): iPhone undo/redo live in the top bar only.
    @Test func iPhoneKeyColumnDropsTheHistoryRowAndTheTopBarCarriesIt() throws {
        let releaseRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/UI/Release")
        let read: (String) throws -> String = {
            try String(contentsOf: releaseRoot.appendingPathComponent($0), encoding: .utf8)
        }
        let flag = "showsHistoryRow: UIDevice.current.userInterfaceIdiom != .phone"
        let panels = try read("VideoTimelinePanels.swift")
        let landscape = try read("TimelineLandscapeEditingFrameControls.swift")
        let specialAreaCalls = panels.components(separatedBy: "TrackpadSpecialTouchAreaView(").count - 1
            + landscape.components(separatedBy: "TrackpadSpecialTouchAreaView(").count - 1
        let flaggedCalls = panels.components(separatedBy: flag).count - 1
            + landscape.components(separatedBy: flag).count - 1
        #expect(specialAreaCalls == 3)
        #expect(flaggedCalls == specialAreaCalls)
        let topBar = try read("Phone/PhoneEditorTopBarView.swift")
        #expect(topBar.contains(".helpCoreTutorialAnchor(.specialUndo)"))
        #expect(topBar.contains(".helpCoreTutorialAnchor(.specialRedo)"))
    }

    @Test func redZoomButtonUsesCenteredTextWithoutTriangleDecoration() throws {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/UI/Release")
        let controlSource = try String(
            contentsOf: sourceRoot.appendingPathComponent("TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )
        let callSiteSource = try [
            "VideoTimelinePanels.swift",
            "TimelineLandscapeEditingFrameControls.swift"
        ].map {
            try String(
                contentsOf: sourceRoot.appendingPathComponent($0),
                encoding: .utf8
            )
        }.joined(separator: "\n")

        #expect(!controlSource.contains("showsRoundedTriangle"))
        #expect(!controlSource.contains("SegmentRoundedTriangle"))
        #expect(callSiteSource.components(separatedBy: "button.trackpad.one_frame_scale").count == 3)
        #expect(!callSiteSource.contains("showsRoundedTriangle"))
    }

    @Test func expressionPickerProvidesTwentyFiveDistinctShortLabels() {
        let titles = (1...25).map {
            AppUIStrings.speakerAvatarExpressionTitleSource(for: $0)
        }
        #expect(titles.count == 25)
        #expect(Set(titles).count == 25)
        #expect(titles.allSatisfy { !$0.isEmpty })
    }

    @Test func playbackActionsRequireLoadedVideo() {
        #expect(TrackpadScriptAction.playback.requiresLoadedVideo)
        #expect(TrackpadScriptAction.repeatPlayback.requiresLoadedVideo)
        #expect(TrackpadScriptAction.speakerAvatarExpression.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.previous.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.next.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.backspace.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.space.requiresLoadedVideo)

        #expect(!TrackpadScriptAction.playback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: false,
            preservesKeyboardOnPress: false
        ))
        #expect(TrackpadScriptAction.playback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: true,
            preservesKeyboardOnPress: false
        ))
        #expect(!TrackpadScriptAction.repeatPlayback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: false,
            preservesKeyboardOnPress: false
        ))
    }

    @Test func avatarExpressionTargetRequiresASelectedSegmentWithACharacter() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "Selected avatar",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )

        #expect(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [segment],
            selectedSubtitleID: nil,
            settings: settings
        )?.segment.id == nil)

        let target = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [segment],
            selectedSubtitleID: segment.id,
            settings: settings
        ))
        #expect(target.segment.id == segment.id)
        #expect(target.lineIndex == 0)
        #expect(target.character == SpeakerAvatarBuiltInPacks.defaultCharacter)
        #expect(target.hasExpressions)
        #expect(SpeakerAvatarFrameToken.parse(target.representativeToken)?.selection.tile == 1)
        #expect(SpeakerAvatarFrameToken.parse(target.representativeToken)?.selection.pack == .talking)
    }

    @Test func staticAvatarTargetDisablesExpressionPicker() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "trackpad-static-\(UUID().uuidString)",
            versionID: "1",
            isImported: true
        )
        SpeakerAvatarPackCapabilityRegistry.shared.register(SpeakerAvatarPackManifest(
            character: character,
            displayName: "Static",
            category: .character,
            talkingTiles: [1],
            expressionTiles: []
        ))
        defer { SpeakerAvatarPackCapabilityRegistry.shared.unregister(character) }
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerAvatarCharacter(character, for: 0)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "Static avatar",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )

        let target = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [segment],
            selectedSubtitleID: segment.id,
            settings: settings
        ))

        #expect(!target.hasExpressions)
    }

    @Test func activeSubtitleWinsOverAStaleSelectedAvatarTarget() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        let selected = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Selected",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )
        let active = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "Active",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )

        let target = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [selected, active],
            selectedSubtitleID: selected.id,
            activeSubtitleID: active.id,
            settings: settings
        ))

        #expect(target.segment.id == active.id)
    }

    @Test func openExpressionPickerIdentityChangesWithSavedAvatarAppearance() throws {
        var original = SubtitleStyleSettings.desktopDefault
        original.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "Saved appearance",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )
        let originalTarget = try #require(
            TrackpadSpeakerAvatarTargetResolver.resolve(
                subtitles: [segment],
                selectedSubtitleID: segment.id,
                settings: original
            )
        )

        var saved = original
        saved.setSpeakerAvatarCropMode(.original, for: 0)
        saved.setSpeakerAvatarBackgroundColorHex("#123456", for: 0)
        saved.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dotted,
                colorHex: "#FEDCBA",
                width: 8
            ),
            for: 0
        )
        let savedTarget = try #require(
            TrackpadSpeakerAvatarTargetResolver.resolve(
                subtitles: [segment],
                selectedSubtitleID: segment.id,
                settings: saved
            )
        )

        #expect(originalTarget.segment.id == savedTarget.segment.id)
        #expect(originalTarget.presentationID != savedTarget.presentationID)
        #expect(savedTarget.presentationID.cropMode == SpeakerAvatarCropMode.original.rawValue)
        #expect(savedTarget.presentationID.backgroundColorHex == "#123456")
        #expect(savedTarget.presentationID.borderLineStyle == "dotted")
        #expect(savedTarget.presentationID.borderWidth == 8)
        #expect(savedTarget.presentationID.borderColorHex == "#FEDCBA")

        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )
        #expect(source.contains(".id(speakerAvatarTarget.presentationID)"))
        #expect(!source.contains("Timer"))
    }

    @Test func gapOrMissingActiveSubtitleFallsBackToSelectedAvatarTarget() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        let selected = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Selected",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )
        let gap = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "",
            isGap: true
        )

        let gapFallback = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [selected, gap],
            selectedSubtitleID: selected.id,
            activeSubtitleID: gap.id,
            settings: settings
        ))
        #expect(gapFallback.segment.id == selected.id)

        let missingFallback = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: [selected],
            selectedSubtitleID: selected.id,
            activeSubtitleID: UUID(),
            settings: settings
        ))
        #expect(missingFallback.segment.id == selected.id)
    }

    @Test func expressionPickerUsesWideFiveByFiveGridBesideTheTouchWidget() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )
        let pickerSource = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SpeakerAvatarQuickPickerView.swift"),
            encoding: .utf8
        )

        // The popover arrow edge and the 448 minimum width were replaced when the
        // picker moved into the app popup menu: the card width (496) and the
        // picker's own ideal width (456) now own the wide five-by-five layout.
        #expect(source.contains("cardWidth: 496"))
        #expect(pickerSource.contains("private var expressionTileSize: CGFloat { 76 }"))
        #expect(pickerSource.contains("idealWidth: expressionOnly ? 456 : 360"))
        #expect(pickerSource.contains("selectedPack == .expression && !expressionOnly"))
    }

    @Test func keyboardNavigationCanStillPreserveEditingFocus() {
        #expect(TrackpadScriptAction.previous.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(TrackpadScriptAction.cursorLeft.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(TrackpadScriptAction.backspace.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(!TrackpadScriptAction.restart.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: true,
            preservesKeyboardOnPress: false
        ))
    }

    @Test func avatarExpressionButtonLocalizesItsLabelAndExposesDisabledState() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("@Environment(\\.appUILocalization)"))
        // Every special button, the avatar one included, now localizes its label.
        #expect(source.contains("let accessibilityLabel = appUILocalization.text(descriptor.accessibilityLabel)"))
        #expect(source.components(separatedBy: ".disabled(!enabled)").count - 1 == 2)
    }

    @Test func clipReorderAndTransitionEditOccupyTheLastTwoColumnRow() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("let rowCount = max(rows.count + (showsHistoryRow ? 2 : 1), 1)"))
        #expect(source.contains("clipReorderControlRow(rowHeight: rowHeight)"))
        #expect(source.contains("button.trackpad.clip_reorder.begin"))
        #expect(source.contains("button.trackpad.clip_transition.edit"))
        #expect(!source.contains("rectangle.2.swap"))
        #expect(source.contains("Image(systemName: \"film\")"))
        #expect(source.contains("Image(systemName: \"pencil\")"))
        #expect(source.contains("ZStack(alignment: .bottomTrailing)"))
        #expect(source.contains(".frame(width: 20, height: 20)"))
        #expect(source.contains("Image(systemName: \"slider.horizontal.3\")"))
        #expect(source.contains("diagnosticsAction: \"clip_reorder_begin\""))
        #expect(source.contains("action: onBeginClipReorderMode"))
        #expect(!source.contains("button.trackpad.clip_reorder.cancel"))
        #expect(!source.contains("button.trackpad.clip_reorder.confirm"))
        #expect(source.contains("&& !isClipReorderModeActive"))
    }

    @Test func clipReorderUsesTheBuild132TouchpadSurfaceInEveryComposition() throws {
        let releaseDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/UI/Release")
        let standardSource = try String(
            contentsOf: releaseDirectory.appendingPathComponent("VideoTimelinePanels.swift"),
            encoding: .utf8
        )
        let landscapeControlsSource = try String(
            contentsOf: releaseDirectory.appendingPathComponent(
                "TimelineLandscapeEditingFrameControls.swift"
            ),
            encoding: .utf8
        )
        let landscapeFrameSource = try String(
            contentsOf: releaseDirectory.appendingPathComponent(
                "Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
            ),
            encoding: .utf8
        )
        let editorCanvasSource = try String(
            contentsOf: releaseDirectory.appendingPathComponent("EditorCanvasView.swift"),
            encoding: .utf8
        )
        let multiFingerHistorySource = try String(
            contentsOf: releaseDirectory.appendingPathComponent(
                "EditorMultiFingerUndoRedoGestureLayer.swift"
            ),
            encoding: .utf8
        )
        let contentViewSource = try String(
            contentsOf: releaseDirectory
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("ContentView.swift"),
            encoding: .utf8
        )
        let touchpadSource = try String(
            contentsOf: releaseDirectory.appendingPathComponent(
                "Features/ClipReorderMode/ClipReorderThumbnailProvider.swift"
            ),
            encoding: .utf8
        )

        for source in [standardSource, landscapeControlsSource] {
            #expect(source.contains("ClipReorderTouchpadView("))
            #expect(source.contains("filmstripTopInset:"))
            #expect(source.contains(".allowsHitTesting(!context.clipReorderModePresentation.isActive)"))
            #expect(source.contains("return .popupPresented"))
            #expect(source.contains("onSelect: callbacks.onSelectNLEClipReorderThumbnail"))
            #expect(source.contains("onReset: callbacks.onResetNLEClipReorderMode"))
            #expect(source.contains(
                "onDelete: callbacks.onDeleteSelectedNLEClipInReorderMode"
            ))
            #expect(source.contains("onCancel: callbacks.onCancelNLEClipReorderMode"))
            #expect(source.contains("onConfirm: callbacks.onConfirmNLEClipReorderMode"))
            #expect(source.contains("canUndo: context.canUndoSubtitleEdit"))
            #expect(source.contains(
                "onUndo: { _ = callbacks.onTrackpadHistoryAction(.undo) }"
            ))
            #expect(source.contains("canRedo: context.canRedoSubtitleEdit"))
            #expect(source.contains(
                "onRedo: { _ = callbacks.onTrackpadHistoryAction(.redo) }"
            ))
        }
        #expect(!editorCanvasSource.contains("ClipReorderModalView("))
        #expect(!editorCanvasSource.contains("ClipReorderTouchpadView("))
        #expect(editorCanvasSource.contains("EditorMultiFingerUndoRedoGestureLayer("))
        #expect(editorCanvasSource.contains("isEnabled: !isAppModalInputBlocked"))
        #expect(multiFingerHistorySource.contains("numberOfTouchesRequired = touchCount"))
        #expect(multiFingerHistorySource.contains(
            "TimelineTrackpadGesturePolicy.historyAction("
        ))
        #expect(contentViewSource.contains(
            "@State private var clipReorderModeCoordinator: ClipReorderModeCoordinator"
        ))
        #expect(!contentViewSource.contains(
            "@StateObject private var clipReorderModeCoordinator"
        ))
        #expect(contentViewSource.contains(
            ".environmentObject(clipReorderModeCoordinator)"
        ))
        #expect(touchpadSource.contains("struct ClipReorderTouchpadView: View"))
        #expect(touchpadSource.contains(
            "@EnvironmentObject private var clipReorderModeCoordinator"
        ))
        #expect(touchpadSource.contains("ZStack(alignment: .bottom)"))
        #expect(touchpadSource.contains("var filmstripTopInset: CGFloat = 0"))
        #expect(standardSource.contains("ClipReorderTouchpadLayout.presentationHeight("))
        #expect(!touchpadSource.contains(".offset(y: proxy.size.height - presentationHeight)"))
        #expect(touchpadSource.contains(".padding(.top, layout.topInset)"))
        #expect(touchpadSource.contains(
            "ClipReorderDragActivationPolicy.reachesPromotionThreshold("
        ))
        #expect(touchpadSource.contains("static let promotionDistance: CGFloat = 8"))
        #expect(touchpadSource.contains("DragGesture(\n            minimumDistance: 0"))
        #expect(!touchpadSource.contains("minimumPressDuration: 0.5"))
        #expect(!touchpadSource.contains(".exclusively(before: SpatialTapGesture())"))
        #expect(!touchpadSource.contains(".sequenced("))
        #expect(touchpadSource.contains("endDragIfNeeded(selectAfterDrop: false)"))
        #expect(!touchpadSource.contains("selectionScrollSuppressionClipID"))
        #expect(!touchpadSource.contains("touchDownSelectionGesture(for: descriptor)"))
        #expect(touchpadSource.contains("selectFromTap(descriptor.id)"))
        #expect(touchpadSource.contains("TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity("))
        #expect(touchpadSource.contains("requestScroll(to: descriptor.id, anchor: .center)"))
        #expect(touchpadSource.contains(".scrollPosition($filmstripScrollPosition)"))
        #expect(touchpadSource.contains(".onScrollGeometryChange("))
        #expect(!touchpadSource.contains("filmstripPanSurface"))
        #expect(touchpadSource.contains("filmstripSeekBar"))
        #expect(touchpadSource.contains("descriptor.subtitleRows"))
        #expect(touchpadSource.contains("ClipEditSubtitleViewport("))
        #expect(standardSource.contains(
            "&& !context.clipReorderModePresentation.isActive"
        ))
        #expect(standardSource.contains("filmstripTopInset: 0"))
        #expect(standardSource.contains("let clipReorderOverlayHeight ="))
        #expect(standardSource.contains("clipReorderTouchpadArea("))
        #expect(standardSource.contains(
            "context.editorUIMode != .landscapeEditing"
        ))
        #expect(standardSource.contains("totalWidth: timelineContentWidth\n                        )"))
        #expect(!standardSource.contains("showsControlColumn: !usesLandscapeEditingControlColumn\n                        )"))
        #expect(standardSource.contains("height: proxy.size.height"))
        #expect(standardSource.contains("alignment: putsTouchWidgetAboveTimeline ? .top : .bottom"))
        #expect(touchpadSource.contains(
            "footer(moveAvailability: moveAvailability, isCompact: isCompact)\n                        .padding(.horizontal, horizontalPadding)"
        ))
        #expect(!touchpadSource.contains(
            "}\n                .padding(.horizontal, horizontalPadding)\n                .padding(.bottom, 12)"
        ))
        #expect(touchpadSource.contains("ClipEditHorizontalPanLane("))
        #expect(touchpadSource.contains(
            "accessibilityIdentifier(\"trackpad.clip_edit.horizontal_pan.\\(clipID)\")"
        ))
        #expect(touchpadSource.contains("onScrollVisibilityChange"))
        #expect(touchpadSource.contains("ClipReorderThumbnailDecodeLimiter(limit: 3)"))
        #expect(touchpadSource.contains("title: AppUIStrings.clipReorderResetTitle"))
        #expect(touchpadSource.contains(
            "enabled: presentation.hasChanges && draggedClipID == nil"
        ))
        #expect(touchpadSource.contains("historyButton("))
        #expect(touchpadSource.contains(
            "accessibilityID: \"button.trackpad.clip_edit.undo\""
        ))
        #expect(touchpadSource.contains(
            "accessibilityID: \"button.trackpad.clip_edit.redo\""
        ))
        let resetButton = try #require(touchpadSource.range(
            of: "title: AppUIStrings.clipReorderResetTitle"
        ))
        let undoButton = try #require(touchpadSource.range(
            of: "accessibilityID: \"button.trackpad.clip_edit.undo\""
        ))
        let redoButton = try #require(touchpadSource.range(
            of: "accessibilityID: \"button.trackpad.clip_edit.redo\""
        ))
        #expect(resetButton.lowerBound < undoButton.lowerBound)
        #expect(undoButton.lowerBound < redoButton.lowerBound)
        #expect(touchpadSource.contains(".allowsHitTesting(maximumOffsetX > 0)"))
        #expect(touchpadSource.contains(".accessibilityHidden(maximumOffsetX <= 0)"))
        #expect(touchpadSource.contains(".overlay(alignment: .bottomTrailing)"))
        #expect(touchpadSource.contains(".opacity(0.5)"))
        #expect(touchpadSource.contains("accessibilityIdentifier(\"widget.trackpad.clip_reorder\")"))
        #expect(touchpadSource.contains(".interpolation(.high)"))
        #expect(touchpadSource.contains("NSCache<NSString, UIImage>()"))
        #expect(touchpadSource.contains("func cachedImage("))
        #expect(touchpadSource.contains("liftedThumbnail("))
        #expect(touchpadSource.contains(".opacity(isDragging ? 0 : 1)"))
        #expect(!touchpadSource.contains("accentPrimary.opacity(0.76)"))
        #expect(landscapeFrameSource.contains(
            "if !timelineContext.clipReorderModePresentation.isActive"
        ))
        #expect(landscapeControlsSource.components(
            separatedBy: ".accessibilityHidden(context.clipReorderModePresentation.isActive)"
        ).count == 4)
        #expect(landscapeControlsSource.components(
            separatedBy: ".opacity(context.clipReorderModePresentation.isActive ? 0 : 1)"
        ).count == 3)
    }

    @Test func clipEditSubtitleListAndInvisiblePanLaneKeepTheirInputContracts() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift"
                ),
            encoding: .utf8
        )
        let subtitleStart = try #require(source.range(
            of: "private struct ClipEditSubtitleViewport: View"
        ))
        let laneStart = try #require(source.range(
            of: "private struct ClipEditHorizontalPanLane: View"
        ))
        let laneEnd = try #require(source.range(
            of: "nonisolated enum ClipReorderDragActivationPolicy"
        ))
        let liftedStart = try #require(source.range(
            of: "private func liftedThumbnail("
        ))
        let liftedEnd = try #require(source.range(
            of: "private func thumbnailArtwork("
        ))
        let subtitleSource = String(source[subtitleStart.lowerBound..<laneStart.lowerBound])
        let laneSource = String(source[laneStart.lowerBound..<laneEnd.lowerBound])
        let liftedSource = String(source[liftedStart.lowerBound..<liftedEnd.lowerBound])

        #expect(subtitleSource.contains("ScrollView(.vertical"))
        #expect(!subtitleSource.contains(".scrollPosition("))
        #expect(!subtitleSource.contains("DragGesture("))
        #expect(!subtitleSource.contains("scrollTo("))
        #expect(subtitleSource.contains("onSelect(subtitleID)"))
        #expect(!subtitleSource.contains("prefix(3)"))
        #expect(source.contains("isMoveEnabled = false"))
        #expect(source.contains("guard isMoveEnabled else"))
        #expect(source.contains("button.trackpad.clip_edit.move_toggle"))

        #expect(laneSource.contains("Color.clear"))
        #expect(!laneSource.contains(".fill("))
        #expect(!laneSource.contains(".stroke("))
        #expect(laneSource.contains(".contentShape(Rectangle())"))
        #expect(laneSource.contains("DragGesture(minimumDistance: 0, coordinateSpace: .global)"))
        #expect(laneSource.contains("ClipEditPanAxisPolicy.lockedAxis("))
        #expect(laneSource.contains("ClipEditPanEvent("))
        #expect(laneSource.contains("onHorizontalPan(nil)"))
        #expect(laneSource.contains(
            "accessibilityIdentifier(\"trackpad.clip_edit.horizontal_pan.\\(clipID)\")"
        ))
        #expect(source.contains("static let horizontalPanLaneHeight: CGFloat = 20"))
        #expect(source.contains("static let compactFooterHeight: CGFloat = 92"))
        #expect(source.contains("VStack(spacing: 4)"))
        #expect(source.contains("selectionControls(moveAvailability: moveAvailability, compact: true)"))
        #expect(source.contains("mutationControls(compact: true)"))
        #expect(source.components(
            separatedBy: ".frame(height: horizontalPanLaneHeight)"
        ).count == 3)

        #expect(liftedSource.contains("slotWidth: CGFloat"))
        #expect(liftedSource.contains("ClipEditSubtitleViewport("))
        #expect(liftedSource.contains("rows: descriptor.subtitleRows"))
        #expect(!liftedSource.contains("prefix(3)"))
        #expect(!liftedSource.contains(".scaleEffect("))
        #expect(source.contains("ClipReorderCardSlotLayoutPolicy.resolve("))
        #expect(source.components(separatedBy: "slotWidth: cardLayout.slotWidth").count == 3)
        #expect(source.contains(".scrollDisabled(true)"))
        #expect(source.contains("ClipReorderFilmstripSeekGeometryPreferenceKey"))
        #expect(source.contains("filmstripSeekGeometry"))
        #expect(source.contains(
            "ClipReorderFilmstripSeekPolicy.translatedContentOffset("
        ))
        #expect(!source.contains(
            "setFilmstripOffset(horizontalPanStartOffsetX - translationX)"
        ))
        #expect(source.contains("horizontalPanOwnerClipID == clipID"))
        #expect(source.contains("horizontalPanOwnerClipID != clipID"))
        #expect(source.contains("resetHorizontalPanOwner()"))
        #expect(source.components(separatedBy: ".onDisappear(perform: resetPanState)").count == 2)
        #expect(!source.contains("filmstripPanGesture"))
        #expect(source.contains(".accessibilityElement(children: .contain)"))
        #expect(!source.contains(".accessibilityElement(children: .ignore)"))
    }

    @Test func onlyFourSpecialButtonVisualsAreTenPercentLarger() throws {
        #expect(TrackpadSpecialTouchAreaStyle.enlargedGlyphScale == 1.1)
        for action in [
            TrackpadScriptAction.playback,
            .repeatPlayback,
            .tabTiming,
            .speakerAvatarExpression
        ] {
            #expect(TrackpadSpecialTouchAreaStyle.visualScale(for: action) == 1.1)
        }
        for action in [
            TrackpadScriptAction.previous,
            .next,
            .cursorLeft,
            .cursorRight,
            .backspace,
            .space,
            .restart,
            .recordToggle
        ] {
            #expect(TrackpadSpecialTouchAreaStyle.visualScale(for: action) == 1)
        }
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        #expect(source.contains("static let enlargedGlyphScale: CGFloat = 1.1"))
        #expect(source.contains(
            ".scaleEffect(TrackpadSpecialTouchAreaStyle.visualScale(for: descriptor.action))"
        ))
        #expect(!source.contains("TrackpadSpecialTouchAreaStyle.glyphScale"))
    }

    @Test func clipReorderThumbnailDecodeMatchesTheRenderedPixelBudget() {
        #expect(
            ClipReorderThumbnailRenderPolicy.pixelSize(
                displaySize: CGSize(width: 120, height: 54),
                displayScale: 2
            ) == CGSize(width: 240, height: 104)
        )
        #expect(
            ClipReorderThumbnailRenderPolicy.pixelSize(
                displaySize: CGSize(width: 120, height: 54),
                displayScale: 3
            ) == CGSize(width: 360, height: 160)
        )
        #expect(
            ClipReorderThumbnailRenderPolicy.pixelSize(
                displaySize: CGSize(width: 120, height: 54),
                displayScale: .nan
            ) == CGSize(width: 240, height: 104)
        )
    }

    @Test func clipReorderModeSuppressesOnlyTheTouchWidgetBoundary() {
        #expect(ClipReorderTouchWidgetChromePolicy.showsBoundary(
            isClipReorderModeActive: false
        ))
        #expect(!ClipReorderTouchWidgetChromePolicy.showsBoundary(
            isClipReorderModeActive: true
        ))
        #expect(!ClipReorderTouchWidgetChromePolicy.showsBoundary(
            isClipReorderModeActive: false,
            isOtherwiseHidden: true
        ))
    }
}
