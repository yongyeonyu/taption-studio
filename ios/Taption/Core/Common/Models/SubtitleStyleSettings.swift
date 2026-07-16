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
            return "Longest Line"
        }
    }
}

nonisolated enum SubtitleSpeakerDistinctionStyle: String, CaseIterable, Equatable, Codable, Sendable {
    /// Existing behavior: per-speaker emoji/text prefix + avatar image decoration.
    case decoration
    /// AISS-style `"- "` dash prefix on the first line of each speaker turn,
    /// applied only to cues that carry two or more distinct speakers.
    case dash

    var displayName: String {
        switch self {
        case .decoration:
            return "Emoji / Avatar"
        case .dash:
            return "Dash (-)"
        }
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
        if families.contains(trimmed) || customSnapshot.containsFontName(trimmed) {
            return trimmed
        }
        return defaultFontFamily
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

nonisolated struct SubtitleStyleSettings: Equatable, Codable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case fontFamily
        case fontSize
        case alignment
        case iconAlignmentMode
        case speakerDistinctionStyle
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
        case backgroundWidth
        case backgroundWidthMode
        case backgroundFitPreset
        case speakerS1Prefix
        case speakerS2Prefix
        case speakerS3Prefix
        case speakerS1ColorHex
        case speakerS2ColorHex
        case speakerS3ColorHex
        case speakerS1Image
        case speakerS2Image
        case speakerS3Image
        case speakerS1AvatarShowsBorder
        case speakerS2AvatarShowsBorder
        case speakerS3AvatarShowsBorder
        case speakerS1AvatarCropMode
        case speakerS2AvatarCropMode
        case speakerS3AvatarCropMode
    }

    var fontFamily: String
    var fontSize: Int
    var alignment: SubtitleStyleAlignment
    var iconAlignmentMode: SubtitleIconAlignmentMode
    var speakerDistinctionStyle: SubtitleSpeakerDistinctionStyle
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
    var backgroundWidth: Int
    var backgroundWidthMode: SubtitleBackgroundWidthMode
    var backgroundFitPreset: SubtitleBackgroundFitPreset
    var speakerS1Prefix: String
    var speakerS2Prefix: String
    var speakerS3Prefix: String
    var speakerS1ColorHex: String
    var speakerS2ColorHex: String
    var speakerS3ColorHex: String
    var speakerS1Image: String
    var speakerS2Image: String
    var speakerS3Image: String
    var speakerS1AvatarShowsBorder: Bool
    var speakerS2AvatarShowsBorder: Bool
    var speakerS3AvatarShowsBorder: Bool
    var speakerS1AvatarCropMode: SpeakerAvatarCropMode
    var speakerS2AvatarCropMode: SpeakerAvatarCropMode
    var speakerS3AvatarCropMode: SpeakerAvatarCropMode

    init(
        fontFamily: String = SubtitleStyleFontCatalog.defaultFontFamily,
        fontSize: Int = 42,
        alignment: SubtitleStyleAlignment = .center,
        iconAlignmentMode: SubtitleIconAlignmentMode = .off,
        speakerDistinctionStyle: SubtitleSpeakerDistinctionStyle = .decoration,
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
        backgroundWidth: Int = 0,
        backgroundWidthMode: SubtitleBackgroundWidthMode = .manual,
        backgroundFitPreset: SubtitleBackgroundFitPreset = .fit50,
        speakerS1Prefix: String = "",
        speakerS2Prefix: String = "",
        speakerS3Prefix: String = "",
        speakerS1ColorHex: String = "#579DFF",
        speakerS2ColorHex: String = "#75C76B",
        speakerS3ColorHex: String = "#FF9F2F",
        speakerS1Image: String = "",
        speakerS2Image: String = "",
        speakerS3Image: String = "",
        speakerS1AvatarShowsBorder: Bool = true,
        speakerS2AvatarShowsBorder: Bool = true,
        speakerS3AvatarShowsBorder: Bool = true,
        speakerS1AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS2AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS3AvatarCropMode: SpeakerAvatarCropMode = .circle
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.alignment = alignment
        self.iconAlignmentMode = iconAlignmentMode
        self.speakerDistinctionStyle = speakerDistinctionStyle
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
        self.backgroundWidth = backgroundWidth
        self.backgroundWidthMode = backgroundWidthMode
        self.backgroundFitPreset = backgroundFitPreset
        self.speakerS1Prefix = speakerS1Prefix
        self.speakerS2Prefix = speakerS2Prefix
        self.speakerS3Prefix = speakerS3Prefix
        self.speakerS1ColorHex = speakerS1ColorHex
        self.speakerS2ColorHex = speakerS2ColorHex
        self.speakerS3ColorHex = speakerS3ColorHex
        self.speakerS1Image = speakerS1Image
        self.speakerS2Image = speakerS2Image
        self.speakerS3Image = speakerS3Image
        self.speakerS1AvatarShowsBorder = speakerS1AvatarShowsBorder
        self.speakerS2AvatarShowsBorder = speakerS2AvatarShowsBorder
        self.speakerS3AvatarShowsBorder = speakerS3AvatarShowsBorder
        self.speakerS1AvatarCropMode = speakerS1AvatarCropMode
        self.speakerS2AvatarCropMode = speakerS2AvatarCropMode
        self.speakerS3AvatarCropMode = speakerS3AvatarCropMode
    }

    nonisolated static let desktopDefault = SubtitleStyleSettings()

    nonisolated var normalized: SubtitleStyleSettings {
        var copy = self
        copy.fontSize = min(100, max(10, fontSize))
        copy.lineSpacing = min(50, max(0, lineSpacing))
        copy.verticalOffset = min(80, max(-80, verticalOffset))
        copy.borderWidth = min(20, max(0, borderWidth))
        copy.shadowOffsetX = min(20, max(-20, shadowOffsetX))
        copy.shadowOffsetY = min(20, max(-20, shadowOffsetY))
        copy.backgroundOpacityPercent = min(100, max(0, backgroundOpacityPercent))
        copy.backgroundCornerRadius = min(80, max(0, backgroundCornerRadius))
        copy.backgroundMargin = min(100, max(0, backgroundMargin))
        copy.backgroundWidth = min(320, max(0, backgroundWidth))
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
        copy.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(fontFamily)
        copy.speakerS1Prefix = speakerS1Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS2Prefix = speakerS2Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS3Prefix = speakerS3Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS1Image = speakerS1Image.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS2Image = speakerS2Image.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS3Image = speakerS3Image.trimmingCharacters(in: .whitespacesAndNewlines)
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

    nonisolated func speakerPrefix(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1Prefix
        case 1:
            return speakerS2Prefix
        default:
            return speakerS3Prefix
        }
    }

    nonisolated func speakerImage(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1Image
        case 1:
            return speakerS2Image
        default:
            return speakerS3Image
        }
    }

    nonisolated func speakerColorHex(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1ColorHex
        case 1:
            return speakerS2ColorHex
        default:
            return speakerS3ColorHex
        }
    }

    nonisolated func speakerColorHex(forSpeakerID rawSpeaker: String?) -> String? {
        switch SpeakerPresentation.normalizedID(rawSpeaker) {
        case "00":
            return speakerS1ColorHex
        case "01":
            return speakerS2ColorHex
        case "02":
            return speakerS3ColorHex
        default:
            return SpeakerPresentation.colorHex(for: rawSpeaker)
        }
    }

    nonisolated var srtColorMapByHex: [String: String] {
        var values = SpeakerPresentation.srtColorMapByHex
        for (index, slot) in SpeakerPresentation.directAssignmentSlots.enumerated() {
            values[SRTSpeakerColorCodec.normalizedColorHex(speakerColorHex(for: index))] = slot.id
        }
        return values
    }

    nonisolated func speakerAvatarCropMode(for index: Int) -> SpeakerAvatarCropMode {
        switch index {
        case 0:
            return speakerS1AvatarCropMode
        case 1:
            return speakerS2AvatarCropMode
        default:
            return speakerS3AvatarCropMode
        }
    }

    mutating func setSpeakerPrefix(_ value: String, for index: Int) {
        switch index {
        case 0:
            speakerS1Prefix = value
        case 1:
            speakerS2Prefix = value
        default:
            speakerS3Prefix = value
        }
    }

    mutating func setSpeakerImage(_ value: String, for index: Int) {
        switch index {
        case 0:
            speakerS1Image = value
        case 1:
            speakerS2Image = value
        default:
            speakerS3Image = value
        }
    }

    mutating func setSpeakerColorHex(_ value: String, for index: Int) {
        switch index {
        case 0:
            speakerS1ColorHex = value
        case 1:
            speakerS2ColorHex = value
        default:
            speakerS3ColorHex = value
        }
    }

    mutating func setSpeakerAvatarCropMode(_ value: SpeakerAvatarCropMode, for index: Int) {
        switch index {
        case 0:
            speakerS1AvatarCropMode = value
        case 1:
            speakerS2AvatarCropMode = value
        default:
            speakerS3AvatarCropMode = value
        }
    }

    nonisolated func speakerAvatarShowsBorder(for index: Int) -> Bool {
        switch index {
        case 0:
            return speakerS1AvatarShowsBorder
        case 1:
            return speakerS2AvatarShowsBorder
        default:
            return speakerS3AvatarShowsBorder
        }
    }

    mutating func setSpeakerAvatarShowsBorder(_ value: Bool, for index: Int) {
        switch index {
        case 0:
            speakerS1AvatarShowsBorder = value
        case 1:
            speakerS2AvatarShowsBorder = value
        default:
            speakerS3AvatarShowsBorder = value
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            fontFamily: try container.decodeIfPresent(String.self, forKey: .fontFamily) ?? SubtitleStyleFontCatalog.defaultFontFamily,
            fontSize: try container.decodeIfPresent(Int.self, forKey: .fontSize) ?? 42,
            alignment: try container.decodeIfPresent(SubtitleStyleAlignment.self, forKey: .alignment) ?? .center,
            iconAlignmentMode: try container.decodeIfPresent(SubtitleIconAlignmentMode.self, forKey: .iconAlignmentMode) ?? .off,
            speakerDistinctionStyle: try container.decodeIfPresent(SubtitleSpeakerDistinctionStyle.self, forKey: .speakerDistinctionStyle) ?? .decoration,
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
            backgroundWidth: try container.decodeIfPresent(Int.self, forKey: .backgroundWidth) ?? 0,
            backgroundWidthMode: try container.decodeIfPresent(SubtitleBackgroundWidthMode.self, forKey: .backgroundWidthMode) ?? .manual,
            backgroundFitPreset: try container.decodeIfPresent(SubtitleBackgroundFitPreset.self, forKey: .backgroundFitPreset) ?? .fit50,
            speakerS1Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS1Prefix) ?? "",
            speakerS2Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS2Prefix) ?? "",
            speakerS3Prefix: try container.decodeIfPresent(String.self, forKey: .speakerS3Prefix) ?? "",
            speakerS1ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS1ColorHex) ?? "#579DFF",
            speakerS2ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS2ColorHex) ?? "#75C76B",
            speakerS3ColorHex: try container.decodeIfPresent(String.self, forKey: .speakerS3ColorHex) ?? "#FF9F2F",
            speakerS1Image: try container.decodeIfPresent(String.self, forKey: .speakerS1Image) ?? "",
            speakerS2Image: try container.decodeIfPresent(String.self, forKey: .speakerS2Image) ?? "",
            speakerS3Image: try container.decodeIfPresent(String.self, forKey: .speakerS3Image) ?? "",
            speakerS1AvatarShowsBorder: try container.decodeIfPresent(Bool.self, forKey: .speakerS1AvatarShowsBorder) ?? true,
            speakerS2AvatarShowsBorder: try container.decodeIfPresent(Bool.self, forKey: .speakerS2AvatarShowsBorder) ?? true,
            speakerS3AvatarShowsBorder: try container.decodeIfPresent(Bool.self, forKey: .speakerS3AvatarShowsBorder) ?? true,
            speakerS1AvatarCropMode: try container.decodeIfPresent(SpeakerAvatarCropMode.self, forKey: .speakerS1AvatarCropMode) ?? .circle,
            speakerS2AvatarCropMode: try container.decodeIfPresent(SpeakerAvatarCropMode.self, forKey: .speakerS2AvatarCropMode) ?? .circle,
            speakerS3AvatarCropMode: try container.decodeIfPresent(SpeakerAvatarCropMode.self, forKey: .speakerS3AvatarCropMode) ?? .circle
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(fontFamily, forKey: .fontFamily)
        try container.encode(fontSize, forKey: .fontSize)
        try container.encode(alignment, forKey: .alignment)
        try container.encode(iconAlignmentMode, forKey: .iconAlignmentMode)
        try container.encode(speakerDistinctionStyle, forKey: .speakerDistinctionStyle)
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
        try container.encode(backgroundWidth, forKey: .backgroundWidth)
        try container.encode(backgroundWidthMode, forKey: .backgroundWidthMode)
        try container.encode(backgroundFitPreset, forKey: .backgroundFitPreset)
        try container.encode(speakerS1Prefix, forKey: .speakerS1Prefix)
        try container.encode(speakerS2Prefix, forKey: .speakerS2Prefix)
        try container.encode(speakerS3Prefix, forKey: .speakerS3Prefix)
        try container.encode(speakerS1ColorHex, forKey: .speakerS1ColorHex)
        try container.encode(speakerS2ColorHex, forKey: .speakerS2ColorHex)
        try container.encode(speakerS3ColorHex, forKey: .speakerS3ColorHex)
        try container.encode(speakerS1Image, forKey: .speakerS1Image)
        try container.encode(speakerS2Image, forKey: .speakerS2Image)
        try container.encode(speakerS3Image, forKey: .speakerS3Image)
        try container.encode(speakerS1AvatarShowsBorder, forKey: .speakerS1AvatarShowsBorder)
        try container.encode(speakerS2AvatarShowsBorder, forKey: .speakerS2AvatarShowsBorder)
        try container.encode(speakerS3AvatarShowsBorder, forKey: .speakerS3AvatarShowsBorder)
        try container.encode(speakerS1AvatarCropMode, forKey: .speakerS1AvatarCropMode)
        try container.encode(speakerS2AvatarCropMode, forKey: .speakerS2AvatarCropMode)
        try container.encode(speakerS3AvatarCropMode, forKey: .speakerS3AvatarCropMode)
    }
}
