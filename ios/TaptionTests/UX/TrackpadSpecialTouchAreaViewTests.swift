import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct TrackpadSpecialTouchAreaViewTests {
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
        // LAYDRG1205: a held clip body reorders in place, so the Clip Edit
        // entry button is gone and the row keeps only the transition button.
        #expect(!source.contains("button.trackpad.clip_reorder.begin"))
        #expect(source.contains("button.trackpad.clip_transition.edit"))
        #expect(!source.contains("rectangle.2.swap"))
        #expect(!source.contains("clipEditModeGlyph"))
        #expect(source.contains("Image(systemName: \"slider.horizontal.3\")"))
        #expect(!source.contains("diagnosticsAction: \"clip_reorder_begin\""))
        #expect(!source.contains("onBeginClipReorderMode"))
        #expect(!source.contains("button.trackpad.clip_reorder.cancel"))
        #expect(!source.contains("button.trackpad.clip_reorder.confirm"))
        #expect(!source.contains("isClipReorderModeActive"))
    }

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
}
