import CoreGraphics

public struct PackagedTouchWidgetPopupPlacementPolicy: Equatable, Sendable {
    public static let keyboardGap: CGFloat = 8
    public static let horizontalInset: CGFloat = 16
    public static let verticalInset: CGFloat = 8
    public static let maximumContentWidth: CGFloat = 420
    public static let splitContentWidthRatio: CGFloat = 0.44
    public static let keyboardReducedContainerRatio: CGFloat = 0.72

    public let containerSize: CGSize
    public let keyboardHeight: CGFloat

    public init(containerSize: CGSize, keyboardHeight: CGFloat) {
        self.containerSize = containerSize
        self.keyboardHeight = keyboardHeight
    }

    public var treatsContainerAsAlreadyKeyboardReduced: Bool {
        let height = max(0, containerSize.height)
        guard height > 0, keyboardHeight > 0 else { return false }
        return keyboardHeight >= height * Self.keyboardReducedContainerRatio
    }

    public var sanitizedKeyboardHeight: CGFloat {
        if treatsContainerAsAlreadyKeyboardReduced {
            return 0
        }
        return min(max(0, keyboardHeight), max(0, containerSize.height - Self.keyboardGap))
    }

    public var availableRect: CGRect {
        let width = max(1, containerSize.width)
        let height = max(1, containerSize.height - sanitizedKeyboardHeight - Self.keyboardGap)
        return CGRect(x: 0, y: 0, width: width, height: height)
    }

    public var contentMaxSize: CGSize {
        contentMaxSize(for: "default")
    }

    public func contentMaxSize(for kind: String) -> CGSize {
        let available = availableRect
        let maximumWidth = kind == "split"
            ? available.width * Self.splitContentWidthRatio
            : Self.maximumContentWidth
        let width = min(
            maximumWidth,
            max(1, available.width - (Self.horizontalInset * 2))
        )
        let height = max(1, available.height - (Self.verticalInset * 2))
        return CGSize(width: width, height: height)
    }

    public var isClampedByKeyboard: Bool {
        sanitizedKeyboardHeight > 0
    }

    public func separatedFromKeyboard(contentFrame: CGRect) -> Bool {
        let keyboardTop = max(0, containerSize.height - sanitizedKeyboardHeight)
        return contentFrame.maxY <= keyboardTop - Self.keyboardGap + 0.5
    }
}

public struct PackagedTimelineTrackpadSurfaceLayout: Equatable, Sendable {
    public static let specialAreaStrokeOpacity: CGFloat = 0.88
    public static let toolButtonSize: CGFloat = 28
    public static let controlMargin: CGFloat = 5
    public static let toolButtonSpacing: CGFloat = controlMargin
    public static let toolButtonCount = 4
    public static let controlColumnTopInset: CGFloat = controlMargin
    public static let controlColumnTrailingInset: CGFloat = controlColumnTopInset
    public static let controlColumnSpacing: CGFloat = controlMargin
    public static let specialAreaBottomInset: CGFloat = controlMargin
    public static let specialAreaRowCount = 5
    public static let compactSpecialAreaHeight: CGFloat = 280
    public static let minimumMainTrackpadWidth: CGFloat = 72
    public static let topPlaybackBorderBottomExtension: CGFloat = 10
    public static let topPlaybackTransportLiftExtension: CGFloat = 10
    public static let phoneTopPlaybackTransportLaneHeight: CGFloat = 64

    public static var controlColumnWidth: CGFloat {
        (CGFloat(toolButtonCount) * toolButtonSize)
            + (CGFloat(max(0, toolButtonCount - 1)) * toolButtonSpacing)
    }

    public static var controlColumnOuterWidth: CGFloat {
        controlColumnWidth + controlColumnTrailingInset
    }

    public static var compactControlColumnHeight: CGFloat {
        controlColumnTopInset
            + toolButtonSize
            + controlColumnSpacing
            + compactSpecialAreaHeight
            + specialAreaBottomInset
    }

