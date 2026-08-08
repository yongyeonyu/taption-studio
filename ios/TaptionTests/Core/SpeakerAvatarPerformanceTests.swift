import Foundation
import Testing
@testable import Taption

struct SpeakerAvatarPerformanceTests {
    @Test func decodedCharacterReferenceNormalizesStorageIdentifiers() throws {
        let decoded = try JSONDecoder().decode(
            SpeakerAvatarCharacterReference.self,
            from: Data(
                #"{"characterID":"../../Owner Cat","versionID":"../V 1","isImported":true}"#.utf8
            )
        )

        #expect(decoded.characterID == "....ownercat")
        #expect(decoded.versionID == "..v1")
        #expect(decoded.storageToken == "avatar-character:imported:....ownercat:..v1")
        #expect(!decoded.characterID.contains("/"))
        #expect(!decoded.versionID.contains("/"))
    }

    @Test func representativeModeAlwaysUsesTalkingTileOne() throws {
        let settings = avatarSettings(mode: .representative)
        let segment = subtitle(start: 0, end: 4)

        for frame in [0, 1, 29, 60, 119] {
            let presentation = try #require(
                SpeakerAvatarFrameResolver.presentation(
                    segment: segment,
                    lineIndex: 0,
                    settings: settings,
                    projectFrame: frame,
                    fps: 30
                )
            )
            #expect(presentation.selection == talking(1))
            #expect(presentation.outgoingSelection == nil)
        }
    }

    @Test func manualCueSelectionOverridesAIAndSpeakerDefaultUntilAuto() throws {
        var settings = avatarSettings(mode: .automatic)
        settings.setSpeakerAvatarDefaultSelection(
            SpeakerAvatarTileSelection(pack: .expression, tile: 4),
            for: 0
        )
        let ai = SpeakerAvatarAIExpression(
            selection: SpeakerAvatarTileSelection(pack: .expression, tile: 9),
            confidence: 0.95,
            highlightStartFrameOffset: 0,
            highlightDurationFrames: 120,
            detectedLanguage: "ko",
            analyzerVersion: "test"
        )
        let manual = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(pack: .expression, tile: 21),
            aiExpression: ai,
            animationSeed: 77
        )
        let manualSegment = subtitle(start: 0, end: 4, performance: manual)
        let manualPresentation = try #require(
            SpeakerAvatarFrameResolver.presentation(
                segment: manualSegment,
                lineIndex: 0,
                settings: settings,
                projectFrame: 30,
                fps: 30
            )
        )
        #expect(manualPresentation.selection == expression(21))

        let auto = SpeakerAvatarCuePerformance(
            modeOverride: .automatic,
            manualSelection: nil,
            aiExpression: ai,
            animationSeed: 77
        )
        let autoPresentation = try #require(
            SpeakerAvatarFrameResolver.presentation(
                segment: subtitle(start: 0, end: 4, performance: auto),
                lineIndex: 0,
                settings: settings,
                projectFrame: 30,
                fps: 30
            )
        )
        #expect(autoPresentation.selection == expression(9))
    }

    @Test func automaticSequenceIsIdenticalAfterProjectRoundTrip() throws {
        let settings = avatarSettings(mode: .automatic, seed: 0x1234_5678)
        let segment = subtitle(
            start: 2,
            end: 8,
            performance: SpeakerAvatarCuePerformance(
                modeOverride: .automatic,
                animationSeed: 0xABCD
            )
        )
        let encoder = JSONEncoder()
        let restoredSettings = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: encoder.encode(settings)
        )
        let restoredSegment = try JSONDecoder().decode(
            SubtitleSegment.self,
            from: encoder.encode(segment)
        )

        for frame in 60..<240 {
            let original = SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            )
            let restored = SpeakerAvatarFrameResolver.presentation(
                segment: restoredSegment,
                lineIndex: 0,
                settings: restoredSettings,
                projectFrame: frame,
                fps: 30
            )
            #expect(restored == original)
        }
    }

    @Test func adjacentCuesForSameSpeakerContinueAbsoluteSequence() throws {
        let settings = avatarSettings(mode: .automatic, seed: 901)
        let longCue = subtitle(start: 0, end: 2)
        let adjacentCue = subtitle(start: 1, end: 2)

        for frame in 30..<60 {
            let continuous = SpeakerAvatarFrameResolver.presentation(
                segment: longCue,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            )
            let adjacent = SpeakerAvatarFrameResolver.presentation(
                segment: adjacentCue,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            )
            #expect(adjacent == continuous)
        }
    }

    @Test func automaticTalkingTileNeverRepeatsThreeSteps() throws {
        let settings = avatarSettings(mode: .automatic, seed: 44)
        let segment = subtitle(start: 0, end: 30)
        let framesPerStep = 5
        var tiles: [SpeakerAvatarTileSelection] = []

        for step in 0..<150 {
            let presentation = try #require(
                SpeakerAvatarFrameResolver.presentation(
                    segment: segment,
                    lineIndex: 0,
                    settings: settings,
                    projectFrame: (step * framesPerStep) + 2,
                    fps: 30
                )
            )
            tiles.append(presentation.selection)
        }

        for index in 2..<tiles.count {
            #expect(!(tiles[index] == tiles[index - 1] && tiles[index] == tiles[index - 2]))
        }
    }

    @Test func changedTalkingTilesCrossfadeForExactlyTwoSourceFrames() throws {
        let settings = avatarSettings(mode: .automatic, seed: 73)
        let segment = subtitle(start: 0, end: 12)
        let framesPerStep = 5
        var changedStep: Int?

        for step in 1..<60 {
            let presentation = try #require(
                SpeakerAvatarFrameResolver.presentation(
                    segment: segment,
                    lineIndex: 0,
                    settings: settings,
                    projectFrame: step * framesPerStep,
                    fps: 30
                )
            )
            if presentation.outgoingSelection != nil {
                changedStep = step
                break
            }
        }
        let step = try #require(changedStep)
        let first = try #require(presentation(
            segment: segment,
            settings: settings,
            frame: step * framesPerStep
        ))
        let second = try #require(presentation(
            segment: segment,
            settings: settings,
            frame: (step * framesPerStep) + 1
        ))
        let settled = try #require(presentation(
            segment: segment,
            settings: settings,
            frame: (step * framesPerStep) + 2
        ))

        #expect(first.outgoingSelection != nil)
        #expect(first.transitionProgress == 0.5)
        #expect(second.outgoingSelection != nil)
        #expect(second.transitionProgress == 1)
        #expect(settled.outgoingSelection == nil)
    }

    @Test func cuesShorterThanHalfSecondUseOneDeterministicStill() throws {
        let settings = avatarSettings(mode: .automatic, seed: 11)
        let segment = subtitle(start: 1, end: 1.4)
        let presentations = (30..<42).compactMap {
            SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: 0,
                settings: settings,
                projectFrame: $0,
                fps: 30
            )
        }

        #expect(Set(presentations.map(\.renderKey)).count == 1)
        #expect(presentations.allSatisfy { $0.outgoingSelection == nil })
    }

    @Test func expressionAnalyzerUsesOnlyHighConfidenceCoreTen() throws {
        let high = try #require(
            SpeakerAvatarExpressionAnalyzer.analyze(
                text: "정말 최고야! 너무 행복해!",
                voiceEnvelope: nil,
                segmentDurationFrames: 90,
                fps: 30
            )
        )
        let low = SpeakerAvatarExpressionAnalyzer.analyze(
            text: "table lamp coordinate",
            voiceEnvelope: nil,
            segmentDurationFrames: 90,
            fps: 30
        )
        let automaticTiles = SpeakerAvatarExpressionCatalog.descriptors
            .filter(\.automaticCore)
            .map(\.tile)

        #expect(high.confidence >= SpeakerAvatarExpressionAnalyzer.automaticConfidenceThreshold)
        #expect(automaticTiles.contains(high.selection.tile))
        #expect(low == nil)
        #expect(SpeakerAvatarExpressionCatalog.descriptors.count == 25)
        #expect(Array(automaticTiles) == Array(1...10))
        #expect(
            SpeakerAvatarExpressionCatalog.descriptors.filter { $0.tile <= 15 }.count
                == 15
        )
        #expect(
            SpeakerAvatarExpressionCatalog.descriptors.filter { $0.tile >= 16 }.count
                == 10
        )
    }

    private func avatarSettings(
        mode: SpeakerAvatarPlaybackMode,
        seed: UInt64 = 123
    ) -> SubtitleStyleSettings {
        var settings = SubtitleStyleSettings()
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        settings.setSpeakerAvatarPlaybackMode(mode, for: 0)
        settings.speakerAvatarProjectConfiguration.updateBehavior(for: 0) {
            $0.animationSeed = seed
        }
        return settings.normalized
    }

    private func subtitle(
        start: TimeInterval,
        end: TimeInterval,
        performance: SpeakerAvatarCuePerformance? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: 1,
            start: start,
            end: end,
            text: "Speaker line",
            speaker: "00",
            speakerLineAssignments: ["00"],
            speakerAvatarLinePerformances: performance.map { [$0] }
        )
    }

    private func presentation(
        segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        frame: Int
    ) -> SpeakerAvatarResolvedPresentation? {
        SpeakerAvatarFrameResolver.presentation(
            segment: segment,
            lineIndex: 0,
            settings: settings,
            projectFrame: frame,
            fps: 30
        )
    }

    private func talking(_ tile: Int) -> SpeakerAvatarTileSelection {
        SpeakerAvatarTileSelection(pack: .talking, tile: tile)
    }

    private func expression(_ tile: Int) -> SpeakerAvatarTileSelection {
        SpeakerAvatarTileSelection(pack: .expression, tile: tile)
    }
}
