import Foundation
import Testing
@testable import Taption

/// Owner 2026-07-30 (clarified via multiple-choice): "화자 목소리 학습 메뉴" means
/// remembering a typed name and a chosen emoji/avatar per S1…S4 for the life of
/// the project — not voice-print recognition. The name/avatar storage
/// (`SubtitleStyleSettings.speakerPrefix`/`speakerImage`) and its project-bundle
/// persistence already shipped; these tests pin the lookup-by-speaker-id
/// helpers that the editor row badge and its picker now read so a name/emoji
/// set in 자막 > 화자 actually reaches those surfaces.
struct SpeakerNameAndAvatarMemoryTests {
    @Test func displayNameIsNilUntilAPrefixIsSet() {
        let style = SubtitleStyleSettings.desktopDefault
        for slot in SpeakerPresentation.slots {
            #expect(style.speakerDisplayName(forSpeakerID: slot.id) == nil)
        }
        #expect(style.speakerDisplayName(forSpeakerID: nil) == nil)
        #expect(style.speakerDisplayName(forSpeakerID: "not-a-slot") == nil)
    }

    @Test func displayNameReflectsTheStoredPrefixPerSlot() {
        var style = SubtitleStyleSettings.desktopDefault
        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            style.setSpeakerPrefix("Name\(index)", for: index)
            #expect(style.speakerDisplayName(forSpeakerID: slot.id) == "Name\(index)")
        }
    }

    @Test func displayNameTrimsWhitespaceOnlyPrefixBackToNil() {
        var style = SubtitleStyleSettings.desktopDefault
        style.setSpeakerPrefix("   ", for: 0)
        #expect(style.speakerDisplayName(forSpeakerID: SpeakerPresentation.slots[0].id) == nil)
    }

    @Test func avatarTokenIsNilUntilAnImageIsSet() {
        let style = SubtitleStyleSettings.desktopDefault
        for slot in SpeakerPresentation.slots {
            #expect(style.speakerAvatarToken(forSpeakerID: slot.id) == nil)
        }
    }

    @Test func avatarTokenReflectsTheStoredImagePerSlot() {
        var style = SubtitleStyleSettings.desktopDefault
        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            let character = SpeakerAvatarCharacterReference(
                characterID: "slot-\(index)",
                versionID: "1",
                isImported: true
            )
            style.setSpeakerAvatarCharacter(character, for: index)
            let token = style.speakerAvatarToken(forSpeakerID: slot.id)
            #expect(SpeakerAvatarFrameToken.parse(token ?? "")?.character == character)
            #expect(
                SpeakerAvatarFrameToken.parse(token ?? "")?.selection
                    == SpeakerAvatarTileSelection(pack: .talking, tile: 1)
            )
        }
    }

    /// The S4 style-panel bug this session fixed alongside the name/avatar
    /// work: the customization list stopped at three slots (a stale
    /// `ForEach(0..<3)` behind a comment claiming otherwise), so index 3 was
    /// unreachable even though `SubtitleStyleSettings` already stored it.
    @Test func styleMenuSourceEnumeratesAllFourSlotsNotALiteralThree() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"),
            encoding: .utf8
        )
        #expect(source.contains("ForEach(0..<3") == false)
        #expect(source.contains("ForEach(Array(SpeakerPresentation.slots.enumerated())"))
    }

    @Test func directAssignmentSlotsCoverAllFourAfterTheFix() {
        #expect(SpeakerPresentation.directAssignmentSlots.count == 4)
        #expect(SpeakerPresentation.directAssignmentSlots.map(\.id) == SpeakerPresentation.slots.map(\.id))
    }
}
