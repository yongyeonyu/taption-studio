import CoreGraphics
import Foundation

nonisolated enum SubtitleStyleAlignment: String, CaseIterable, Equatable, Codable, Sendable {
    case center
    case left
    case right

    var displayName: String {
        switch self {
        case .center:
            return "Center"
        case .left:
            return "Left"
        case .right:
            return "Right"
        }
    }
}

nonisolated enum SubtitleIconAlignmentMode: String, CaseIterable, Equatable, Codable, Sendable {
    case off
    case longestLine = "longest_line"

    var displayName: String {
        switch self {
        case .off:
            return "Off"
        case .longestLine:
            return "On"
        }
    }
}

nonisolated enum SpeakerAvatarBorderLineStyle: String, CaseIterable, Equatable, Codable, Sendable {
    case none
    case solid
    case dashed
    case dotted
}

nonisolated struct SpeakerAvatarBorderStyle: Equatable, Codable, Sendable {
    static let defaultWidth = 2
    static let supportedWidthRange = 1...8

    var lineStyle: SpeakerAvatarBorderLineStyle
    /// Empty keeps the historical behavior: follow the speaker color until the
    /// user explicitly chooses a separate border color.
    var colorHex: String
    var width: Int

    init(
        lineStyle: SpeakerAvatarBorderLineStyle = .solid,
        colorHex: String = "",
        width: Int = Self.defaultWidth
    ) {
        self.lineStyle = lineStyle
        self.colorHex = colorHex
        self.width = width
    }

    static let `default` = SpeakerAvatarBorderStyle()
    static let none = SpeakerAvatarBorderStyle(lineStyle: .none)

    var normalized: SpeakerAvatarBorderStyle {
        SpeakerAvatarBorderStyle(
            lineStyle: lineStyle,
            colorHex: SubtitleStyleSettings.normalizedOptionalHex(colorHex),
            width: min(
                Self.supportedWidthRange.upperBound,
                max(Self.supportedWidthRange.lowerBound, width)
            )
        )
    }

    var isVisible: Bool {
        lineStyle != .none
    }
}

nonisolated enum SubtitleStyleFontCatalog: Sendable {
    nonisolated static let defaultFontFamily = "Apple SD Gothic Neo"
    nonisolated static let families = [
        "Apple SD Gothic Neo",
        "System",
        "Helvetica Neue",
        "Avenir Next",
        "Courier New"
    ]

    nonisolated static func families(in customSnapshot: CustomFontLibrarySnapshot) -> [String] {
        var seen = Set(families)
        var result = families
        for font in customSnapshot.normalized.importedFonts {
            let name = font.fontName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(name).inserted else { continue }
            result.append(name)
        }
        return result
    }

    nonisolated static func normalizedFamily(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return defaultFontFamily
        }
        guard !families.contains(trimmed) else {
            return trimmed
        }
        return normalizedFamily(
            trimmed,
            customSnapshot: CustomFontLibraryCatalog.registeredSnapshot()
        )
    }

    nonisolated static func normalizedFamily(
        _ value: String,
        customSnapshot: CustomFontLibrarySnapshot
    ) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return defaultFontFamily
        }
        if families.contains(trimmed) {
            return trimmed
        }
        if let importedFont = customSnapshot.importedFont(named: trimmed) {
            return importedFont.postScriptName
        }
        return defaultFontFamily
    }

    nonisolated static func firstUnavailableFontName(
        in settings: SubtitleStyleSettings,
        customSnapshot: CustomFontLibrarySnapshot
    ) -> String? {
        var candidates = [settings.fontFamily]
        for index in SpeakerPresentation.slots.indices {
            let prefixStyle = settings.speakerPrefixStyle(for: index)
            if prefixStyle.usesCustomFont {
                candidates.append(prefixStyle.fontFamily)
            }
        }
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !families.contains(trimmed) else { continue }
            guard customSnapshot.importedFont(named: trimmed) == nil else { continue }
            return trimmed
        }
        return nil
    }

    /// SwiftUI ultimately resolves custom fonts through CoreText. Passing a
    /// family display name there forces a font-database search on every view
    /// evaluation. Keep the persisted/display family intact while presenting
    /// built-ins by their exact PostScript names.
    nonisolated static func presentationFontName(
        for family: String,
        isBold: Bool
    ) -> String {
        switch family {
        case "Apple SD Gothic Neo":
            return isBold ? "AppleSDGothicNeo-Bold" : "AppleSDGothicNeo-Regular"
        case "Helvetica Neue":
            return isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        case "Avenir Next":
            return isBold ? "AvenirNext-Bold" : "AvenirNext-Regular"
        case "Courier New":
            return isBold ? "CourierNewPS-BoldMT" : "CourierNewPSMT"
        case "System":
            return isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        default:
            // Imported fonts are stored by their registered font name.
            return family
        }
    }
}

nonisolated enum SubtitleBackgroundWidthMode: String, CaseIterable, Equatable, Codable, Sendable {
    case manual
    case fit
}

nonisolated enum SubtitleBackgroundFitPreset: Int, CaseIterable, Equatable, Codable, Sendable {
    case fit50 = 50
    case fit60 = 60
    case fit70 = 70
    case fit80 = 80
    case fit90 = 90
    case fit100 = 100

    nonisolated var fraction: CGFloat {
        CGFloat(rawValue) / 100.0
    }
}

nonisolated struct SubtitleStyleIntegerControlDescriptor: Equatable, Sendable {
    let range: ClosedRange<Int>
    let step: Int

    nonisolated func clamped(_ value: Int) -> Int {
        let bounded = min(range.upperBound, max(range.lowerBound, value))
        guard step > 1 else { return bounded }
        let stepIndex = Int(
            (Double(bounded - range.lowerBound) / Double(step)).rounded()
        )
        return min(
            range.upperBound,
            range.lowerBound + stepIndex * step
        )
    }
}

