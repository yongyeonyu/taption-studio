import CoreGraphics
import Testing
@testable import Taption

struct TimelineTrackpadSurfaceLayoutTests {
    @Test func specialAreaSitsUnderZoomToolbarInRightControlColumn() {
        let layout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 360, height: 140))
        let availableSpecialAreaHeight = 140
            - TimelineTrackpadSurfaceLayout.controlColumnTopInset
            - TimelineTrackpadSurfaceLayout.toolButtonSize
            - TimelineTrackpadSurfaceLayout.controlColumnSpacing
            - TimelineTrackpadSurfaceLayout.specialAreaBottomInset

        #expect(layout.zoomToolbarFrame.width == TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.specialAreaFrame.width == layout.zoomToolbarFrame.width)
        #expect(layout.specialAreaFrame.minY >= layout.zoomToolbarFrame.maxY)
        #expect(layout.mainTrackpadSize.width == 360 - TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.dividerFrame == .zero)
        #expect(layout.specialAreaFrame.height == availableSpecialAreaHeight)
        #expect(
            layout.specialAreaFrame.height / CGFloat(TimelineTrackpadSurfaceLayout.specialAreaRowCount) >= 20
        )
    }

    @Test func controlColumnStillLeavesMainTrackpadOnSmallerWidths() {
        let layout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 240, height: 84))

        #expect(layout.controlColumnFrame.width <= TimelineTrackpadSurfaceLayout.controlColumnWidth)
        #expect(layout.specialAreaFrame.width == layout.controlColumnFrame.width)
        #expect(layout.mainTrackpadSize.width >= TimelineTrackpadSurfaceLayout.minimumMainTrackpadWidth)
    }

    @Test func compactSpecialAreaDoesNotStretchInNormalTouchWidgetMode() {
        let stretchedLayout = TimelineTrackpadSurfaceLayout(totalSize: CGSize(width: 360, height: 240))
        let compactLayout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: 360, height: 240),
            stretchesSpecialArea: false
        )

        #expect(
            compactLayout.specialAreaFrame.height
                == TimelineTrackpadSurfaceLayout.compactSpecialAreaHeight
        )
        #expect(compactLayout.specialAreaFrame.height < stretchedLayout.specialAreaFrame.height)
    }

    @Test func compactControlColumnHeightFitsZoomToolbarAndNormalSpecialArea() {
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(
                width: 360,
                height: TimelineTrackpadSurfaceLayout.compactControlColumnHeight
            ),
            stretchesSpecialArea: false
        )

        #expect(layout.specialAreaFrame.height == TimelineTrackpadSurfaceLayout.compactSpecialAreaHeight)
        #expect(layout.specialAreaFrame.minY == layout.zoomToolbarFrame.maxY + TimelineTrackpadSurfaceLayout.controlColumnSpacing)
    }

    @Test func portraitSpecialControlColumnExtendsToKeyboardTop() {
        let subtitleSegmentsFrame = CGRect(x: 0, y: 260, width: 768, height: 368)
        let bottomMenuFrame = CGRect(x: 0, y: 628, width: 768, height: 36)

        #expect(
            TimelineSpecialControlColumnExtensionPolicy.bottomExtensionToKeyboardTop(
                isPortraitIntegratedEditMode: true,
                subtitleSegmentsFrame: subtitleSegmentsFrame,
                bottomMenuFrame: bottomMenuFrame
            ) == 36
        )
        #expect(
            TimelineSpecialControlColumnExtensionPolicy.bottomExtensionToKeyboardTop(
                isPortraitIntegratedEditMode: false,
                subtitleSegmentsFrame: subtitleSegmentsFrame,
                bottomMenuFrame: bottomMenuFrame
            ) == 0
        )
    }

    @Test func portraitKeyboardTrackpadHeightExtendsByKeyboardGap() {
        #expect(
            TimelineTrackpadSurfaceLayout.keyboardIntegratedTrackpadHeight(
                trackpadHeight: 112,
                bottomExtension: 36
            ) == 148
        )
        #expect(
            TimelineTrackpadSurfaceLayout.keyboardIntegratedTrackpadHeight(
                trackpadHeight: 112,
                bottomExtension: -8
            ) == 112
        )
        #expect(TimelineTrackpadSurfaceLayout.portraitKeyboardPlaybackTransportExtraLift > 0)
    }

    @Test func topPlaybackModeExtendsTrackpadBorderAndTransportLiftTogether() {
        #expect(
            TimelineTrackpadSurfaceLayout.bottomBorderExtension(
                isPlaybackWidgetAtTop: true
            ) == TimelineTrackpadSurfaceLayout.topPlaybackBorderBottomExtension
        )
        #expect(
            TimelineTrackpadSurfaceLayout.transportLiftExtension(
                isPlaybackWidgetAtTop: true
            ) == TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
        )
        #expect(
            TimelineTrackpadSurfaceLayout.bottomBorderExtension(
                isPlaybackWidgetAtTop: false
            ) == 0
        )
    }

    @Test func onlyOneFrameScaleTriangleUsesFluorescentRedGlyph() {
        #expect(
            TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .oneFrameScale)
                == TrackpadZoomToolGlyphColorPolicy.fluorescentRed
        )
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .zoomIn) == nil)
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .zoomOut) == nil)
        #expect(TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: .fitTimeline) == nil)
    }

    @Test func speechPanelWidthStaysBetweenSpecialAreaBaselineAndMainTrackpadCap() {
        #expect(
            TimelineTrackpadControlColumnPolicy.speechPanelWidth(
                specialAreaWidth: 88,
                mainTrackpadWidth: 420
            ) == 170
        )
        #expect(
            TimelineTrackpadControlColumnPolicy.speechPanelWidth(
                specialAreaWidth: 220,
                mainTrackpadWidth: 180
            ) == 170
        )
    }

    @Test func trackpadSpecialModeUsesPlaybackUnlessVoiceScriptSurfaceIsActive() {
        #expect(
            TimelineTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: false,
                isVoiceSessionRecording: false
            ) == .playback
        )
        #expect(
            TimelineTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: true,
                isVoiceSessionRecording: true
            ) == .script(isRecording: true)
        )
    }

    @Test func trackpadControlColumnSidePolicyMirrorsStoredPreference() {
        #expect(
            TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .left
            )
        )
        #expect(
            !TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .right
            )
        )
    }

    @Test func trackpadControlColumnSidePolicyForcesRightDuringLandscapeTextEditing() {
        #expect(
            !TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .left,
                forceRightForLandscapeTextEditing: true
            )
        )
        #expect(
            !TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: .right,
                forceRightForLandscapeTextEditing: true
            )
        )
    }

    @Test func modePresentationSeparatesLandscapeAndPortraitEditingControlColumns() {
        #expect(
            VideoTimelineModePresentationPolicy.usesLandscapeEditingControlColumn(
                editorUIMode: .landscapeEditing,
                isTimelineTextEditingOrPreservingKeyboard: false,
                keepsTouchWidgetVisibleDuringEditing: true,
                isSoftwareKeyboardVisibleDuringEditing: false
            )
        )
        #expect(
            !VideoTimelineModePresentationPolicy.usesLandscapeEditingControlColumn(
                editorUIMode: .portraitEditing,
                isTimelineTextEditingOrPreservingKeyboard: true,
                keepsTouchWidgetVisibleDuringEditing: false,
                isSoftwareKeyboardVisibleDuringEditing: true
            )
        )
        #expect(
            VideoTimelineModePresentationPolicy.usesLandscapeEditingControlColumn(
                editorUIMode: nil,
                isTimelineTextEditingOrPreservingKeyboard: true,
                keepsTouchWidgetVisibleDuringEditing: false,
                isSoftwareKeyboardVisibleDuringEditing: true
            )
        )
        #expect(VideoTimelineModePresentationPolicy.layoutLogValue(editorUIMode: .landscapeEditing, fallback: "normal") == "landscape_keyboard_editing")
        #expect(VideoTimelineModePresentationPolicy.layoutLogValue(editorUIMode: .portraitEditing, fallback: "normal") == "portrait_integrated")
        #expect(VideoTimelineModePresentationPolicy.uiModeLogValue(.portraitEditing) == "portrait_editing")
        #expect(VideoTimelineModePresentationPolicy.uiModeLogValue(nil) == "fallback")
    }

    @Test func textNavigationFloatsOnlyOutsidePortraitIntegratedEditing() {
        #expect(
            !TimelineTrackpadControlColumnPolicy.usesFloatingTextNavigationWidget(
                routesSpecialNavigationToTextEditing: true,
                showsControlColumn: true,
                keepsTouchWidgetVisibleDuringEditing: true
            )
        )
        #expect(
            TimelineTrackpadControlColumnPolicy.usesFloatingTextNavigationWidget(
                routesSpecialNavigationToTextEditing: true,
                showsControlColumn: true,
                keepsTouchWidgetVisibleDuringEditing: false
            )
        )
        #expect(
            !TimelineTrackpadControlColumnPolicy.usesFloatingTextNavigationWidget(
                routesSpecialNavigationToTextEditing: true,
                showsControlColumn: false,
                keepsTouchWidgetVisibleDuringEditing: false
            )
        )
    }

    @Test func voiceSurfacePopupVisibilityMatchesVoiceAndPanelPresence() {
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: false,
                hasVoiceSpeechSession: false,
                isVoiceInputPanelVisible: false
            ) == false
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: true,
                hasVoiceSpeechSession: false,
                isVoiceInputPanelVisible: false
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: false,
                hasVoiceSpeechSession: true,
                isVoiceInputPanelVisible: false
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: false,
                hasVoiceSpeechSession: false,
                isVoiceInputPanelVisible: true
            )
        )
    }

    @Test func voiceSurfaceKeepsSpecialAreaEnabledOnlyWhenNeeded() {
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: false,
                isSpecialAreaPopupVisible: false
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: true,
                isSpecialAreaPopupVisible: true
            )
        )
        #expect(
            !TimelineTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: true,
                isSpecialAreaPopupVisible: false
            )
        )
    }

    @Test func voiceSurfaceRecordingStateTracksSpeechSessionPhaseAndScriptFallback() {
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: .requestingPermissions,
                hasVoiceScriptRecordingSegment: false
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: .listening,
                hasVoiceScriptRecordingSegment: false
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: .finalizing,
                hasVoiceScriptRecordingSegment: false
            )
        )
        #expect(
            !TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: .review,
                hasVoiceScriptRecordingSegment: true
            )
        )
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: nil,
                hasVoiceScriptRecordingSegment: true
            )
        )
        #expect(
            !TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                speechSessionPhase: nil,
                hasVoiceScriptRecordingSegment: false
            )
        )
    }

    @Test func voiceSurfaceShowsSpeechPanelOnlyForSpeechSessions() {
        #expect(
            TimelineTrackpadVoiceSurfacePolicy.showsSpeechPanel(
                hasVoiceSpeechSession: true
            )
        )
        #expect(
            !TimelineTrackpadVoiceSurfacePolicy.showsSpeechPanel(
                hasVoiceSpeechSession: false
            )
        )
    }

    @Test func voiceSurfaceStateResolveCombinesPopupRecordingAndModeTruth() {
        let state = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: false,
            hasVoiceScriptRecordingSegment: false,
            speechSessionPhase: .listening,
            hasVoiceSpeechSession: true,
            isVoiceInputPanelVisible: false,
            isTouchWidgetPopupPresented: true
        )

        #expect(state.isSpecialAreaPopupVisible)
        #expect(state.specialAreaRemainsEnabled)
        #expect(state.isVoiceSessionRecording)
        #expect(state.showsSpeechPanel)
        #expect(state.specialMode == .script(isRecording: true))
    }

    @Test func voiceSurfaceStateResolveFallsBackToPlaybackWhenVoiceSurfaceIsClosed() {
        let state = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: false,
            hasVoiceScriptRecordingSegment: false,
            speechSessionPhase: nil,
            hasVoiceSpeechSession: false,
            isVoiceInputPanelVisible: false,
            isTouchWidgetPopupPresented: true
        )

        #expect(!state.isSpecialAreaPopupVisible)
        #expect(!state.specialAreaRemainsEnabled)
        #expect(!state.isVoiceSessionRecording)
        #expect(!state.showsSpeechPanel)
        #expect(state.specialMode == .playback)
    }

    @Test func touchWidgetDraftDismissOverlayShowsOnlyForSilenceDraft() {
        #expect(
            TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: true
            )
        )
        #expect(
            !TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: false
            )
        )
    }

    @Test func touchWidgetDraftDismissTargetPrefersSilenceDraftThenSplitDraft() {
        #expect(
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: true,
                hasSubtitleSplitDraft: true
            ) == .silenceDraft
        )
        #expect(
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: false,
                hasSubtitleSplitDraft: true
            ) == .subtitleSplitDraft
        )
        #expect(
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: false,
                hasSubtitleSplitDraft: false
            ) == .none
        )
    }
}
