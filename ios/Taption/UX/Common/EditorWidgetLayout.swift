import CoreGraphics
import Foundation

nonisolated enum EditorWidgetLayoutBuilder {
    static func availableSize(for size: CGSize, topReservedHeight: CGFloat = 0) -> CGSize {
        CGSize(
            width: max(1, size.width),
            height: max(1, size.height - max(0, topReservedHeight))
        )
    }

    static func mode(for size: CGSize, keyboardFocused: Bool) -> EditorWidgetLayoutMode {
        mode(for: size, keyboardFocus: keyboardFocused ? .timeline : .none)
    }

    static func mode(for size: CGSize, keyboardFocus: EditorKeyboardFocusContext) -> EditorWidgetLayoutMode {
        if keyboardFocus == .timeline {
            return .keyboardFocused
        }
        if size.width >= 700, size.height > size.width {
            return .padPortraitIntegrated
        }
        if size.width < 700, size.height > size.width {
            return .phonePortrait
        }
        return .padLandscape
    }

    static func layoutFocusContextForEditorCanvas(
        keyboardFocus: EditorKeyboardFocusContext,
        size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorKeyboardFocusContext {
        guard keyboardFocus == .timeline else {
            return keyboardFocus
        }
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        let baseMode = mode(for: canvas, keyboardFocus: .none)
        return baseMode == .padLandscape || baseMode == .padPortraitIntegrated
            ? .none
            : keyboardFocus
    }

    static func specs(for size: CGSize, keyboardFocused: Bool) -> [EditorWidgetSpec] {
        specs(for: size, keyboardFocus: keyboardFocused ? .timeline : .none)
    }

    static func specs(
        for size: CGSize,
        keyboardFocus: EditorKeyboardFocusContext,
        topReservedHeight: CGFloat = 0,
        layoutPreference: EditorWidgetLayoutPreference? = nil,
        sourceAspectRatio: CGFloat? = nil,
        phoneExtraSubtitleRows: Int = 0,
        phoneTopBleed: CGFloat = 0,
        phoneRowHeight: CGFloat = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
    ) -> [EditorWidgetSpec] {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        switch mode(for: canvas, keyboardFocus: keyboardFocus) {
        case .padLandscape:
            return padLandscapeLayout(
                for: size,
                topReservedHeight: topReservedHeight,
                layoutPreference: layoutPreference,
                sourceAspectRatio: sourceAspectRatio
            )?.specs ?? padLandscapeSpecs(for: canvas, hasTopBanner: topReservedHeight > 0)
        case .padPortraitIntegrated:
            return padPortraitIntegratedSpecs(for: canvas)
        case .phonePortrait:
            return phonePortraitSpecs(
                for: canvas,
                extraSubtitleRows: phoneExtraSubtitleRows,
                topBleed: phoneTopBleed,
                rowHeight: phoneRowHeight
            )
        case .keyboardFocused:
            return keyboardFocusedSpecs(for: canvas)
        }
    }

    static func padLandscapeLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0,
        layoutPreference: EditorWidgetLayoutPreference? = nil,
        sourceAspectRatio: CGFloat? = nil
    ) -> EditorPadLandscapeLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .padLandscape else {
            return nil
        }
        return makePadLandscapeLayout(
            for: canvas,
            hasTopBanner: topReservedHeight > 0,
            layoutPreference: layoutPreference,
            sourceAspectRatio: sourceAspectRatio
        )
    }

    static func phonePortraitLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorPhonePortraitLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .phonePortrait else {
            return nil
        }
        return makePhonePortraitLayout(for: canvas)
    }

    static func padPortraitIntegratedLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorPadPortraitIntegratedLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .padPortraitIntegrated else {
            return nil
        }
        return makePadPortraitIntegratedLayout(for: canvas)
    }
}