nonisolated struct SubtitleStyleSettings: Equatable, Codable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case fontFamily
        case fontSize
        case alignment
        case iconAlignmentMode
        case usesSpeakerColorTags
        case lineSpacing
        case verticalOffset
        case isBold
        case textColorHex
        case borderColorHex
        case borderWidth
        case isShadowEnabled
        case shadowColorHex
        case shadowOffsetX
        case shadowOffsetY
        case isBackgroundEnabled
        case backgroundColorHex
        case backgroundOpacityPercent
        case backgroundCornerRadius
        case backgroundMargin
        case backgroundHeight
        case backgroundWidth
        case backgroundWidthMode
        case backgroundFitPreset
        case isSpeakerEnabled
        case speakerS1Prefix
        case speakerS2Prefix
        case speakerS3Prefix
        case speakerS4Prefix
        case speakerS1ColorHex
        case speakerS2ColorHex
        case speakerS3ColorHex
        case speakerS4ColorHex
        case speakerS1Image
        case speakerS2Image
        case speakerS3Image
        case speakerS4Image
        case speakerS1AvatarShowsBorder
        case speakerS2AvatarShowsBorder
        case speakerS3AvatarShowsBorder
        case speakerS4AvatarShowsBorder
        case speakerS1AvatarCropMode
        case speakerS2AvatarCropMode
        case speakerS3AvatarCropMode
        case speakerS4AvatarCropMode
        case speakerS1AvatarBackgroundColorHex
        case speakerS2AvatarBackgroundColorHex
        case speakerS3AvatarBackgroundColorHex
        case speakerS4AvatarBackgroundColorHex
        case speakerAvatarBorderStyles
        case speakerS1PrefixStyle
        case speakerS2PrefixStyle
        case speakerS3PrefixStyle
        case speakerS4PrefixStyle
        case speakerAvatarProjectConfiguration
    }

    var fontFamily: String
    var fontSize: Int
    var alignment: SubtitleStyleAlignment
    var iconAlignmentMode: SubtitleIconAlignmentMode
    var usesSpeakerColorTags: Bool
    var lineSpacing: Int
    var verticalOffset: Int
    var isBold: Bool
    var textColorHex: String
    var borderColorHex: String
    var borderWidth: Int
    var isShadowEnabled: Bool
    var shadowColorHex: String
    var shadowOffsetX: Int
    var shadowOffsetY: Int
    var isBackgroundEnabled: Bool
    var backgroundColorHex: String
    var backgroundOpacityPercent: Int
    var backgroundCornerRadius: Int
    var backgroundMargin: Int
    /// Additional authored vertical background size, symmetric around the
    /// caption. Zero preserves legacy projects and keeps margin semantics
    /// independent from the new height control.
    var backgroundHeight: Int
    var backgroundWidth: Int
    var backgroundWidthMode: SubtitleBackgroundWidthMode
    var backgroundFitPreset: SubtitleBackgroundFitPreset
    /// Presentation-only speaker chrome gate. Recognition identity remains on
    /// subtitle segments even while prefixes, avatars and speaker colors are
    /// hidden, so turning this back on restores the stored appearance.
    var isSpeakerEnabled: Bool
    var speakerS1Prefix: String
    var speakerS2Prefix: String
    var speakerS3Prefix: String
    var speakerS4Prefix: String
    var speakerS1ColorHex: String
    var speakerS2ColorHex: String
    var speakerS3ColorHex: String
    var speakerS4ColorHex: String
    var speakerS1Image: String
    var speakerS2Image: String
    var speakerS3Image: String
    var speakerS4Image: String
    var speakerS1AvatarShowsBorder: Bool
    var speakerS2AvatarShowsBorder: Bool
    var speakerS3AvatarShowsBorder: Bool
    var speakerS4AvatarShowsBorder: Bool
    var speakerS1AvatarCropMode: SpeakerAvatarCropMode
    var speakerS2AvatarCropMode: SpeakerAvatarCropMode
    var speakerS3AvatarCropMode: SpeakerAvatarCropMode
    var speakerS4AvatarCropMode: SpeakerAvatarCropMode
    /// Optional fill behind transparent avatar artwork. Empty means fully
    /// transparent, which is the default for every built-in avatar.
    var speakerS1AvatarBackgroundColorHex: String
    var speakerS2AvatarBackgroundColorHex: String
    var speakerS3AvatarBackgroundColorHex: String
    var speakerS4AvatarBackgroundColorHex: String
    var speakerAvatarBorderStyles: [SpeakerAvatarBorderStyle]
    /// Owner (build 38): the 접두어 span carries its own font/color/background.
    /// One value per presentation slot, defaulting to `.inherited` so an
    /// untouched speaker keeps drawing its prefix exactly as before.
    var speakerS1PrefixStyle: SubtitlePrefixStyle
    var speakerS2PrefixStyle: SubtitlePrefixStyle
    var speakerS3PrefixStyle: SubtitlePrefixStyle
    var speakerS4PrefixStyle: SubtitlePrefixStyle
    /// Versioned avatar-pack state. Legacy single-image fields remain decode
    /// only so old projects can open, but are deliberately not migrated.
    var speakerAvatarProjectConfiguration: SpeakerAvatarProjectConfiguration

    init(
        fontFamily: String = SubtitleStyleFontCatalog.defaultFontFamily,
        fontSize: Int = 42,
        alignment: SubtitleStyleAlignment = .center,
        iconAlignmentMode: SubtitleIconAlignmentMode = .off,
        usesSpeakerColorTags: Bool = false,
        lineSpacing: Int = 10,
        verticalOffset: Int = 0,
        isBold: Bool = true,
        textColorHex: String = "#FFFFFF",
        borderColorHex: String = "#000000",
        borderWidth: Int = 1,
        isShadowEnabled: Bool = false,
        shadowColorHex: String = "#000000",
        shadowOffsetX: Int = 3,
        shadowOffsetY: Int = 3,
        isBackgroundEnabled: Bool = true,
        backgroundColorHex: String = "#000000",
        backgroundOpacityPercent: Int = 50,
        backgroundCornerRadius: Int = 10,
        backgroundMargin: Int = 10,
        backgroundHeight: Int = 0,
        backgroundWidth: Int = 0,
        backgroundWidthMode: SubtitleBackgroundWidthMode = .manual,
        backgroundFitPreset: SubtitleBackgroundFitPreset = .fit50,
        isSpeakerEnabled: Bool = true,
        speakerS1Prefix: String = "",
        speakerS2Prefix: String = "",
        speakerS3Prefix: String = "",
        speakerS4Prefix: String = "",
        speakerS1ColorHex: String = "#579DFF",
        speakerS2ColorHex: String = "#75C76B",
        speakerS3ColorHex: String = "#FF9F2F",
        speakerS4ColorHex: String = "#D682FF",
        speakerS1Image: String = "",
        speakerS2Image: String = "",
        speakerS3Image: String = "",
        speakerS4Image: String = "",
        speakerS1AvatarShowsBorder: Bool = true,
        speakerS2AvatarShowsBorder: Bool = true,
        speakerS3AvatarShowsBorder: Bool = true,
        speakerS4AvatarShowsBorder: Bool = true,
        speakerS1AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS2AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS3AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS4AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS1AvatarBackgroundColorHex: String = "",
        speakerS2AvatarBackgroundColorHex: String = "",
        speakerS3AvatarBackgroundColorHex: String = "",
        speakerS4AvatarBackgroundColorHex: String = "",
        speakerAvatarBorderStyles: [SpeakerAvatarBorderStyle] = [],
        speakerS1PrefixStyle: SubtitlePrefixStyle = .inherited,
        speakerS2PrefixStyle: SubtitlePrefixStyle = .inherited,
        speakerS3PrefixStyle: SubtitlePrefixStyle = .inherited,
        speakerS4PrefixStyle: SubtitlePrefixStyle = .inherited,
        speakerAvatarProjectConfiguration: SpeakerAvatarProjectConfiguration = .empty
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.alignment = alignment
        self.iconAlignmentMode = iconAlignmentMode
        self.usesSpeakerColorTags = usesSpeakerColorTags
        self.lineSpacing = lineSpacing
        self.verticalOffset = verticalOffset
        self.isBold = isBold
        self.textColorHex = textColorHex
        self.borderColorHex = borderColorHex
        self.borderWidth = borderWidth
        self.isShadowEnabled = isShadowEnabled
        self.shadowColorHex = shadowColorHex
        self.shadowOffsetX = shadowOffsetX
        self.shadowOffsetY = shadowOffsetY
        self.isBackgroundEnabled = isBackgroundEnabled
        self.backgroundColorHex = backgroundColorHex
        self.backgroundOpacityPercent = backgroundOpacityPercent
        self.backgroundCornerRadius = backgroundCornerRadius
        self.backgroundMargin = backgroundMargin
        self.backgroundHeight = backgroundHeight
        self.backgroundWidth = backgroundWidth
        self.backgroundWidthMode = backgroundWidthMode
        self.backgroundFitPreset = backgroundFitPreset
        self.isSpeakerEnabled = isSpeakerEnabled
        self.speakerS1Prefix = speakerS1Prefix
        self.speakerS2Prefix = speakerS2Prefix
        self.speakerS3Prefix = speakerS3Prefix
        self.speakerS4Prefix = speakerS4Prefix
        self.speakerS1ColorHex = speakerS1ColorHex
        self.speakerS2ColorHex = speakerS2ColorHex
        self.speakerS3ColorHex = speakerS3ColorHex
        self.speakerS4ColorHex = speakerS4ColorHex
        self.speakerS1Image = speakerS1Image
        self.speakerS2Image = speakerS2Image
        self.speakerS3Image = speakerS3Image
        self.speakerS4Image = speakerS4Image
        self.speakerS1AvatarShowsBorder = speakerS1AvatarShowsBorder
        self.speakerS2AvatarShowsBorder = speakerS2AvatarShowsBorder
        self.speakerS3AvatarShowsBorder = speakerS3AvatarShowsBorder
        self.speakerS4AvatarShowsBorder = speakerS4AvatarShowsBorder
        self.speakerS1AvatarCropMode = speakerS1AvatarCropMode
        self.speakerS2AvatarCropMode = speakerS2AvatarCropMode
        self.speakerS3AvatarCropMode = speakerS3AvatarCropMode
        self.speakerS4AvatarCropMode = speakerS4AvatarCropMode
        self.speakerS1AvatarBackgroundColorHex = speakerS1AvatarBackgroundColorHex
        self.speakerS2AvatarBackgroundColorHex = speakerS2AvatarBackgroundColorHex
        self.speakerS3AvatarBackgroundColorHex = speakerS3AvatarBackgroundColorHex
        self.speakerS4AvatarBackgroundColorHex = speakerS4AvatarBackgroundColorHex
        self.speakerAvatarBorderStyles = speakerAvatarBorderStyles
        self.speakerS1PrefixStyle = speakerS1PrefixStyle
        self.speakerS2PrefixStyle = speakerS2PrefixStyle
        self.speakerS3PrefixStyle = speakerS3PrefixStyle
        self.speakerS4PrefixStyle = speakerS4PrefixStyle
        self.speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
    }

    nonisolated static var desktopDefault: SubtitleStyleSettings {
        TaptionFactoryDefaults.current.subtitleStyle.normalized
    }
    nonisolated static let fontSizeControl = SubtitleStyleIntegerControlDescriptor(
        range: 10...100,
        step: 1
    )
    nonisolated static let lineSpacingControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...50,
        step: 1
    )
    /// Baseline 720p pixels, allowing the control to traverse the full frame.
    nonisolated static let verticalOffsetControl = SubtitleStyleIntegerControlDescriptor(
        range: -720...720,
        step: 5
    )
    nonisolated static let borderWidthControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...20,
        step: 1
    )
    nonisolated static let shadowOffsetControl = SubtitleStyleIntegerControlDescriptor(
        range: -20...20,
        step: 1
    )
    nonisolated static let backgroundOpacityControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...100,
        step: 5
    )
    nonisolated static let backgroundCornerRadiusControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...80,
        step: 1
    )
    nonisolated static let backgroundMarginControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...100,
        step: 2
    )
    nonisolated static let backgroundSizeControl = SubtitleStyleIntegerControlDescriptor(
        range: 0...320,
        step: 10
    )
    nonisolated static let backgroundFitControl = SubtitleStyleIntegerControlDescriptor(
        range: 50...100,
        step: 10
    )
    nonisolated static let supportedVerticalOffsetRange = verticalOffsetControl.range

    nonisolated var normalized: SubtitleStyleSettings {
        normalized(customFontSnapshot: CustomFontLibraryCatalog.registeredSnapshot())
    }

    nonisolated func normalized(
        customFontSnapshot: CustomFontLibrarySnapshot
    ) -> SubtitleStyleSettings {
        var copy = self
        copy.fontSize = Self.fontSizeControl.clamped(fontSize)
        copy.lineSpacing = Self.lineSpacingControl.clamped(lineSpacing)
        copy.verticalOffset = Self.verticalOffsetControl.clamped(verticalOffset)
        copy.borderWidth = Self.borderWidthControl.clamped(borderWidth)
        copy.shadowOffsetX = Self.shadowOffsetControl.clamped(shadowOffsetX)
        copy.shadowOffsetY = Self.shadowOffsetControl.clamped(shadowOffsetY)
        copy.backgroundOpacityPercent = Self.backgroundOpacityControl.clamped(
            backgroundOpacityPercent
        )
        copy.backgroundCornerRadius = Self.backgroundCornerRadiusControl.clamped(
            backgroundCornerRadius
        )
        copy.backgroundMargin = Self.backgroundMarginControl.clamped(backgroundMargin)
        copy.backgroundHeight = Self.backgroundSizeControl.clamped(backgroundHeight)
        copy.backgroundWidth = Self.backgroundSizeControl.clamped(backgroundWidth)
        if SubtitleBackgroundFitPreset(rawValue: backgroundFitPreset.rawValue) == nil {
            copy.backgroundFitPreset = .fit50
        }
        copy.textColorHex = Self.normalizedHex(textColorHex, fallback: "#FFFFFF")
        copy.borderColorHex = Self.normalizedHex(borderColorHex, fallback: "#000000")
        copy.shadowColorHex = Self.normalizedHex(shadowColorHex, fallback: "#000000")
        copy.backgroundColorHex = Self.normalizedHex(backgroundColorHex, fallback: "#000000")
        copy.speakerS1ColorHex = Self.normalizedHex(speakerS1ColorHex, fallback: "#579DFF")
        copy.speakerS2ColorHex = Self.normalizedHex(speakerS2ColorHex, fallback: "#75C76B")
        copy.speakerS3ColorHex = Self.normalizedHex(speakerS3ColorHex, fallback: "#FF9F2F")
        copy.speakerS4ColorHex = Self.normalizedHex(speakerS4ColorHex, fallback: "#D682FF")
        copy.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(
            fontFamily,
            customSnapshot: customFontSnapshot
        )
        copy.speakerS1Prefix = speakerS1Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS2Prefix = speakerS2Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS3Prefix = speakerS3Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS4Prefix = speakerS4Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
        let storedImages = [speakerS1Image, speakerS2Image, speakerS3Image, speakerS4Image]
        for (index, token) in storedImages.enumerated() {
            guard copy.speakerAvatarProjectConfiguration.behavior(for: index).character == nil,
                  let character = Self.avatarCharacter(from: token) else { continue }
            copy.speakerAvatarProjectConfiguration.updateBehavior(for: index) { behavior in
                behavior.character = character
                behavior.mode = .representative
                behavior.defaultSelection = nil
            }
        }
        // Contract: legacy emoji/custom/single-image avatars are removed on
        // reopen. New pack references live only in the versioned configuration.
        copy.speakerS1Image = ""
        copy.speakerS2Image = ""
        copy.speakerS3Image = ""
        copy.speakerS4Image = ""
        let cropMode = copy.speakerAvatarProjectConfiguration.shape.cropMode
        copy.speakerS1AvatarCropMode = cropMode
        copy.speakerS2AvatarCropMode = cropMode
        copy.speakerS3AvatarCropMode = cropMode
        copy.speakerS4AvatarCropMode = cropMode
        copy.speakerS1AvatarBackgroundColorHex = Self.normalizedOptionalHex(speakerS1AvatarBackgroundColorHex)
        copy.speakerS2AvatarBackgroundColorHex = Self.normalizedOptionalHex(speakerS2AvatarBackgroundColorHex)
        copy.speakerS3AvatarBackgroundColorHex = Self.normalizedOptionalHex(speakerS3AvatarBackgroundColorHex)
        copy.speakerS4AvatarBackgroundColorHex = Self.normalizedOptionalHex(speakerS4AvatarBackgroundColorHex)
        var avatarBorderStyles = Array(
            speakerAvatarBorderStyles.prefix(SpeakerPresentation.slots.count)
        )
        let legacyAvatarBorders = [
            speakerS1AvatarShowsBorder,
            speakerS2AvatarShowsBorder,
            speakerS3AvatarShowsBorder,
            speakerS4AvatarShowsBorder
        ]
        while avatarBorderStyles.count < SpeakerPresentation.slots.count {
            avatarBorderStyles.append(
                legacyAvatarBorders[avatarBorderStyles.count] ? .default : .none
            )
        }
        avatarBorderStyles = avatarBorderStyles.map(\.normalized)
        copy.speakerAvatarBorderStyles = avatarBorderStyles
        copy.speakerS1AvatarShowsBorder = avatarBorderStyles[0].isVisible
        copy.speakerS2AvatarShowsBorder = avatarBorderStyles[1].isVisible
        copy.speakerS3AvatarShowsBorder = avatarBorderStyles[2].isVisible
        copy.speakerS4AvatarShowsBorder = avatarBorderStyles[3].isVisible
        copy.speakerS1PrefixStyle = speakerS1PrefixStyle.normalized
        copy.speakerS2PrefixStyle = speakerS2PrefixStyle.normalized
        copy.speakerS3PrefixStyle = speakerS3PrefixStyle.normalized
        copy.speakerS4PrefixStyle = speakerS4PrefixStyle.normalized
        if speakerS1PrefixStyle.usesCustomFont {
            copy.speakerS1PrefixStyle.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(
                speakerS1PrefixStyle.fontFamily,
                customSnapshot: customFontSnapshot
            )
        }
        if speakerS2PrefixStyle.usesCustomFont {
            copy.speakerS2PrefixStyle.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(
                speakerS2PrefixStyle.fontFamily,
                customSnapshot: customFontSnapshot
            )
        }
        if speakerS3PrefixStyle.usesCustomFont {
            copy.speakerS3PrefixStyle.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(
                speakerS3PrefixStyle.fontFamily,
                customSnapshot: customFontSnapshot
            )
        }
        if speakerS4PrefixStyle.usesCustomFont {
            copy.speakerS4PrefixStyle.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(
                speakerS4PrefixStyle.fontFamily,
                customSnapshot: customFontSnapshot
            )
        }
        return copy
    }

    nonisolated var backgroundFitFraction: CGFloat? {
        guard backgroundWidthMode == .fit else { return nil }
        return backgroundFitPreset.fraction
    }

    nonisolated static func normalizedHex(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasHash = trimmed.hasPrefix("#")
        var raw = trimmed.uppercased()
        if hasHash {
            raw.removeFirst()
        }
        if hasHash && raw.count == 3 {
            var expanded = ""
            for char in raw {
                expanded.append(char)
                expanded.append(char)
            }
            raw = expanded
        }
        guard raw.count == 6, Int(raw, radix: 16) != nil else {
            return fallback
        }
        return "#\(raw)"
    }

    nonisolated static func normalizedOptionalHex(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return normalizedHex(trimmed, fallback: "")
    }

    /// Slot index of a stored speaker id, or `nil` for an unmapped/imported one.
    ///
    /// Every per-speaker lookup below routes through this instead of switching on
    /// `"00"/"01"/"02"` literals. The literal switches were what silently left S4
    /// out of prefixes, avatars, crop mode and border after the diarization cap
    /// went 3 -> 4.
    nonisolated static func slotIndex(forSpeakerID rawSpeaker: String?) -> Int? {
        guard let id = SpeakerPresentation.normalizedID(rawSpeaker) else { return nil }
        return SpeakerPresentation.slots.firstIndex { $0.id == id }
    }

    nonisolated func speakerPrefix(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1Prefix
        case 1:
            return speakerS2Prefix
        case 2:
            return speakerS3Prefix
        default:
            return speakerS4Prefix
        }
    }

    nonisolated func speakerImage(for index: Int) -> String {
        guard let character = speakerAvatarCharacter(for: index) else { return "" }
        return SpeakerAvatarFrameToken.make(
            character: character,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        )
    }

    nonisolated func speakerColorHex(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1ColorHex
        case 1:
            return speakerS2ColorHex
        case 2:
            return speakerS3ColorHex
        default:
            return speakerS4ColorHex
        }
    }

    nonisolated func speakerColorHex(forSpeakerID rawSpeaker: String?) -> String? {
        guard isSpeakerEnabled else { return nil }
        guard let index = Self.slotIndex(forSpeakerID: rawSpeaker) else {
            return SpeakerPresentation.colorHex(for: rawSpeaker)
        }
        return speakerColorHex(for: index)
    }

    /// Owner request (이름·이모지 기억): the user-typed display name for a
    /// stored speaker id, or `nil` when unset/unmapped so callers can fall
    /// back to the generic "Speaker N" label. Shared by the editor row badge,
    /// its picker and the style panel so every surface reads the same value.
    nonisolated func speakerDisplayName(forSpeakerID rawSpeaker: String?) -> String? {
        guard let index = Self.slotIndex(forSpeakerID: rawSpeaker) else { return nil }
        let prefix = speakerPrefix(for: index).trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.isEmpty ? nil : prefix
    }

    /// Owner request (이름·이모지 기억): the chosen avatar/emoji token for a
    /// stored speaker id, or `nil` when unset/unmapped.
    nonisolated func speakerAvatarToken(forSpeakerID rawSpeaker: String?) -> String? {
        guard let index = Self.slotIndex(forSpeakerID: rawSpeaker) else { return nil }
        let image = speakerImage(for: index)
        return image.isEmpty ? nil : image
    }

    /// Color -> speaker id used when a plain SRT is reopened.
    ///
    /// Color is a lossy identity: two slots painted the same hex are literally
    /// the same bytes in the file, and opening S4's customization makes a
    /// collision (for example someone setting S1 to S4's default `#D682FF`) much
    /// easier to hit. This map therefore resolves collisions **deterministically
    /// in favour of the lowest slot index**, and a user-chosen color always beats
    /// a built-in default. Without the rule the winner depended on dictionary
    /// insertion order, so the same SRT could reopen as S1 today and S4 after an
    /// unrelated refactor. Speaker identity survives exactly — not by color —
    /// whenever the `SubtitleMetadataSidecar` travels with the SRT.
    nonisolated var srtColorMapByHex: [String: String] {
        var values: [String: String] = [:]
        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            let hex = SRTSpeakerColorCodec.normalizedColorHex(speakerColorHex(for: index))
            if values[hex] == nil {
                values[hex] = slot.id
            }
        }
        for (hex, id) in SpeakerPresentation.srtColorMapByHex where values[hex] == nil {
            values[hex] = id
        }
        return values
    }

    nonisolated func speakerAvatarCropMode(for index: Int) -> SpeakerAvatarCropMode {
        speakerAvatarProjectConfiguration.normalized.shape.cropMode
    }

    nonisolated func speakerPrefixStyle(for index: Int) -> SubtitlePrefixStyle {
        switch index {
        case 0:
            return speakerS1PrefixStyle
        case 1:
            return speakerS2PrefixStyle
        case 2:
            return speakerS3PrefixStyle
        default:
            return speakerS4PrefixStyle
        }
    }

    mutating func setSpeakerPrefixStyle(_ value: SubtitlePrefixStyle, for index: Int) {
        switch index {
        case 0:
            speakerS1PrefixStyle = value
        case 1:
            speakerS2PrefixStyle = value
        case 2:
            speakerS3PrefixStyle = value
        default:
            speakerS4PrefixStyle = value
        }
    }

    mutating func setSpeakerPrefix(_ value: String, for index: Int) {
        switch index {
        case 0:
            speakerS1Prefix = value
        case 1:
            speakerS2Prefix = value
        case 2:
            speakerS3Prefix = value
        default:
            speakerS4Prefix = value
        }
    }

    mutating func setSpeakerImage(_ value: String, for index: Int) {
        setSpeakerAvatarCharacter(Self.avatarCharacter(from: value), for: index)
    }

    mutating func setSpeakerColorHex(_ value: String, for index: Int) {
        switch index {
        case 0:
            speakerS1ColorHex = value
        case 1:
            speakerS2ColorHex = value
        case 2:
            speakerS3ColorHex = value
        default:
            speakerS4ColorHex = value
        }
    }

    mutating func setSpeakerAvatarCropMode(_ value: SpeakerAvatarCropMode, for index: Int) {
        speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
        speakerAvatarProjectConfiguration.shape = SpeakerAvatarProjectShape(cropMode: value)
        let cropMode = speakerAvatarProjectConfiguration.shape.cropMode
        speakerS1AvatarCropMode = cropMode
        speakerS2AvatarCropMode = cropMode
        speakerS3AvatarCropMode = cropMode
        speakerS4AvatarCropMode = cropMode
    }

    nonisolated func speakerAvatarShowsBorder(for index: Int) -> Bool {
        speakerAvatarBorderStyle(for: index).isVisible
    }

    nonisolated func speakerAvatarBorderStyle(for index: Int) -> SpeakerAvatarBorderStyle {
        var styles = Array(speakerAvatarBorderStyles.prefix(SpeakerPresentation.slots.count))
        let legacyAvatarBorders = [
            speakerS1AvatarShowsBorder,
            speakerS2AvatarShowsBorder,
            speakerS3AvatarShowsBorder,
            speakerS4AvatarShowsBorder
        ]
        while styles.count < SpeakerPresentation.slots.count {
            styles.append(
                legacyAvatarBorders[styles.count] ? .default : .none
            )
        }
        let safeIndex = min(styles.count - 1, max(0, index))
        return styles[safeIndex].normalized
    }

    nonisolated func speakerAvatarBorderColorHex(for index: Int) -> String {
        let stored = speakerAvatarBorderStyle(for: index).colorHex
        return stored.isEmpty ? speakerColorHex(for: index) : stored
    }

    mutating func setSpeakerAvatarBorderStyle(
        _ value: SpeakerAvatarBorderStyle,
        for index: Int
    ) {
        var styles = normalized.speakerAvatarBorderStyles
        let safeIndex = min(styles.count - 1, max(0, index))
        styles[safeIndex] = value.normalized
        speakerAvatarBorderStyles = styles
        let visible = styles[safeIndex].isVisible
        switch safeIndex {
        case 0: speakerS1AvatarShowsBorder = visible
        case 1: speakerS2AvatarShowsBorder = visible
        case 2: speakerS3AvatarShowsBorder = visible
        default: speakerS4AvatarShowsBorder = visible
        }
    }

    nonisolated func speakerAvatarBackgroundColorHex(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1AvatarBackgroundColorHex
        case 1:
            return speakerS2AvatarBackgroundColorHex
        case 2:
            return speakerS3AvatarBackgroundColorHex
        default:
            return speakerS4AvatarBackgroundColorHex
        }
    }

    nonisolated func speakerAvatarBackgroundColorHex(forSpeakerID rawSpeaker: String?) -> String? {
        guard let index = Self.slotIndex(forSpeakerID: rawSpeaker) else { return nil }
        let value = speakerAvatarBackgroundColorHex(for: index)
        return value.isEmpty ? nil : value
    }

    mutating func setSpeakerAvatarShowsBorder(_ value: Bool, for index: Int) {
        var style = speakerAvatarBorderStyle(for: index)
        style.lineStyle = value
            ? (style.lineStyle == .none ? .solid : style.lineStyle)
            : .none
        setSpeakerAvatarBorderStyle(style, for: index)
    }

    mutating func setSpeakerAvatarBackgroundColorHex(_ value: String, for index: Int) {
        let normalized = Self.normalizedOptionalHex(value)
        switch index {
        case 0:
            speakerS1AvatarBackgroundColorHex = normalized
        case 1:
            speakerS2AvatarBackgroundColorHex = normalized
        case 2:
            speakerS3AvatarBackgroundColorHex = normalized
        default:
            speakerS4AvatarBackgroundColorHex = normalized
        }
    }

    /// Two or more slots resolve to the same SRT color.
    ///
    /// Not an error — the app keeps working and `srtColorMapByHex` stays
    /// deterministic — but a plain SRT physically cannot distinguish the slots,
    /// so the speaker menu warns instead of silently losing one on reopen.
    nonisolated var hasDuplicateSpeakerColors: Bool {
        let hexes = SpeakerPresentation.slots.indices.map {
            SRTSpeakerColorCodec.normalizedColorHex(speakerColorHex(for: $0))
        }
        return Set(hexes).count != hexes.count
    }

    /// True when any presentation slot carries a user-set prefix or avatar.
    nonisolated var hasSpeakerAppearanceCustomization: Bool {
        speakerAvatarProjectConfiguration.normalized
            != TaptionFactoryDefaults.current.subtitleStyle
                .speakerAvatarProjectConfiguration.normalized
            || SpeakerPresentation.slots.indices.contains { index in
            !speakerPrefix(for: index).isEmpty
                || !speakerImage(for: index).isEmpty
                || !speakerAvatarBackgroundColorHex(for: index).isEmpty
        }
    }

    nonisolated func speakerAvatarBehavior(for index: Int) -> SpeakerAvatarSpeakerBehavior {
        speakerAvatarProjectConfiguration.normalized.behavior(for: index)
    }

    nonisolated func speakerAvatarCharacter(for index: Int) -> SpeakerAvatarCharacterReference? {
        speakerAvatarBehavior(for: index).character
    }

    mutating func setSpeakerAvatarCharacter(
        _ character: SpeakerAvatarCharacterReference?,
        for index: Int
    ) {
        speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
        speakerAvatarProjectConfiguration.updateBehavior(for: index) { behavior in
            behavior.character = character
            behavior.mode = .representative
            behavior.defaultSelection = nil
        }
        speakerS1Image = ""
        speakerS2Image = ""
        speakerS3Image = ""
        speakerS4Image = ""
    }

    mutating func setSpeakerAvatarPlaybackMode(
        _ mode: SpeakerAvatarPlaybackMode,
        for index: Int
    ) {
        speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
        speakerAvatarProjectConfiguration.updateBehavior(for: index) { behavior in
            behavior.mode = mode
            if mode != .manual {
                behavior.defaultSelection = nil
            }
        }
    }

    mutating func setSpeakerAvatarDefaultSelection(
        _ selection: SpeakerAvatarTileSelection?,
        for index: Int
    ) {
        speakerAvatarProjectConfiguration = speakerAvatarProjectConfiguration.normalized
        speakerAvatarProjectConfiguration.updateBehavior(for: index) { behavior in
            behavior.defaultSelection = selection
            behavior.mode = selection == nil ? .representative : .manual
        }
    }

    private nonisolated static func avatarCharacter(from token: String) -> SpeakerAvatarCharacterReference? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return SpeakerAvatarCharacterReference.parse(storageToken: trimmed)
            ?? SpeakerAvatarFrameToken.parse(trimmed)?.character
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacyAvatarBorders = [
            try container.decodeIfPresent(Bool.self, forKey: .speakerS1AvatarShowsBorder) ?? true,
            try container.decodeIfPresent(Bool.self, forKey: .speakerS2AvatarShowsBorder) ?? true,
            try container.decodeIfPresent(Bool.self, forKey: .speakerS3AvatarShowsBorder) ?? true,
            try container.decodeIfPresent(Bool.self, forKey: .speakerS4AvatarShowsBorder) ?? true
        ]
        let decodedAvatarBorderStyles = try container.decodeIfPresent(
            [SpeakerAvatarBorderStyle].self,
            forKey: .speakerAvatarBorderStyles
        ) ?? legacyAvatarBorders.map { $0 ? .default : .none }
        let legacyAvatarCropModes = [
            try container.decodeIfPresent(
                SpeakerAvatarCropMode.self,
                forKey: .speakerS1AvatarCropMode
            ) ?? .circle,
            try container.decodeIfPresent(
                SpeakerAvatarCropMode.self,
                forKey: .speakerS2AvatarCropMode
            ) ?? .circle,
            try container.decodeIfPresent(
                SpeakerAvatarCropMode.self,
                forKey: .speakerS3AvatarCropMode
            ) ?? .circle,
            try container.decodeIfPresent(
                SpeakerAvatarCropMode.self,
                forKey: .speakerS4AvatarCropMode
            ) ?? .circle
        ]
        let decodedAvatarProjectConfiguration = try container.decodeIfPresent(
            SpeakerAvatarProjectConfiguration.self,
            forKey: .speakerAvatarProjectConfiguration
        ) ?? SpeakerAvatarProjectConfiguration(
            shape: SpeakerAvatarProjectShape(cropMode: legacyAvatarCropModes[0])
        )
        self.init(
            fontFamily: try container.decodeIfPresent(String.self, forKey: .fontFamily) ?? SubtitleStyleFontCatalog.defaultFontFamily,
            fontSize: try container.decodeIfPresent(Int.self, forKey: .fontSize) ?? 42,
            alignment: try container.decodeIfPresent(SubtitleStyleAlignment.self, forKey: .alignment) ?? .center,
            iconAlignmentMode: try container.decodeIfPresent(SubtitleIconAlignmentMode.self, forKey: .iconAlignmentMode) ?? .off,
            usesSpeakerColorTags: try container.decodeIfPresent(Bool.self, forKey: .usesSpeakerColorTags) ?? false,
            lineSpacing: try container.decodeIfPresent(Int.self, forKey: .lineSpacing) ?? 10,
            verticalOffset: try container.decodeIfPresent(Int.self, forKey: .verticalOffset) ?? 0,
            isBold: try container.decodeIfPresent(Bool.self, forKey: .isBold) ?? true,
            textColorHex: try container.decodeIfPresent(String.self, forKey: .textColorHex) ?? "#FFFFFF",
            borderColorHex: try container.decodeIfPresent(String.self, forKey: .borderColorHex) ?? "#000000",
            borderWidth: try container.decodeIfPresent(Int.self, forKey: .borderWidth) ?? 1,
            isShadowEnabled: try container.decodeIfPresent(Bool.self, forKey: .isShadowEnabled) ?? false,
            shadowColorHex: try container.decodeIfPresent(String.self, forKey: .shadowColorHex) ?? "#000000",
            shadowOffsetX: try container.decodeIfPresent(Int.self, forKey: .shadowOffsetX) ?? 3,
            shadowOffsetY: try container.decodeIfPresent(Int.self, forKey: .shadowOffsetY) ?? 3,
            isBackgroundEnabled: try container.decodeIfPresent(Bool.self, forKey: .isBackgroundEnabled) ?? true,
            backgroundColorHex: try container.decodeIfPresent(String.self, forKey: .backgroundColorHex) ?? "#000000",
            backgroundOpacityPercent: try container.decodeIfPresent(Int.self, forKey: .backgroundOpacityPercent) ?? 50,
            backgroundCornerRadius: try container.decodeIfPresent(Int.self, forKey: .backgroundCornerRadius) ?? 10,
            backgroundMargin: try container.decodeIfPresent(Int.self, forKey: .backgroundMargin) ?? 10,
            backgroundHeight: try container.decodeIfPresent(Int.self, forKey: .backgroundHeight) ?? 0,
            backgroundWidth: try container.decodeIfPresent(Int.self, forKey: .backgroundWidth) ?? 0,
            backgroundWidthMode: try container.decodeIfPresent(SubtitleBackgroundWidthMode.self, forKey: .backgroundWidthMode) ?? .manual,
            backgroundFitPreset: try container.decodeIfPresent(SubtitleBackgroundFitPreset.self, forKey: .backgroundFitPreset) ?? .fit50,
            isSpeakerEnabled: try container.decodeIfPresent(Bool.self, forKey: .isSpeakerEnabled) ?? true,
            speakerS1Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS1Prefix) ?? "",
            speakerS2Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS2Prefix) ?? "",
            speakerS3Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS3Prefix) ?? "",
            speakerS4Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS4Prefix) ?? "",
            speakerS1ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS1ColorHex) ?? "#579DFF",
            speakerS2ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS2ColorHex) ?? "#75C76B",
            speakerS3ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS3ColorHex) ?? "#FF9F2F",
            speakerS4ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS4ColorHex) ?? "#D682FF",
            speakerS1Image: try container.decodeIfPresent(String.self, forKey: .speakerS1Image) ?? "",
            speakerS2Image: try container.decodeIfPresent(String.self, forKey: .speakerS2Image) ?? "",
            speakerS3Image: try container.decodeIfPresent(String.self, forKey: .speakerS3Image) ?? "",
            speakerS4Image: try container.decodeIfPresent(String.self, forKey: .speakerS4Image) ?? "",
            speakerS1AvatarShowsBorder: legacyAvatarBorders[0],
            speakerS2AvatarShowsBorder: legacyAvatarBorders[1],
            speakerS3AvatarShowsBorder: legacyAvatarBorders[2],
            speakerS4AvatarShowsBorder: legacyAvatarBorders[3],
            speakerS1AvatarCropMode: legacyAvatarCropModes[0],
            speakerS2AvatarCropMode: legacyAvatarCropModes[1],
            speakerS3AvatarCropMode: legacyAvatarCropModes[2],
            speakerS4AvatarCropMode: legacyAvatarCropModes[3],
            speakerS1AvatarBackgroundColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS1AvatarBackgroundColorHex) ?? "",
            speakerS2AvatarBackgroundColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS2AvatarBackgroundColorHex) ?? "",
            speakerS3AvatarBackgroundColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS3AvatarBackgroundColorHex) ?? "",
            speakerS4AvatarBackgroundColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS4AvatarBackgroundColorHex) ?? "",
            speakerAvatarBorderStyles: decodedAvatarBorderStyles,
            speakerS1PrefixStyle: try container.decodeIfPresent(SubtitlePrefixStyle.self, forKey: .speakerS1PrefixStyle) ?? .inherited,
            speakerS2PrefixStyle: try container.decodeIfPresent(SubtitlePrefixStyle.self, forKey: .speakerS2PrefixStyle) ?? .inherited,
            speakerS3PrefixStyle: try container.decodeIfPresent(SubtitlePrefixStyle.self, forKey: .speakerS3PrefixStyle) ?? .inherited,
            speakerS4PrefixStyle: try container.decodeIfPresent(SubtitlePrefixStyle.self, forKey: .speakerS4PrefixStyle) ?? .inherited,
            speakerAvatarProjectConfiguration: decodedAvatarProjectConfiguration
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(fontFamily, forKey: .fontFamily)
        try container.encode(fontSize, forKey: .fontSize)
        try container.encode(alignment, forKey: .alignment)
        try container.encode(iconAlignmentMode, forKey: .iconAlignmentMode)
        try container.encode(usesSpeakerColorTags, forKey: .usesSpeakerColorTags)
        try container.encode(lineSpacing, forKey: .lineSpacing)
        try container.encode(verticalOffset, forKey: .verticalOffset)
        try container.encode(isBold, forKey: .isBold)
        try container.encode(textColorHex, forKey: .textColorHex)
        try container.encode(borderColorHex, forKey: .borderColorHex)
        try container.encode(borderWidth, forKey: .borderWidth)
        try container.encode(isShadowEnabled, forKey: .isShadowEnabled)
        try container.encode(shadowColorHex, forKey: .shadowColorHex)
        try container.encode(shadowOffsetX, forKey: .shadowOffsetX)
        try container.encode(shadowOffsetY, forKey: .shadowOffsetY)
        try container.encode(isBackgroundEnabled, forKey: .isBackgroundEnabled)
        try container.encode(backgroundColorHex, forKey: .backgroundColorHex)
        try container.encode(backgroundOpacityPercent, forKey: .backgroundOpacityPercent)
        try container.encode(backgroundCornerRadius, forKey: .backgroundCornerRadius)
        try container.encode(backgroundMargin, forKey: .backgroundMargin)
        try container.encode(backgroundHeight, forKey: .backgroundHeight)
        try container.encode(backgroundWidth, forKey: .backgroundWidth)
        try container.encode(backgroundWidthMode, forKey: .backgroundWidthMode)
        try container.encode(backgroundFitPreset, forKey: .backgroundFitPreset)
        try container.encode(isSpeakerEnabled, forKey: .isSpeakerEnabled)
        try container.encode(speakerS1Prefix, forKey: .speakerS1Prefix)
        try container.encode(speakerS2Prefix, forKey: .speakerS2Prefix)
        try container.encode(speakerS3Prefix, forKey: .speakerS3Prefix)
        try container.encode(speakerS4Prefix, forKey: .speakerS4Prefix)
        try container.encode(speakerS1ColorHex, forKey: .speakerS1ColorHex)
        try container.encode(speakerS2ColorHex, forKey: .speakerS2ColorHex)
        try container.encode(speakerS3ColorHex, forKey: .speakerS3ColorHex)
        try container.encode(speakerS4ColorHex, forKey: .speakerS4ColorHex)
        try container.encode("", forKey: .speakerS1Image)
        try container.encode("", forKey: .speakerS2Image)
        try container.encode("", forKey: .speakerS3Image)
        try container.encode("", forKey: .speakerS4Image)
        try container.encode(speakerS1AvatarShowsBorder, forKey: .speakerS1AvatarShowsBorder)
        try container.encode(speakerS2AvatarShowsBorder, forKey: .speakerS2AvatarShowsBorder)
        try container.encode(speakerS3AvatarShowsBorder, forKey: .speakerS3AvatarShowsBorder)
        try container.encode(speakerS4AvatarShowsBorder, forKey: .speakerS4AvatarShowsBorder)
        try container.encode(speakerS1AvatarCropMode, forKey: .speakerS1AvatarCropMode)
        try container.encode(speakerS2AvatarCropMode, forKey: .speakerS2AvatarCropMode)
        try container.encode(speakerS3AvatarCropMode, forKey: .speakerS3AvatarCropMode)
        try container.encode(speakerS4AvatarCropMode, forKey: .speakerS4AvatarCropMode)
        try container.encode(speakerS1AvatarBackgroundColorHex, forKey: .speakerS1AvatarBackgroundColorHex)
        try container.encode(speakerS2AvatarBackgroundColorHex, forKey: .speakerS2AvatarBackgroundColorHex)
        try container.encode(speakerS3AvatarBackgroundColorHex, forKey: .speakerS3AvatarBackgroundColorHex)
        try container.encode(speakerS4AvatarBackgroundColorHex, forKey: .speakerS4AvatarBackgroundColorHex)
        try container.encode(speakerAvatarBorderStyles, forKey: .speakerAvatarBorderStyles)
        try container.encode(speakerS1PrefixStyle, forKey: .speakerS1PrefixStyle)
        try container.encode(speakerS2PrefixStyle, forKey: .speakerS2PrefixStyle)
        try container.encode(speakerS3PrefixStyle, forKey: .speakerS3PrefixStyle)
        try container.encode(speakerS4PrefixStyle, forKey: .speakerS4PrefixStyle)
        try container.encode(speakerAvatarProjectConfiguration.normalized, forKey: .speakerAvatarProjectConfiguration)
    }
}
