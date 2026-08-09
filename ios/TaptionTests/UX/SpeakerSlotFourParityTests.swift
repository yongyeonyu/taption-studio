import Foundation
import Testing
@testable import Taption

/// Owner 2026-07-29: "자막 - 화자 메뉴에 S4도 추가."
///
/// The diarization cap went 3 -> 4 while several surfaces still enumerated only
/// three slots, so an S4 row could be produced by 영상 분석 but never tapped to,
/// never styled, and never fully round-tripped. These tests pin S4 as a
/// first-class peer of S1…S3 so a re-introduced literal 3 fails here instead of
/// in the field.
struct SpeakerSlotFourParityTests {
    // MARK: - Tap cycle

    @Test func speakerDirectAssignmentCoversEveryPresentationSlot() {
        #expect(
            SpeakerPresentation.directAssignmentSlots.map(\.id)
                == SpeakerPresentation.slots.map(\.id)
        )
        #expect(SpeakerPresentation.directAssignmentSlots.count == 4)
    }

    @Test func badgeTapCycleVisitsEverySlotExactlyOnceBeforeWrapping() {
        var visited: [String] = []
        var current: String? = nil
        for _ in SpeakerPresentation.slots.indices {
            let next = SpeakerPresentation.nextSpeakerID(after: current)
            visited.append(next)
            current = next
        }
        #expect(Set(visited) == Set(SpeakerPresentation.slots.map(\.id)))
        #expect(SpeakerPresentation.nextSpeakerID(after: current) == visited[0])
    }

    @Test func lineTapCycleVisitsEverySlotAndUnassigned() {
        var visited: [String?] = []
        var current: String? = nil
        for _ in 0...SpeakerPresentation.slots.count {
            let next = SpeakerPresentation.nextLineSpeakerID(after: current)
            visited.append(next)
            current = next
        }
        #expect(visited.compactMap { $0 } == SpeakerPresentation.slots.map(\.id))
        #expect(visited.last == .some(nil))
    }

    // MARK: - Style customization

    /// Every slot keeps its own prefix/character/color/background/border.
    /// Shape remains deliberately project-wide.
    @Test func styleSettingsCustomizeEverySlotIndependently() {
        var style = SubtitleStyleSettings.desktopDefault
        let colors = ["#111111", "#222222", "#333333", "#444444"]
        for index in SpeakerPresentation.slots.indices {
            style.setSpeakerPrefix("P\(index)", for: index)
            style.setSpeakerAvatarCharacter(
                SpeakerAvatarCharacterReference(
                    characterID: "slot-\(index)",
                    versionID: "1",
                    isImported: true
                ),
                for: index
            )
            style.setSpeakerColorHex(colors[index], for: index)
            style.setSpeakerAvatarBackgroundColorHex(colors[index], for: index)
        }
        style.setSpeakerAvatarCropMode(.original, for: 3)

        for index in SpeakerPresentation.slots.indices {
            #expect(style.speakerPrefix(for: index) == "P\(index)")
            #expect(
                style.speakerAvatarCharacter(for: index)?.characterID
                    == "slot-\(index)"
            )
            #expect(style.speakerColorHex(for: index) == colors[index])
            #expect(style.speakerAvatarBackgroundColorHex(for: index) == colors[index])
            #expect(style.speakerAvatarCropMode(for: index) == .original)
            #expect(style.speakerAvatarShowsBorder(for: index))
        }
        #expect(style.speakerS4Prefix == "P3")
        #expect(style.speakerS4Image == "")
        #expect(style.speakerS4ColorHex == "#444444")
        #expect(style.speakerS3Prefix == "P2")
    }

    /// Owner build 38: the per-speaker 접두어 style is a slot-indexed value like
    /// every other speaker customization, so S4 must own its own copy instead of
    /// falling into S3's through a `default:` branch.
    @Test func prefixStyleCustomizesEverySlotIndependently() {
        var style = SubtitleStyleSettings.desktopDefault
        for index in SpeakerPresentation.slots.indices {
            style.setSpeakerPrefixStyle(
                SubtitlePrefixStyle(
                    usesCustomFont: true,
                    fontSize: 20 + index,
                    usesCustomTextColor: true,
                    textColorHex: "#00000\(index)",
                    isBackgroundEnabled: index.isMultiple(of: 2)
                ),
                for: index
            )
        }

        for index in SpeakerPresentation.slots.indices {
            let prefixStyle = style.speakerPrefixStyle(for: index)
            #expect(prefixStyle.fontSize == 20 + index)
            #expect(prefixStyle.textColorHex == "#00000\(index)")
            #expect(prefixStyle.isBackgroundEnabled == index.isMultiple(of: 2))
        }
        #expect(style.speakerS4PrefixStyle.fontSize == 23)
        #expect(style.speakerS3PrefixStyle.fontSize == 22)
    }

    @Test func styleSettingsDefaultSpeakerFourMatchesPresentationSlot() {
        let style = SubtitleStyleSettings.desktopDefault
        #expect(style.speakerS4Prefix == "")
        #expect(style.speakerS4Image == "")
        #expect(style.speakerS4ColorHex == SpeakerPresentation.slots[3].colorHex)
        #expect(style.speakerS4AvatarShowsBorder == true)
        #expect(style.speakerS4AvatarCropMode == .circle)
        for index in SpeakerPresentation.slots.indices {
            #expect(style.speakerColorHex(for: index) == SpeakerPresentation.slots[index].colorHex)
        }
    }

    @Test func styleSettingsRoundTripSpeakerFourThroughCodable() throws {
        var style = SubtitleStyleSettings.desktopDefault
        style.setSpeakerPrefix("Narrator", for: 3)
        let character = SpeakerAvatarCharacterReference(
            characterID: "face-character-02",
            versionID: "4",
            isImported: true
        )
        style.setSpeakerAvatarCharacter(character, for: 3)
        style.setSpeakerAvatarPlaybackMode(.automatic, for: 3)
        style.setSpeakerColorHex("#0A0B0C", for: 3)
        style.setSpeakerAvatarCropMode(.original, for: 3)
        style.setSpeakerAvatarBackgroundColorHex("#102030", for: 3)
        style.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dotted,
                colorHex: "#405060",
                width: 6
            ),
            for: 3
        )
        style = style.normalized

        let data = try JSONEncoder().encode(style)
        let decoded = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(decoded.speakerS4Prefix == "Narrator")
        #expect(decoded.speakerAvatarCharacter(for: 3) == character)
        #expect(decoded.speakerAvatarBehavior(for: 3).mode == .automatic)
        #expect(decoded.speakerS4ColorHex == "#0A0B0C")
        #expect(decoded.speakerS4AvatarCropMode == .original)
        #expect(decoded.speakerAvatarBackgroundColorHex(for: 3) == "#102030")
        #expect(decoded.speakerAvatarShowsBorder(for: 3))
        #expect(decoded.speakerAvatarBorderStyle(for: 3).lineStyle == .dotted)
        #expect(decoded.speakerAvatarBorderColorHex(for: 3) == "#405060")
        #expect(decoded.speakerAvatarBorderStyle(for: 3).width == 6)
        #expect(decoded == style)
    }

    /// A settings file written before S4 existed must still open, with S4 on its
    /// documented defaults rather than on S3's values.
    @Test func styleSettingsDecodeLegacyPayloadWithoutSpeakerFour() throws {
        let legacy = """
        {
          "speakerS1Prefix": "A",
          "speakerS2Prefix": "B",
          "speakerS3Prefix": "C",
          "speakerS3ColorHex": "#654321",
          "speakerS3Image": "legacy.avatar"
        }
        """
        let decoded = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: Data(legacy.utf8)
        )
        #expect(decoded.speakerS3Prefix == "C")
        #expect(decoded.speakerS4Prefix == "")
        #expect(decoded.speakerS4Image == "")
        #expect(decoded.speakerS4ColorHex == SpeakerPresentation.slots[3].colorHex)
    }

    // MARK: - Decorated text (prefix + avatar on the canvas)

    @Test func decoratedTextDecoratesSpeakerFourLikeTheOtherSlots() {
        var style = SubtitleStyleSettings.desktopDefault
        for index in SpeakerPresentation.slots.indices {
            style.setSpeakerPrefix("P\(index):", for: index)
            style.setSpeakerAvatarCharacter(
                SpeakerAvatarCharacterReference(
                    characterID: "slot-\(index)",
                    versionID: "1",
                    isImported: true
                ),
                for: index
            )
        }

        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            let segment = SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "line",
                speaker: slot.id
            )
            let lines = SpeakerDecoratedTextLayout.lines(
                for: segment,
                settings: style,
                isPremiumActive: true
            )
            #expect(lines.first?.speakerSlot?.id == slot.id)
            #expect(lines.first?.prefixText == "P\(index):")
            #expect(
                SpeakerAvatarFrameToken.parse(lines.first?.avatarToken ?? "")?
                    .character.characterID == "slot-\(index)"
            )
            #expect(lines.first?.avatarCropMode == .circle)
            #expect(lines.first?.avatarShowsBorder == true)
        }
    }

    // MARK: - SRT round trip

    @Test func srtColorMapResolvesEverySlotWithDistinctColors() {
        var style = SubtitleStyleSettings.desktopDefault
        let colors = ["#111111", "#222222", "#333333", "#444444"]
        for index in SpeakerPresentation.slots.indices {
            style.setSpeakerColorHex(colors[index], for: index)
        }
        let map = style.normalized.srtColorMapByHex
        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            let hex = SRTSpeakerColorCodec.normalizedColorHex(colors[index])
            #expect(map[hex] == slot.id)
        }
    }

    /// Opening S4 for customization makes a color clash reachable. The map must
    /// resolve it deterministically — lowest slot index wins — instead of
    /// depending on dictionary insertion order.
    @Test func srtColorMapPrefersLowestSlotWhenTwoSpeakersShareAColor() {
        var style = SubtitleStyleSettings.desktopDefault
        style.setSpeakerColorHex(SpeakerPresentation.slots[3].colorHex, for: 0)
        let normalized = style.normalized

        #expect(normalized.hasDuplicateSpeakerColors)
        let clash = SRTSpeakerColorCodec.normalizedColorHex(SpeakerPresentation.slots[3].colorHex)
        #expect(normalized.srtColorMapByHex[clash] == "00")
        #expect(SubtitleStyleSettings.desktopDefault.hasDuplicateSpeakerColors == false)
        #expect(
            SubtitleStyleSettings.desktopDefault.srtColorMapByHex[clash] == "03"
        )
    }

    @Test func metadataSidecarPersistsAppearanceSetOnlyOnSpeakerFour() {
        var style = SubtitleStyleSettings.desktopDefault
        #expect(style.hasSpeakerAppearanceCustomization == false)
        style.setSpeakerPrefix("Guest", for: 3)
        #expect(style.hasSpeakerAppearanceCustomization)

        var avatarOnly = SubtitleStyleSettings.desktopDefault
        avatarOnly.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 3
        )
        #expect(avatarOnly.hasSpeakerAppearanceCustomization)
    }

    // MARK: - Source tripwires

    /// The customization list and the color-mapping list must stay derived from
    /// `SpeakerPresentation.slots`. `ForEach(0..<3)` here was exactly what left
    /// S4 unstylable while every other resource for it already shipped.
    @Test func speakerStyleMenuEnumeratesSlotsInsteadOfALiteralCount() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift")
        #expect(source.contains("ForEach(Array(SpeakerPresentation.slots.enumerated())"))
        #expect(source.contains("ForEach(0..<3") == false)
        #expect(source.contains("ForEach(0..<4") == false)
        #expect(source.contains("SpeakerPresentation.slots.prefix(") == false)
    }

    /// The on-device beta gate used to accept only ["00","01","02"], so it would
    /// have reported a correct four-speaker run as a failure.
    @Test func betaDeviceSpeakerGateDerivesItsAcceptedIDs() throws {
        let source = try Self.sourceFile("Taption/test/BetaDeviceTestRunner+SpeakerDiarization.swift")
        #expect(source.contains("[\"00\", \"01\", \"02\"]") == false)
        #expect(source.contains("OnDeviceSpeakerDiarizer.maximumSpeakerCount"))
    }

    @Test func diarizationCapAndPresentationSlotsAgreeOnFour() {
        #expect(OnDeviceSpeakerDiarizer.maximumSpeakerCount == 4)
        #expect(SpeakerPresentation.slots.count >= OnDeviceSpeakerDiarizer.maximumSpeakerCount)
        #expect(SpeakerPresentation.directAssignmentSlots.count >= OnDeviceSpeakerDiarizer.maximumSpeakerCount)
    }

    // MARK: - helpers

    private static func sourceFile(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
