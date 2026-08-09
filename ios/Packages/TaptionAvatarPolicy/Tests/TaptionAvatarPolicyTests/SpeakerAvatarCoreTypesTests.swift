import Testing
import TaptionAvatarPolicy

struct SpeakerAvatarCoreTypesTests {
    @Test func exposesTheFrozenPublicContractVersion() {
        #expect(TaptionAvatarPolicyVersion.current == "01.00.00")
    }

    @Test func normalizesPartialCapabilitiesAndDetectsStaticPacks() {
        let capabilities = SpeakerAvatarPackCapabilities(
            talkingTiles: [25, 1, 7, 7, 0, 26],
            expressionTiles: [4, 2, 4]
        )

        #expect(capabilities.talkingTiles == [1, 7, 25])
        #expect(capabilities.expressionTiles == [2, 4])
        #expect(capabilities.supportsAutomaticTalking)
        #expect(capabilities.hasExpressions)
        #expect(
            capabilities.contains(
                SpeakerAvatarTileSelection(pack: .talking, tile: 7)
            )
        )
        #expect(
            !capabilities.contains(
                SpeakerAvatarTileSelection(pack: .expression, tile: 7)
            )
        )

        #expect(!SpeakerAvatarPackCapabilities.representativeOnly.supportsAutomaticTalking)
        #expect(!SpeakerAvatarPackCapabilities.representativeOnly.hasExpressions)
    }

    @Test func frameAndTransitionTokensRoundTripImportedIdentity() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "My Avatar",
            versionID: "Version 1",
            isImported: true
        )
        let outgoing = SpeakerAvatarTileSelection(pack: .talking, tile: 3)
        let incoming = SpeakerAvatarTileSelection(pack: .expression, tile: 22)

        let frame = SpeakerAvatarFrameToken.make(
            character: character,
            selection: outgoing
        )
        let parsedFrame = try #require(SpeakerAvatarFrameToken.parse(frame))
        #expect(parsedFrame.character == character)
        #expect(parsedFrame.selection == outgoing)

        let transition = SpeakerAvatarTransitionToken.make(
            character: character,
            outgoing: outgoing,
            incoming: incoming,
            progress: 0.5
        )
        let parsedTransition = try #require(
            SpeakerAvatarTransitionToken.parse(transition)
        )
        #expect(parsedTransition.character == character)
        #expect(parsedTransition.outgoing == outgoing)
        #expect(parsedTransition.incoming == incoming)
        #expect(parsedTransition.progressStep == 1)
    }

    @Test func stableHashRemainsDeterministic() {
        #expect(SpeakerAvatarStableHash.text("Taption") == 9_165_677_823_647_213_404)
        #expect(
            SpeakerAvatarStableHash.combine(0x54415054494F4E, 4)
                == SpeakerAvatarStableHash.combine(0x54415054494F4E, 4)
        )
        #expect(
            SpeakerAvatarStableHash.combine(0x54415054494F4E, 4)
                != SpeakerAvatarStableHash.combine(0x54415054494F4E, 5)
        )
    }
}
