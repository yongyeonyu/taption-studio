import Foundation
import Testing

/// Owner 2026-07-25 transport changes:
/// 1. The pencil (edit-mode toggle) sits immediately RIGHT of the play button
///    in the shared transport row — which serves both the normal-mode bottom
///    bar and the landscape edit-mode playback frame.
/// 2. A long-press mode eraser sits immediately right of the scissors and only
///    WIRES the existing delete commands (clip: ContentViewModel+NLEClipDeletion
///    via onDeleteNLEClipFromVideoPlayer; subtitle: the existing row delete
///    via requestSubtitleDelete).
struct TransportEraserAndPencilPlacementSourceTests {
    @Test func transportRowOrdersEraserAfterScissorsAndPencilAfterPlay() throws {
        let source = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let rowBody = try sourceSlice(
            source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )

        // << , < , scissors, eraser, play, tab-timing, pencil, > , >>
        // Owner 2026-09-18: the pencil and the tab-timing ("I") control were
        // swapped, so tab-timing now sits immediately right of play.
        try expect("button.video.prevCut", before: "button.video.prevFrame", in: rowBody)
        try expect("button.video.prevFrame", before: "button.video.slice", in: rowBody)
        try expect("button.video.slice", before: "button.video.erase", in: rowBody)
        try expect("button.video.erase", before: "button.video.playPause", in: rowBody)
        try expect("button.video.playPause", before: "button.video.tabTiming", in: rowBody)
        try expect("button.video.tabTiming", before: "button.video.editSubtitle", in: rowBody)
        try expect("button.video.editSubtitle", before: "button.video.nextFrame", in: rowBody)
        try expect("button.video.nextFrame", before: "button.video.nextCut", in: rowBody)
    }

    @Test func pencilKeepsSizeHitAreaAndEnableConditionAfterMove() throws {
        let source = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let rowBody = try sourceSlice(
            source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        // Owner 2026-09-18: after the swap the pencil block runs up to the
        // NEXT-frame button, and the tab-timing block runs up to the pencil.
        let pencilBlock = try sourceSlice(
            rowBody,
            from: #"accessibilityID: "button.video.editSubtitle""#,
            to: #"accessibilityID: "button.video.nextFrame""#
        )
        #expect(pencilBlock.contains("isEnabled: isEditActionEnabled"))
        // One shared size rule for every transport button: the explicit
        // override or the 30/32 compact default, resolved once.
        #expect(pencilBlock.contains("size: resolvedButtonSize"))
        #expect(rowBody.contains("size ?? (compact ? 30 : 32)"))
        #expect(pencilBlock.contains("iconScale: 0.66"))
        #expect(pencilBlock.contains("showsAccent: isEditModeActive"))
        // Owner 2026-08-04: the mode is signalled by the pencil's OWN ink —
        // the palette's two-least-used-colors pair, not the shared accent and
        // not a white literal. Behavior above is unchanged.
        #expect(pencilBlock.contains("accentColor: editorInterfaceSettings.palette.pencilEditInk"))
        #expect(pencilBlock.contains(
            "inactiveIconColor: editorInterfaceSettings.palette.pencilNormalInk"
        ))
        #expect(!pencilBlock.contains("inactiveIconColor: .white"))
        #expect(!pencilBlock.contains("accentColor: editorInterfaceSettings.palette.accentPrimary"))

        let tabTimingBlock = try sourceSlice(
            rowBody,
            from: #"accessibilityID: "button.video.tabTiming""#,
            to: #"accessibilityID: "button.video.editSubtitle""#
        )
        #expect(tabTimingBlock.contains("firesActionOnTouchDown: true"))
        #expect(tabTimingBlock.contains("showsTabTimingIcon: true"))

