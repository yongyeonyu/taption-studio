import Testing
@testable import iPadSubtitleEditor

struct SubtitleStyleSettingsTests {
    @Test func defaultMatchesOwnerStyleBaseline() {
        let style = SubtitleStyleSettings.desktopDefault

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 42)
        #expect(style.alignment == .center)
        #expect(style.lineSpacing == 10)
        #expect(style.verticalOffset == 0)
        #expect(style.isBold == true)
        #expect(style.textColorHex == "#FFFFFF")
        #expect(style.borderColorHex == "#000000")
        #expect(style.borderWidth == 1)
        #expect(style.isShadowEnabled == false)
        #expect(style.shadowColorHex == "#000000")
        #expect(style.shadowOffsetX == 3)
        #expect(style.shadowOffsetY == 3)
        #expect(style.isBackgroundEnabled == true)
        #expect(style.backgroundColorHex == "#000000")
        #expect(style.backgroundOpacityPercent == 50)
        #expect(style.backgroundCornerRadius == 10)
        #expect(style.backgroundMargin == 10)
        #expect(style.backgroundWidth == 0)
        #expect(style.speakerS1Prefix == "")
        #expect(style.speakerS2Prefix == "")
        #expect(style.speakerS3Prefix == "")
        #expect(style.speakerS1Image == "")
        #expect(style.speakerS2Image == "")
        #expect(style.speakerS3Image == "")
    }

    @Test func normalizedClampsTouchPanelValuesAndColors() {
        let style = SubtitleStyleSettings(
            fontFamily: " ",
            fontSize: 500,
            alignment: .right,
            lineSpacing: -4,
            verticalOffset: 500,
            isBold: false,
            textColorHex: "00b7ff",
            borderColorHex: "bad",
            borderWidth: -9,
            isShadowEnabled: true,
            shadowColorHex: "#39ff14",
            shadowOffsetX: -90,
            shadowOffsetY: 90,
            isBackgroundEnabled: true,
            backgroundColorHex: "#badbad",
            backgroundOpacityPercent: 200,
            backgroundCornerRadius: 200,
            backgroundMargin: -2,
            backgroundWidth: 999,
            speakerS1Prefix: "  [S1]  ",
            speakerS2Prefix: "  [S2]  ",
            speakerS3Prefix: "  [S3]  ",
            speakerS1Image: "  person.fill  ",
            speakerS2Image: "  mic.fill  ",
            speakerS3Image: "  star.fill  "
        ).normalized

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 100)
        #expect(style.alignment == .right)
        #expect(style.lineSpacing == 0)
        #expect(style.verticalOffset == 80)
        #expect(style.textColorHex == "#00B7FF")
        #expect(style.borderColorHex == "#000000")
        #expect(style.borderWidth == 0)
        #expect(style.shadowColorHex == "#39FF14")
        #expect(style.shadowOffsetX == -20)
        #expect(style.shadowOffsetY == 20)
        #expect(style.backgroundColorHex == "#BADBAD")
        #expect(style.backgroundOpacityPercent == 100)
        #expect(style.backgroundCornerRadius == 80)
        #expect(style.backgroundMargin == 0)
        #expect(style.backgroundWidth == 320)
        #expect(style.speakerS1Prefix == "[S1]")
        #expect(style.speakerS2Prefix == "[S2]")
        #expect(style.speakerS3Prefix == "[S3]")
        #expect(style.speakerS1Image == "person.fill")
        #expect(style.speakerS2Image == "mic.fill")
        #expect(style.speakerS3Image == "star.fill")
    }

    @Test func fontCatalogKeepsDesktopDefaultAndFallsBackForUnknownFonts() {
        #expect(SubtitleStyleFontCatalog.families.first == "Apple SD Gothic Neo")
        #expect(SubtitleStyleFontCatalog.normalizedFamily("System") == "System")
        #expect(SubtitleStyleFontCatalog.normalizedFamily(" Missing Font ") == "Apple SD Gothic Neo")
        #expect(SubtitleStyleSettings(fontFamily: "Avenir Next").normalized.fontFamily == "Avenir Next")
    }
}