    public let totalSize: CGSize
    public let mainTrackpadFrame: CGRect
    public let mainTrackpadSize: CGSize
    public let controlColumnFrame: CGRect
    public let zoomToolbarFrame: CGRect
    public let specialAreaFrame: CGRect
    public let dividerFrame: CGRect

    public init(totalSize: CGSize, stretchesSpecialArea: Bool = true) {
        let width = max(1, totalSize.width)
        let height = max(0, totalSize.height)
        let controlOuterWidth = min(
            Self.controlColumnOuterWidth,
            max(0, width - Self.minimumMainTrackpadWidth)
        )
        let visibleControlWidth = max(
            0,
            controlOuterWidth - min(Self.controlColumnTrailingInset, controlOuterWidth)
        )
        let mainWidth = max(0, width - controlOuterWidth)
        let specialAreaY = Self.controlColumnTopInset
            + Self.toolButtonSize
            + Self.controlColumnSpacing
        let maxSpecialAreaHeight = max(0, height - specialAreaY)
        let specialAreaHeight = min(
            Self.specialAreaHeight(
                for: height,
                stretches: stretchesSpecialArea
            ),
            maxSpecialAreaHeight
        )

        self.totalSize = CGSize(width: width, height: height)
        mainTrackpadFrame = CGRect(x: 0, y: 0, width: mainWidth, height: height)
        mainTrackpadSize = CGSize(width: mainWidth, height: height)
        controlColumnFrame = CGRect(
            x: mainWidth,
            y: 0,
            width: controlOuterWidth,
            height: height
        )
        zoomToolbarFrame = CGRect(
            x: mainWidth,
            y: Self.controlColumnTopInset,
            width: visibleControlWidth,
            height: Self.toolButtonSize
        )
        specialAreaFrame = CGRect(
            x: mainWidth,
            y: specialAreaY,
            width: visibleControlWidth,
            height: specialAreaHeight
        )
        dividerFrame = .zero
    }

    public static func specialAreaHeight(
        for totalHeight: CGFloat,
        stretches: Bool = true
    ) -> CGFloat {
        let availableHeight = max(
            0,
            totalHeight - controlColumnTopInset - toolButtonSize
                - controlColumnSpacing - specialAreaBottomInset
        )
        return stretches
            ? availableHeight
            : min(compactSpecialAreaHeight, availableHeight)
    }

    public static func bottomBorderExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackBorderBottomExtension : 0
    }

    public static func transportLiftExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackTransportLiftExtension : 0
    }
}

public enum PackagedLandscapeEditingZoomWidgetMetrics {
    public static let horizontalPadding: CGFloat = 2
    public static let buttonSpacing: CGFloat = 3
    public static let minimumButtonSize: CGFloat = 14
    public static let verticalInset: CGFloat = 2

    public static func buttonSize(slotSize: CGSize) -> CGFloat {
        let buttonCount = CGFloat(PackagedTimelineTrackpadSurfaceLayout.toolButtonCount)
        let widthDriven = (
            slotSize.width
                - horizontalPadding * 2
                - buttonSpacing * (buttonCount - 1)
        ) / buttonCount
        let heightDriven = slotSize.height - verticalInset * 2
        return max(minimumButtonSize, min(widthDriven, heightDriven))
    }
}

public enum TouchWidgetDraftDismissTarget: Equatable, Sendable {
    case silenceDraft
    case subtitleSplitDraft
    case none
}

/// UI-free priority for the touch widget's transient draft dismiss overlay.
public enum TouchWidgetDraftDismissPolicy {
    public static func showsSilenceDraftDismissOverlay(
        hasSilencePlayheadAddDraft: Bool
    ) -> Bool {
        hasSilencePlayheadAddDraft
    }

    public static func dismissTarget(
        hasSilencePlayheadAddDraft: Bool,
        hasSubtitleSplitDraft: Bool
    ) -> TouchWidgetDraftDismissTarget {
        if hasSilencePlayheadAddDraft {
            return .silenceDraft
        }
        if hasSubtitleSplitDraft {
            return .subtitleSplitDraft
        }
        return .none
    }
}