        // Both pencil buttons call ONE command and explicitly name the mounted
        // editing surface. The "transport_pencil" source string is defined
        // exactly once, inside that command — call sites can no longer guess
        // the layout or fork their own source label.
        let mainMenuSource = try sourceFile("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        #expect(mainMenuSource.contains("isEditActionEnabled: isVideoLoaded || !editorSubtitles.isEmpty"))
        #expect(mainMenuSource.contains("handlePencilEditModeButtonPressed("))
        #expect(mainMenuSource.contains("editorUIMode?.isLandscape == true"))
        #expect(mainMenuSource.contains("? .timeline"))
        #expect(mainMenuSource.contains(": .subtitleEditor"))
        #expect(!mainMenuSource.contains("transport_pencil"))

        let landscapeSource = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        #expect(landscapeSource.contains("isEditActionEnabled: isVideoLoaded || !editorSubtitles.isEmpty"))
        #expect(landscapeSource.contains("handlePencilEditModeButtonPressed(entrySurface: .timeline)"))
        #expect(!landscapeSource.contains("transport_pencil"))
        #expect(!landscapeSource.contains("landscape_transport_pencil"))

        let editModeSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let pencilCommand = try sourceSlice(
            editModeSource,
            from: "func handlePencilEditModeButtonPressed(",
            to: "func handleEditModeTogglePressed("
        )
        #expect(pencilCommand.contains("trigger: .pencil"))
        #expect(pencilCommand.contains(#"source: "transport_pencil""#))

        let keyboardSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift"
        )
        #expect(keyboardSource.contains(#"source: "keyboard_f2""#))
        #expect(keyboardSource.contains("entrySurface: .timeline"))
    }

    @Test func tabTimingUsesTheInwardArrowVectorInsteadOfATextGlyph() throws {
        let source = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let icon = try sourceSlice(
            source,
            from: "private struct TransportTabTimingIcon",
            to: "private struct TransportFilmCutTargetGlyph"
        )
        #expect(icon.contains("let leftTip = width * 0.36"))
        #expect(icon.contains("let rightTip = width * 0.64"))
        #expect(icon.contains("width * 0.50"))
        #expect(icon.contains("let centerStrokeHalfHeight = height * 0.325"))
        #expect(icon.contains("centerY - centerStrokeHalfHeight"))
        #expect(icon.contains("centerY + centerStrokeHalfHeight"))
        #expect(!icon.contains("height * 0.25"))
        #expect(!icon.contains("height * 0.75"))
        #expect(icon.contains("Path { path in"))
        #expect(!icon.contains("Text("))

        let button = try sourceSlice(
            source,
            from: "struct VideoTransportButton",
            to: "private struct TransportEraserModeIcon"
        )
        #expect(button.contains("TransportTabTimingIcon(size:"))
    }

    @Test func eraserUsesLongPressModeToggleAndCompositeTargetGlyphs() throws {
        let source = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let rowBody = try sourceSlice(
            source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        #expect(rowBody.contains(#"accessibilityID: "button.video.erase""#))
        #expect(rowBody.contains("eraserTarget: eraseTarget"))
        #expect(rowBody.contains("longPressToggle:"))
        #expect(rowBody.contains("let nextTarget = eraseTarget.toggled"))
        #expect(rowBody.contains("eraseTarget = nextTarget"))
        #expect(rowBody.contains("onEraserTargetChanged?(nextTarget)"))
        #expect(rowBody.contains("onEraseClipSegment?()"))
        #expect(rowBody.contains("onEraseSubtitleSegment?()"))

        // The eraser icon closes the transport file.
        let iconStart = try #require(source.range(of: "private struct TransportEraserModeIcon"))
        let iconBody = String(source[iconStart.lowerBound...])
        #expect(iconBody.contains("TransportFilmCutTargetGlyph()"))
        #expect(iconBody.contains(#"Text(verbatim: "A")"#))
        #expect(iconBody.contains(#"Image(systemName: "eraser")"#))
        let bottomMenuSources = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        #expect(!bottomMenuSources.contains("struct VideoTransportEraseMenuButton"))

        let mainMenuSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )
        #expect(mainMenuSource.contains(
            "AppUIStrings.eraserDeleteClipSegmentTitle"
        ))
        #expect(mainMenuSource.contains(
            "AppUIStrings.eraserDeleteSubtitleSegmentTitle"
        ))
        #expect(mainMenuSource.contains("presentCenterToast(message)"))
    }

    @Test func eraserActionsOnlyWireExistingDeleteCommands() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+PlayheadEditCommands.swift")

        let clipBody = try sourceSlice(
            source,
            from: "func performPlayheadEraseClip()",
            to: "func performPlayheadEraseSubtitle()"
        )
        #expect(clipBody.contains("guard pendingSubtitleSplitDraft == nil else { return }"))
        // Select the playhead-synced clip first, then reuse the focused
        // deletion command from ContentViewModel+NLEClipDeletion.
        try expect(
            #"focusClipSliceEditTarget(playheadFrame: frame, source: "transport_eraser_clip")"#,
            before: "onDeleteNLEClipFromVideoPlayer()",
            in: clipBody
        )

        let subtitleBody = try sourceSlice(
            source,
            from: "func performPlayheadEraseSubtitle()",
            to: "func handleNLEClipKeyboardCommand"
        )
        #expect(subtitleBody.contains("guard pendingSubtitleSplitDraft == nil else { return }"))
        #expect(subtitleBody.contains("subtitleID(spanningPlayhead: frame)"))
        #expect(subtitleBody.contains("requestSubtitleDelete("))
        #expect(subtitleBody.contains("requiresSelection: false"))
    }

    @Test func bothTransportSurfacesWireEraserResolutionAndActions() throws {
        for path in [
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift",
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        ] {
            let source = try sourceFile(path)
            #expect(
                source.contains("isEraseClipActionEnabled: playheadEraseResolution.isClipDeleteEnabled"),
                "Missing eraser clip availability wiring in \(path)"
            )
            #expect(
                source.contains("isEraseSubtitleActionEnabled: playheadEraseResolution.isSubtitleDeleteEnabled"),
                "Missing eraser subtitle availability wiring in \(path)"
            )
            #expect(
                source.contains("onEraseClipSegment: performPlayheadEraseClip"),
                "Missing eraser clip action wiring in \(path)"
            )
            #expect(
                source.contains("onEraseSubtitleSegment: performPlayheadEraseSubtitle"),
                "Missing eraser subtitle action wiring in \(path)"
            )
        }
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
    }

    private func sourceSlice(_ source: String, from startToken: String, to endToken: String) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private func expect(_ earlier: String, before later: String, in source: String) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
