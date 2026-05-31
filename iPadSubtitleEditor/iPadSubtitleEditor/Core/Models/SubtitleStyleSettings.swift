import Foundation

enum SubtitleStyleAlignment: String, CaseIterable, Equatable, Codable, Sendable {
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

enum SubtitleStyleFontCatalog: Sendable {
    nonisolated static let defaultFontFamily = "Apple SD Gothic Neo"
    nonisolated static let families = [
        "Apple SD Gothic Neo",
        "System",
        "Helvetica Neue",
        "Avenir Next",
        "Courier New"
    ]

    nonisolated static func normalizedFamily(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return defaultFontFamily
        }
        return families.contains(trimmed) ? trimmed : defaultFontFamily
    }
}

struct SubtitleStyleSettings: Equatable, Codable, Sendable {
    var fontFamily: String
    var fontSize: Int
    var alignment: SubtitleStyleAlignment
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
    var speakerS1Prefix: String
    var speakerS2Prefix: String
    var speakerS3Prefix: String
    var speakerS1Image: String
    var speakerS2Image: String
    var speakerS3Image: String
    var speakerS1AvatarCropMode: SpeakerAvatarCropMode
    var speakerS2AvatarCropMode: SpeakerAvatarCropMode
    var speakerS3AvatarCropMode: SpeakerAvatarCropMode

    init(
        fontFamily: String = SubtitleStyleFontCatalog.defaultFontFamily,
        fontSize: Int = 42,
        alignment: SubtitleStyleAlignment = .center,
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
        speakerS1Prefix: String = "",
        speakerS2Prefix: String = "",
        speakerS3Prefix: String = "",
        speakerS1Image: String = "",
        speakerS2Image: String = "",
        speakerS3Image: String = "",
        speakerS1AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS2AvatarCropMode: SpeakerAvatarCropMode = .circle,
        speakerS3AvatarCropMode: SpeakerAvatarCropMode = .circle
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.alignment = alignment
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
        self.speakerS1Prefix = speakerS1Prefix
        self.speakerS2Prefix = speakerS2Prefix
        self.speakerS3Prefix = speakerS3Prefix
        self.speakerS1Image = speakerS1Image
        self.speakerS2Image = speakerS2Image
        self.speakerS3Image = speakerS3Image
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
        copy.textColorHex = Self.normalizedHex(textColorHex, fallback: "#FFFFFF")
        copy.borderColorHex = Self.normalizedHex(borderColorHex, fallback: "#000000")
        copy.shadowColorHex = Self.normalizedHex(shadowColorHex, fallback: "#000000")
        copy.backgroundColorHex = Self.normalizedHex(backgroundColorHex, fallback: "#000000")
        copy.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(fontFamily)
        copy.speakerS1Prefix = speakerS1Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS2Prefix = speakerS2Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS3Prefix = speakerS3Prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS1Image = speakerS1Image.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS2Image = speakerS2Image.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.speakerS3Image = speakerS3Image.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy
    }

    nonisolated static func normalizedHex(_ value: String, fallback: String) -> String {
        var raw = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        guard raw.count == 6, Int(raw, radix: 16) != nil else {
            return fallback
        }
        return "#\(raw)"
    }

    func speakerPrefix(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1Prefix
        case 1:
            return speakerS2Prefix
        default:
            return speakerS3Prefix
        }
    }

    func speakerImage(for index: Int) -> String {
        switch index {
        case 0:
            return speakerS1Image
        case 1:
            return speakerS2Image
        default:
            return speakerS3Image
        }
    }

    func speakerAvatarCropMode(for index: Int) -> SpeakerAvatarCropMode {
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
}