public enum TouchWidgetTrackpadSpecialMode: Equatable, Sendable {
    case playback
    case script(isRecording: Bool)
}

/// UI-free control-column placement and sizing decisions. The app adapter
/// translates app-owned orientation and settings enums into primitive inputs.
public enum TouchWidgetTrackpadControlColumnPolicy {
    public static func usesFloatingPortraitControlColumn(
        isPortrait: Bool,
        keepsTouchWidgetVisibleDuringEditing: Bool
    ) -> Bool {
        isPortrait || keepsTouchWidgetVisibleDuringEditing
    }

    public static func speechPanelWidth(
        specialAreaWidth: CGFloat,
        mainTrackpadWidth: CGFloat
    ) -> CGFloat {
        min(
            max(specialAreaWidth, 170),
            max(120, mainTrackpadWidth - specialAreaWidth - 10)
        )
    }

    public static func specialMode(
        isVoiceScriptStyleMode: Bool,
        isVoiceSessionRecording: Bool
    ) -> TouchWidgetTrackpadSpecialMode {
        isVoiceScriptStyleMode
            ? .script(isRecording: isVoiceSessionRecording)
            : .playback
    }

    public static func showsControlColumnOnLeft(
        toolColumnIsLeft: Bool,
        forceRightForLandscapeTextEditing: Bool = false
    ) -> Bool {
        !forceRightForLandscapeTextEditing && toolColumnIsLeft
    }
}

/// UI-free visibility and enablement decisions for the touch widget's Voice
/// surface. The app adapter maps its speech-session enum to the optional Bool.
public enum TouchWidgetTrackpadVoiceSurfacePolicy {
    public static func isSpecialAreaPopupVisible(
        voiceScriptIsActive: Bool,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool
    ) -> Bool {
        voiceScriptIsActive || hasVoiceSpeechSession || isVoiceInputPanelVisible
    }

    public static func specialAreaRemainsEnabled(
        isTouchWidgetPopupPresented: Bool,
        isSpecialAreaPopupVisible: Bool
    ) -> Bool {
        !isTouchWidgetPopupPresented || isSpecialAreaPopupVisible
    }

    public static func isVoiceSessionRecording(
        isSpeechSessionActive: Bool?,
        hasVoiceScriptRecordingSegment: Bool
    ) -> Bool {
        isSpeechSessionActive ?? hasVoiceScriptRecordingSegment
    }

    public static func showsSpeechPanel(
        hasVoiceSpeechSession: Bool
    ) -> Bool {
        hasVoiceSpeechSession
    }
}

public struct TouchWidgetTrackpadVoiceSurfaceState: Equatable, Sendable {
    public let isSpecialAreaPopupVisible: Bool
    public let specialAreaRemainsEnabled: Bool
    public let isVoiceSessionRecording: Bool
    public let showsSpeechPanel: Bool
    public let specialMode: TouchWidgetTrackpadSpecialMode

    public init(
        isSpecialAreaPopupVisible: Bool,
        specialAreaRemainsEnabled: Bool,
        isVoiceSessionRecording: Bool,
        showsSpeechPanel: Bool,
        specialMode: TouchWidgetTrackpadSpecialMode
    ) {
        self.isSpecialAreaPopupVisible = isSpecialAreaPopupVisible
        self.specialAreaRemainsEnabled = specialAreaRemainsEnabled
        self.isVoiceSessionRecording = isVoiceSessionRecording
        self.showsSpeechPanel = showsSpeechPanel
        self.specialMode = specialMode
    }

