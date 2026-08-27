import Foundation
import Testing
@testable import Taption

@MainActor
struct SubtitleStyleSettingsTests {
    @Test func defaultMatchesOwnerStyleBaseline() {
        let style = SubtitleStyleSettings.desktopDefault

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 40)
        #expect(style.alignment == .center)
        #expect(style.iconAlignmentMode == .off)
        #expect(style.usesSpeakerColorTags == false)
        #expect(style.lineSpacing == 10)
        #expect(style.verticalOffset == 0)
        #expect(style.isBold == true)
        #expect(style.textColorHex == "#FFFFFF")
        #expect(style.borderColorHex == "#000000")
        #expect(style.borderWidth == 0)
        #expect(style.isShadowEnabled == false)
        #expect(style.shadowColorHex == "#000000")
        #expect(style.shadowOffsetX == 0)
        #expect(style.shadowOffsetY == 0)
        #expect(style.isBackgroundEnabled == true)
        #expect(style.backgroundColorHex == "#000000")
        #expect(style.backgroundOpacityPercent == 50)
        #expect(style.backgroundCornerRadius == 10)
        #expect(style.backgroundMargin == 10)
        #expect(style.backgroundHeight == 0)
        #expect(style.backgroundWidth == 0)
        #expect(style.backgroundWidthMode == .manual)
        #expect(style.backgroundFitPreset == .fit50)
        #expect(style.isSpeakerEnabled)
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
        #expect(style.speakerAvatarBorderStyle(for: 0) == .default)
        #expect(style.speakerAvatarBorderColorHex(for: 0) == "#579DFF")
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
            backgroundHeight: 999,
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
        #expect(style.backgroundHeight == 320)
        #expect(style.backgroundWidth == 320)
        #expect(style.backgroundWidthMode == .fit)
        #expect(style.backgroundFitPreset == .fit60)
        #expect(style.speakerS1Prefix == "[S1]")
        #expect(style.speakerS2Prefix == "[S2]")
        #expect(style.speakerS3Prefix == "[S3]")
        #expect(style.speakerS1ColorHex == "#579DFF")
        #expect(style.speakerS2ColorHex == "#BBAADD")
        #expect(style.speakerS3ColorHex == "#FF9F2F")
        #expect(style.speakerS1Image == "")
        #expect(style.speakerS2Image == "")
        #expect(style.speakerS3Image == "")
        #expect(style.speakerS1AvatarShowsBorder == false)
        #expect(style.speakerS2AvatarShowsBorder == true)
        #expect(style.speakerS3AvatarShowsBorder == false)
        #expect(style.speakerS1AvatarCropMode == .circle)
        #expect(style.speakerS2AvatarCropMode == .circle)
        #expect(style.speakerS3AvatarCropMode == .circle)
        #expect(style.speakerAvatarCharacter(for: 0) == nil)
        #expect(style.speakerAvatarCharacter(for: 1) == nil)
        #expect(style.speakerAvatarCharacter(for: 2) == nil)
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

