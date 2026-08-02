import Testing
@testable import Taption

@MainActor
struct SubtitleStyleSettingsTests {
    @Test func defaultMatchesOwnerStyleBaseline() {
        let style = SubtitleStyleSettings.desktopDefault

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 42)
        #expect(style.alignment == .center)
        #expect(style.iconAlignmentMode == .off)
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
        #expect(style.backgroundWidthMode == .manual)
        #expect(style.backgroundFitPreset == .fit50)
        #expect(style.speakerS1Prefix == "")
        #expect(style.speakerS2Prefix == "")
        #expect(style.speakerS3Prefix == "")
        #expect(style.speakerS1ColorHex == "#579DFF")
        #expect(style.speakerS2ColorHex == "#75C76B")
        #expect(style.speakerS3ColorHex == "#FF9F2F")
        #expect(style.speakerS1Image == "")
        #expect(style.speakerS2Image == "")
        #expect(style.speakerS3Image == "")
        #expect(style.speakerS1AvatarShowsBorder == true)
        #expect(style.speakerS2AvatarShowsBorder == true)
        #expect(style.speakerS3AvatarShowsBorder == true)
        #expect(style.speakerS1AvatarCropMode == .circle)
        #expect(style.speakerS2AvatarCropMode == .circle)
        #expect(style.speakerS3AvatarCropMode == .circle)
    }

    @Test func normalizedClampsTouchPanelValuesAndColors() {
        let style = SubtitleStyleSettings(
            fontFamily: " ",
            fontSize: 500,
            alignment: .right,
            iconAlignmentMode: .longestLine,
            lineSpacing: -4,
            verticalOffset: 900,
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
            backgroundWidthMode: .fit,
            backgroundFitPreset: .fit60,
            speakerS1Prefix: "  [S1]  ",
            speakerS2Prefix: "  [S2]  ",
            speakerS3Prefix: "  [S3]  ",
            speakerS1ColorHex: "579dff",
            speakerS2ColorHex: "#bad",
            speakerS3ColorHex: "not-a-color",
            speakerS1Image: "  person.fill  ",
            speakerS2Image: "  mic.fill  ",
            speakerS3Image: "  star.fill  ",
            speakerS1AvatarShowsBorder: false,
            speakerS2AvatarShowsBorder: true,
            speakerS3AvatarShowsBorder: false,
            speakerS1AvatarCropMode: .original,
            speakerS2AvatarCropMode: .circle,
            speakerS3AvatarCropMode: .original
        ).normalized

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 100)
        #expect(style.alignment == .right)
        #expect(style.iconAlignmentMode == .longestLine)
        #expect(style.lineSpacing == 0)
        #expect(style.verticalOffset == 720)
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
        #expect(style.backgroundWidthMode == .fit)
        #expect(style.backgroundFitPreset == .fit60)
        #expect(style.speakerS1Prefix == "[S1]")
        #expect(style.speakerS2Prefix == "[S2]")
        #expect(style.speakerS3Prefix == "[S3]")
        #expect(style.speakerS1ColorHex == "#579DFF")
        #expect(style.speakerS2ColorHex == "#BBAADD")
        #expect(style.speakerS3ColorHex == "#FF9F2F")
        #expect(style.speakerS1Image == "person.fill")
        #expect(style.speakerS2Image == "mic.fill")
        #expect(style.speakerS3Image == "star.fill")
        #expect(style.speakerS1AvatarShowsBorder == false)
        #expect(style.speakerS2AvatarShowsBorder == true)
        #expect(style.speakerS3AvatarShowsBorder == false)
        #expect(style.speakerS1AvatarCropMode == .original)
        #expect(style.speakerS2AvatarCropMode == .circle)
        #expect(style.speakerS3AvatarCropMode == .original)
    }

    @Test func fontCatalogKeepsDesktopDefaultAndFallsBackForUnknownFonts() {
        #expect(SubtitleStyleFontCatalog.families.first == "Apple SD Gothic Neo")
        #expect(SubtitleStyleFontCatalog.normalizedFamily("System") == "System")
        #expect(SubtitleStyleFontCatalog.normalizedFamily(" Missing Font ") == "Apple SD Gothic Neo")
        #expect(SubtitleStyleSettings(fontFamily: "Avenir Next").normalized.fontFamily == "Avenir Next")
    }

    @Test func builtInPresentationFontsUseExactPostScriptNames() {
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "Apple SD Gothic Neo",
                isBold: false
            ) == "AppleSDGothicNeo-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "Apple SD Gothic Neo",
                isBold: true
            ) == "AppleSDGothicNeo-Bold"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "Helvetica Neue",
                isBold: true
            ) == "HelveticaNeue-Bold"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "Avenir Next",
                isBold: false
            ) == "AvenirNext-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "Courier New",
                isBold: false
            ) == "CourierNewPSMT"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "CreatorDisplay-Regular",
                isBold: true
            ) == "CreatorDisplay-Regular"
        )
    }

    @Test func backgroundFitPresetsCover50Through100InTenPointSteps() {
        #expect(
            SubtitleBackgroundFitPreset.allCases.map(\.rawValue) == [50, 60, 70, 80, 90, 100]
        )
        #expect(SubtitleBackgroundFitPreset.fit100.fraction == 1.0)
    }

    @Test func subtitleStyleColorRecommendationsMatchPickerContracts() {
        #expect(SubtitleStylePopupView.textColorRecommendations.count == 10)
        #expect(SubtitleStylePopupView.effectColorRecommendations.count == 10)
        #expect(SubtitleStylePopupView.backgroundColorRecommendations.count == 10)
        #expect(SubtitleStylePopupView.backgroundColorRecommendations == [
            "#FFF3B0",
            "#FFD6A5",
            "#FFCAD4",
            "#F4C2C2",
            "#F6D6AD",
            "#F7C6C7",
            "#CDE7BE",
            "#BFE3EC",
            "#D8C4F2",
            "#C9D6FF"
        ])
    }

    @Test func codableRoundTripPreservesSpeakerAvatarFields() throws {
        let original = SubtitleStyleSettings(
            fontFamily: "Avenir Next",
            fontSize: 44,
            alignment: .left,
            iconAlignmentMode: .longestLine,
            lineSpacing: 12,
            verticalOffset: -8,
            isBold: false,
            textColorHex: "#00B7FF",
            borderColorHex: "#222222",
            borderWidth: 2,
            isShadowEnabled: true,
            shadowColorHex: "#123456",
            shadowOffsetX: 4,
            shadowOffsetY: 5,
            isBackgroundEnabled: true,
            backgroundColorHex: "#101010",
            backgroundOpacityPercent: 66,
            backgroundCornerRadius: 14,
            backgroundMargin: 11,
            backgroundWidth: 120,
            backgroundWidthMode: .fit,
            backgroundFitPreset: .fit60,
            speakerS1Prefix: "[A]",
            speakerS2Prefix: "[B]",
            speakerS3Prefix: "[C]",
            speakerS1ColorHex: "#111111",
            speakerS2ColorHex: "#222222",
            speakerS3ColorHex: "#333333",
            speakerS1Image: SpeakerAvatarCatalog.assetToken(for: "speaker-a"),
            speakerS2Image: "mic.fill",
            speakerS3Image: "person.fill",
            speakerS1AvatarShowsBorder: false,
            speakerS2AvatarShowsBorder: true,
            speakerS3AvatarShowsBorder: false,
            speakerS1AvatarCropMode: .original,
            speakerS2AvatarCropMode: .circle,
            speakerS3AvatarCropMode: .original
        )

        let data = try JSONEncoder().encode(original)
        let restored = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(restored == original)
    }

    @Test func speakerColorMapUsesStyleColorsForDirectAssignmentSlots() {
        let style = SubtitleStyleSettings(
            speakerS1ColorHex: "#ABCDEF",
            speakerS2ColorHex: "#123456",
            speakerS3ColorHex: "#654321"
        ).normalized

        #expect(style.speakerColorHex(forSpeakerID: "00") == "#ABCDEF")
        #expect(style.speakerColorHex(forSpeakerID: "01") == "#123456")
        #expect(style.speakerColorHex(forSpeakerID: "02") == "#654321")
        #expect(style.srtColorMapByHex["#ABCDEF"] == "00")
        #expect(style.srtColorMapByHex["#123456"] == "01")
        #expect(style.srtColorMapByHex["#654321"] == "02")
    }
}