    public static func resolve(
        voiceScriptIsActive: Bool,
        hasVoiceScriptRecordingSegment: Bool,
        isSpeechSessionActive: Bool?,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool,
        isTouchWidgetPopupPresented: Bool
    ) -> Self {
        let isSpecialAreaPopupVisible =
            TouchWidgetTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: voiceScriptIsActive,
                hasVoiceSpeechSession: hasVoiceSpeechSession,
                isVoiceInputPanelVisible: isVoiceInputPanelVisible
            )
        let specialAreaRemainsEnabled =
            TouchWidgetTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
                isSpecialAreaPopupVisible: isSpecialAreaPopupVisible
            )
        let isVoiceSessionRecording =
            TouchWidgetTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                isSpeechSessionActive: isSpeechSessionActive,
                hasVoiceScriptRecordingSegment: hasVoiceScriptRecordingSegment
            )
        let showsSpeechPanel =
            TouchWidgetTrackpadVoiceSurfacePolicy.showsSpeechPanel(
                hasVoiceSpeechSession: hasVoiceSpeechSession
            )
        return Self(
            isSpecialAreaPopupVisible: isSpecialAreaPopupVisible,
            specialAreaRemainsEnabled: specialAreaRemainsEnabled,
            isVoiceSessionRecording: isVoiceSessionRecording,
            showsSpeechPanel: showsSpeechPanel,
            specialMode: TouchWidgetTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: isSpecialAreaPopupVisible,
                isVoiceSessionRecording: isVoiceSessionRecording
            )
        )
    }
}

/// UI-free dot-center geometry for the touch widget. The app retains CGPath
/// construction and its bounded drawing cache.
public enum TouchWidgetTrackpadDotPatternGeometry {
    public static let dotDiameter: CGFloat = 2
    public static let horizontalSpacing: CGFloat = 18
    public static let verticalSpacing: CGFloat = 18
    public static let edgeInset: CGFloat = 14
    public static let staggerOffset: CGFloat = horizontalSpacing / 2

    public static func defaultExcludedRects(for size: CGSize) -> [CGRect] {
        _ = size
        return []
    }

    public static func centers(
        in size: CGSize,
        excludedRects: [CGRect] = [],
        dotEdgeInset: CGFloat = edgeInset
    ) -> [CGPoint] {
        guard size.width.isFinite,
              size.height.isFinite,
              dotEdgeInset.isFinite else {
            return []
        }
        let resolvedEdgeInset = max(0, dotEdgeInset)
        guard size.width > resolvedEdgeInset * 2,
              size.height > resolvedEdgeInset * 2 else {
            return []
        }

        let maxX = size.width - resolvedEdgeInset
        let maxY = size.height - resolvedEdgeInset
        let radius = dotDiameter / 2
        let expandedExclusions = excludedRects.compactMap { rect -> CGRect? in
            guard rect.origin.x.isFinite,
                  rect.origin.y.isFinite,
                  rect.size.width.isFinite,
                  rect.size.height.isFinite else {
                return nil
            }
            return rect.insetBy(dx: -radius, dy: -radius)
        }

        var centers: [CGPoint] = []
        var rowIndex = 0
        var y = resolvedEdgeInset
        while y <= maxY {
            let rowOffset = rowIndex.isMultiple(of: 2) ? 0 : staggerOffset
            var x = resolvedEdgeInset + rowOffset
            while x <= maxX {
                let center = CGPoint(x: x, y: y)
                if expandedExclusions.allSatisfy({ !$0.contains(center) }) {
                    centers.append(center)
                }
                x += horizontalSpacing
            }
            y += verticalSpacing
            rowIndex += 1
        }
        return centers
    }
}

/// App-independent enablement contract for the touch widget's script keys.
/// The app owns the actual command mutations and localized labels.
public enum TouchWidgetTrackpadControlAction: Equatable, Sendable {
    case previous
    case next
    case cursorLeft
    case cursorRight
    case backspace
    case space
    case playback
    case repeatPlayback
    case tabTiming
    case speakerAvatarExpression
    case restart
    case recordToggle

    public var requiresLoadedVideo: Bool {
        switch self {
        case .playback, .repeatPlayback, .tabTiming, .speakerAvatarExpression:
            true
        case .previous, .next, .cursorLeft, .cursorRight, .backspace, .space,
             .restart, .recordToggle:
            false
        }
    }

    public func isInteractionEnabled(
        baseEnabled: Bool,
        isVideoLoaded: Bool,
        preservesKeyboardOnPress: Bool
    ) -> Bool {
        (baseEnabled && (!requiresLoadedVideo || isVideoLoaded))
            || preservesKeyboardOnPress
    }
}