    @Test func integerControlDescriptorsOwnStyleAndPrefixRanges() {
        #expect(SubtitleStyleSettings.fontSizeControl.range == 10...100)
        #expect(SubtitleStyleSettings.lineSpacingControl.range == 0...50)
        #expect(SubtitleStyleSettings.verticalOffsetControl.range == -720...720)
        #expect(SubtitleStyleSettings.borderWidthControl.range == 0...20)
        #expect(SubtitleStyleSettings.shadowOffsetControl.range == -20...20)
        #expect(SubtitleStyleSettings.backgroundOpacityControl.step == 5)
        #expect(SubtitleStyleSettings.backgroundCornerRadiusControl.range == 0...80)
        #expect(SubtitleStyleSettings.backgroundMarginControl.step == 2)
        #expect(SubtitleStyleSettings.backgroundSizeControl.step == 10)
        #expect(SubtitleStyleSettings.backgroundFitControl.range == 50...100)
        #expect(
            SubtitlePrefixStyle.supportedBorderWidthRange
                == SubtitleStyleSettings.borderWidthControl.range
        )
        #expect(
            SubtitlePrefixStyle.supportedBackgroundMarginRange
                == SubtitleStyleSettings.backgroundMarginControl.range
        )
        #expect(SubtitleStyleSettings.verticalOffsetControl.clamped(-8) == -10)
        #expect(SubtitleStyleSettings.backgroundOpacityControl.clamped(66) == 65)
        #expect(SubtitleStyleSettings.backgroundMarginControl.clamped(11) == 12)
        #expect(SubtitleStyleSettings.backgroundSizeControl.clamped(315) == 320)
    }

    @Test func importedPostScriptFaceStaysExactAcrossPreviewAndExportResolution() {
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "CreatorDisplay-Regular",
                isBold: false
            ) == "CreatorDisplay-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.presentationFontName(
                for: "CreatorDisplay-Regular",
                isBold: true
            ) == "CreatorDisplay-Regular"
        )
    }

    @Test func importedFamilyAndDisplayAliasesNormalizeToExactPostScriptFace() {
        let imported = CustomFontAsset(
            id: "creator",
            filename: "font-creator.otf",
            displayName: "Creator Display Label",
            postScriptName: "CreatorDisplay-Regular",
            familyName: "Creator Display",
            createdAt: Date(timeIntervalSince1970: 1)
        )
        let snapshot = CustomFontLibrarySnapshot(importedFonts: [imported])

        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                "Creator Display",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
        )
        #expect(
            SubtitleStyleFontCatalog.normalizedFamily(
                "Creator Display Label",
                customSnapshot: snapshot
            ) == "CreatorDisplay-Regular"
        )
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
        var original = SubtitleStyleSettings(
            fontFamily: "Avenir Next",
            fontSize: 44,
            alignment: .left,
            iconAlignmentMode: .longestLine,
            usesSpeakerColorTags: true,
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
            isSpeakerEnabled: false,
            speakerS1Prefix: "[A]",
            speakerS2Prefix: "[B]",
            speakerS3Prefix: "[C]",
            speakerS1ColorHex: "#111111",
            speakerS2ColorHex: "#222222",
            speakerS3ColorHex: "#333333",
            speakerS1AvatarBackgroundColorHex: "#112233",
            speakerS3AvatarBackgroundColorHex: "#AABBCC"
        )
        original.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        original.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        original.setSpeakerAvatarCharacter(
            SpeakerAvatarCharacterReference(
                characterID: "face-woman-01",
                versionID: "3",
                isImported: true
            ),
            for: 1
        )
        original.setSpeakerAvatarDefaultSelection(
            SpeakerAvatarTileSelection(pack: .expression, tile: 12),
            for: 1
        )
        original.setSpeakerAvatarCropMode(.original, for: 0)
        original.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dashed,
                colorHex: "#FEDCBA",
                width: 5
            ),
            for: 0
        )
        original = original.normalized

        let data = try JSONEncoder().encode(original)
        let restored = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(restored == original)
        #expect(!restored.isSpeakerEnabled)
    }

    @Test func legacyStyleDefaultsSpeakerPresentationToEnabled() throws {
        let data = try #require("{\"speakerS1Prefix\":\"Host\"}".data(using: .utf8))
        let restored = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(restored.isSpeakerEnabled)
        #expect(restored.speakerS1Prefix == "Host")
    }

    @Test func legacyStyleDefaultsBackgroundHeightToZero() throws {
        let data = try #require(
            "{\"backgroundMargin\":10,\"backgroundWidth\":20}".data(using: .utf8)
        )
        let restored = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(restored.backgroundHeight == 0)
        #expect(restored.backgroundWidth == 20)
    }

    @Test func legacySingleAvatarTokensMigrateToNoAvatar() throws {
        let data = try #require(
            """
            {
              "speakerS1Image": "builtin:male_01_square",
              "speakerS2Image": "asset:old-import",
              "speakerS3Image": "🦊",
              "speakerS4Image": "person.fill"
            }
            """.data(using: .utf8)
        )
        let restored = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: data
        ).normalized

        for slot in SpeakerPresentation.slots.indices {
            #expect(restored.speakerImage(for: slot).isEmpty)
            #expect(restored.speakerAvatarCharacter(for: slot) == nil)
        }
    }

    @Test func transitionalPackTokenMigratesIntoVersionedConfiguration() throws {
        let token = SpeakerAvatarBuiltInPacks.defaultCharacter.storageToken
        let data = try #require(
            "{\"speakerS1Image\":\"\(token)\"}".data(using: .utf8)
        )
        let restored = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: data
        ).normalized

        #expect(
            restored.speakerAvatarCharacter(for: 0)
                == SpeakerAvatarBuiltInPacks.defaultCharacter
        )
        #expect(restored.speakerAvatarBehavior(for: 0).mode == .representative)
        #expect(restored.speakerS1Image.isEmpty)
    }

    @Test func avatarShapeIsProjectWideWhileBorderStyleRemainsPerSpeaker() throws {
        var style = SubtitleStyleSettings()
        style.setSpeakerAvatarCropMode(.original, for: 2)

        #expect(style.speakerAvatarProjectConfiguration.shape == .square)
        for slot in SpeakerPresentation.slots.indices {
            #expect(style.speakerAvatarCropMode(for: slot) == .original)
            #expect(style.speakerAvatarShowsBorder(for: slot))
        }

        style.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dashed,
                colorHex: "abcdef",
                width: 99
            ),
            for: 2
        )
        #expect(style.speakerAvatarBorderStyle(for: 2).lineStyle == .dashed)
        #expect(style.speakerAvatarBorderStyle(for: 2).colorHex == "#ABCDEF")
        #expect(style.speakerAvatarBorderStyle(for: 2).width == 8)

        style.setSpeakerAvatarCropMode(.none, for: 1)

        #expect(style.speakerAvatarProjectConfiguration.shape == .none)
        for slot in SpeakerPresentation.slots.indices {
            #expect(style.speakerAvatarCropMode(for: slot) == .none)
        }
        #expect(style.speakerAvatarBorderStyle(for: 2).lineStyle == .dashed)
        #expect(style.speakerAvatarBorderStyle(for: 2).colorHex == "#ABCDEF")
        #expect(style.speakerAvatarBorderStyle(for: 2).width == 8)

        let encoded = try JSONEncoder().encode(style.normalized)
        let restored = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: encoded
        ).normalized
        #expect(restored.speakerAvatarProjectConfiguration.shape == .none)
        #expect(restored.speakerAvatarBorderStyle(for: 2).lineStyle == .dashed)

        style.setSpeakerAvatarCropMode(.circle, for: 0)

        #expect(style.speakerAvatarProjectConfiguration.shape == .circle)
        for slot in SpeakerPresentation.slots.indices {
            #expect(style.speakerAvatarCropMode(for: slot) == .circle)
        }
        #expect(style.speakerAvatarBorderStyle(for: 2).lineStyle == .dashed)
        #expect(SpeakerAvatarProjectShape.circle.rawValue == "circle")
        #expect(SpeakerAvatarProjectShape.square.rawValue == "square")
    }

    @Test func legacyAvatarBorderBooleansMigrateIntoPerSpeakerStyles() throws {
        let data = try #require(
            """
            {
              "speakerS1AvatarShowsBorder": false,
              "speakerS2AvatarShowsBorder": true
            }
            """.data(using: .utf8)
        )
        let style = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: data
        ).normalized

        #expect(style.speakerAvatarBorderStyle(for: 0).lineStyle == .none)
        #expect(style.speakerAvatarBorderStyle(for: 1) == .default)
    }

    @Test func legacyAvatarCropModeMigratesIntoProjectWideShape() throws {
        for (rawValue, expectedShape) in [
            ("original", SpeakerAvatarProjectShape.square),
            ("none", SpeakerAvatarProjectShape.none),
            ("circle", SpeakerAvatarProjectShape.circle)
        ] {
            let data = try #require(
                "{\"speakerS1AvatarCropMode\":\"\(rawValue)\"}".data(using: .utf8)
            )
            let style = try JSONDecoder().decode(
                SubtitleStyleSettings.self,
                from: data
            ).normalized

            #expect(style.speakerAvatarProjectConfiguration.shape == expectedShape)
            #expect(style.speakerAvatarCropMode(for: 0) == expectedShape.cropMode)
        }
    }

    @Test func avatarBackgroundRemainsPerSpeaker() {
        var style = SubtitleStyleSettings()
        style.setSpeakerAvatarBackgroundColorHex("#112233", for: 0)
        style.setSpeakerAvatarBackgroundColorHex("", for: 1)
        style.setSpeakerAvatarBackgroundColorHex("aabbcc", for: 2)

        #expect(style.speakerAvatarBackgroundColorHex(for: 0) == "#112233")
        #expect(style.speakerAvatarBackgroundColorHex(for: 1).isEmpty)
        #expect(style.speakerAvatarBackgroundColorHex(for: 2) == "#AABBCC")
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

    @Test func disabledSpeakerPresentationHidesPresentationColorWithoutDeletingStoredColor() {
        let style = SubtitleStyleSettings(
            isSpeakerEnabled: false,
            speakerS1ColorHex: "#ABCDEF"
        ).normalized

        #expect(style.speakerColorHex(forSpeakerID: "00") == nil)
        #expect(style.speakerColorHex(for: 0) == "#ABCDEF")
        #expect(style.srtColorMapByHex["#ABCDEF"] == "00")
    }
}
