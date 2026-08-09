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

    @Test func stylePreviewTalkingSequenceDeterministicallyCyclesThroughAllTwentyFiveTiles() throws {
        let settings = avatarSettings(mode: .automatic, seed: 0xCA7)
        let firstPass = try (0..<125).map { frame in
            try #require(
                SpeakerAvatarFrameResolver.previewPresentation(
                    settings: settings,
                    speakerIndex: 0,
                    previewFrame: frame,
                    fps: 30
                )
            )
        }
        let secondPass = try (0..<125).map { frame in
            try #require(
                SpeakerAvatarFrameResolver.previewPresentation(
                    settings: settings,
                    speakerIndex: 0,
                    previewFrame: frame,
                    fps: 30
                )
            )
        }

        #expect(firstPass == secondPass)
        #expect(Set(firstPass.map(\.selection.tile)) == Set(1...25))
        #expect(Set([1, 6, 11, 16, 21]).isSubset(of: Set(firstPass.map(\.selection.tile))))
    }

    @Test func staticImportedPackCannotAnimateEvenWhenStoredModeIsAutomatic() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "static-performance-\(UUID().uuidString)",
            versionID: "1",
            isImported: true
        )
        let manifest = SpeakerAvatarPackManifest(
            character: character,
            displayName: "Static",
            category: .character,
            talkingTiles: [1],
            expressionTiles: []
        )
        SpeakerAvatarPackCapabilityRegistry.shared.register(manifest)
        defer { SpeakerAvatarPackCapabilityRegistry.shared.unregister(character) }
        let settings = avatarSettings(
            mode: .automatic,
            seed: 0x51A71C,
            character: character
        )
        let segment = subtitle(start: 0, end: 4)

        for frame in 0..<120 {
            let timeline = try #require(SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            ))
            let preview = try #require(SpeakerAvatarFrameResolver.previewPresentation(
                settings: settings,
                speakerIndex: 0,
                previewFrame: frame,
                fps: 30
            ))
            #expect(timeline.selection == talking(1))
            #expect(timeline.outgoingSelection == nil)
            #expect(preview.selection == talking(1))
            #expect(preview.outgoingSelection == nil)
        }
    }

    @Test func partialTalkingPackUsesOnlyPopulatedTilesInDeterministicOrder() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "partial-performance-\(UUID().uuidString)",
            versionID: "1",
            isImported: true
        )
        let populated = Set([1, 2, 7])
        SpeakerAvatarPackCapabilityRegistry.shared.register(SpeakerAvatarPackManifest(
            character: character,
            displayName: "Partial",
            category: .character,
            talkingTiles: Array(populated),
            expressionTiles: []
        ))
        defer { SpeakerAvatarPackCapabilityRegistry.shared.unregister(character) }
        let settings = avatarSettings(
            mode: .automatic,
            seed: 0xA11CE,
            character: character
        )
        let segment = subtitle(start: 0, end: 8, text: "partial talking pack")

        let firstPass = try (0..<240).map { frame in
            try #require(SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            )).selection
        }
        let secondPass = try (0..<240).map { frame in
            try #require(SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: 0,
                settings: settings,
                projectFrame: frame,
                fps: 30
            )).selection
        }

        #expect(firstPass == secondPass)
        #expect(Set(firstPass.map(\.tile)).isSubset(of: populated))
        #expect(Set(firstPass.map(\.tile)).count > 1)
    }

    @Test func unavailableExpressionSelectionFallsBackToTalkingRepresentative() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "no-expression-\(UUID().uuidString)",
            versionID: "1",
            isImported: true
        )
        SpeakerAvatarPackCapabilityRegistry.shared.register(SpeakerAvatarPackManifest(
            character: character,
            displayName: "No Expression",
            category: .character,
            talkingTiles: [1, 2],
            expressionTiles: []
        ))
        defer { SpeakerAvatarPackCapabilityRegistry.shared.unregister(character) }
        var settings = avatarSettings(
            mode: .manual,
            character: character
        )
        settings.setSpeakerAvatarDefaultSelection(expression(4), for: 0)

        let resolved = try #require(SpeakerAvatarFrameResolver.presentation(
            segment: subtitle(start: 0, end: 2),
            lineIndex: 0,
            settings: settings,
            projectFrame: 10,
            fps: 30
        ))

        #expect(resolved.selection == talking(1))
        #expect(resolved.outgoingSelection == nil)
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
        let longCue = subtitle(start: 0, end: 2, text: "abcdefghijkl")
        let adjacentCue = subtitle(start: 1, end: 2, text: "abcdef")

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
        let segment = subtitle(
            start: 0,
            end: 30,
            text: String(repeating: "a", count: 180)
        )
        let framesPerStep = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: segment.text,
            durationFrames: 900,
            fps: 30
        )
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
        let segment = subtitle(
            start: 0,
            end: 12,
            text: String(repeating: "a", count: 72)
        )
        let framesPerStep = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: segment.text,
            durationFrames: 360,
            fps: 30
        )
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

    @Test func automaticCadenceTracksSubtitleSpeedOnWholeSourceFrames() throws {
        let settings = avatarSettings(mode: .automatic, seed: 418)
        let slow = subtitle(start: 0, end: 4, text: "slow")
        let fast = subtitle(
            start: 0,
            end: 4,
            text: String(repeating: "f", count: 40)
        )
        let slowStepFrames = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: slow.text,
            durationFrames: 120,
            fps: 30
        )
        let fastStepFrames = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: fast.text,
            durationFrames: 120,
            fps: 30
        )

        #expect(slowStepFrames == 10)
        #expect(fastStepFrames == 3)

        let slowChanges = try selectionChangeFrames(
            segment: slow,
            settings: settings,
            frameRange: 0..<120
        )
        let fastChanges = try selectionChangeFrames(
            segment: fast,
            settings: settings,
            frameRange: 0..<120
        )

        #expect(fastChanges.count > slowChanges.count)
        #expect(slowChanges.allSatisfy { $0.isMultiple(of: slowStepFrames) })
        #expect(fastChanges.allSatisfy { $0.isMultiple(of: fastStepFrames) })
    }

    @Test func voiceEnvelopeSamplingUsesSourceFrameOffsets() throws {
        let envelope = SpeakerAvatarVoiceEnvelope(samples: [0, 128, 255])

        #expect(envelope.normalizedEnergy(atFrameOffset: 0, fps: 30) == 0)
        #expect(envelope.normalizedEnergy(atFrameOffset: 2, fps: 30) == 0)
        #expect(
            try #require(envelope.normalizedEnergy(atFrameOffset: 3, fps: 30))
                == Double(128) / 255
        )
        #expect(envelope.normalizedEnergy(atFrameOffset: 5, fps: 30) == 1)
    }

    @Test func voiceEnvelopeUsesAggressiveFourStepMouthResponse() {
        let envelope = SpeakerAvatarVoiceEnvelope(samples: [0, 64, 128, 255])

        #expect(envelope.responsiveMouthIntensity(atFrameOffset: 0, fps: 30) == 1)
        #expect(envelope.responsiveMouthIntensity(atFrameOffset: 3, fps: 30) == 2)
        #expect(envelope.responsiveMouthIntensity(atFrameOffset: 5, fps: 30) == 3)
        #expect(envelope.responsiveMouthIntensity(atFrameOffset: 8, fps: 30) == 4)
    }

    @Test func authoritativeVoiceActivityUsesExactSourceFrameOffsets() {
        let envelope = SpeakerAvatarVoiceEnvelope(
            samples: [255, 255],
            voiceActivityFrames: [0, 0, 255, 255, 0]
        )

        #expect(envelope.isVoiceActive(atFrameOffset: 0, fps: 30) == false)
        #expect(envelope.isVoiceActive(atFrameOffset: 1, fps: 30) == false)
        #expect(envelope.isVoiceActive(atFrameOffset: 2, fps: 30) == true)
        #expect(envelope.isVoiceActive(atFrameOffset: 4, fps: 30) == false)
        #expect(envelope.activeSpeechRatio == 0.4)
    }

    @Test func authoritativeSilenceHoldsOneNeutralTileWithoutTransitions() throws {
        let settings = avatarSettings(mode: .automatic, seed: 211)
        let envelope = SpeakerAvatarVoiceEnvelope(
            samples: [255],
            voiceActivityFrames: Array(repeating: 0, count: 120)
        )
        let segment = subtitle(
            start: 0,
            end: 4,
            text: "silent subtitle",
            performance: SpeakerAvatarCuePerformance(
                modeOverride: .automatic,
                animationSeed: 9,
                voiceEnvelope: envelope
            )
        )

        var presentations: [SpeakerAvatarResolvedPresentation] = []
        for frame in 0..<120 {
            let resolved = try #require(presentation(
                segment: segment,
                settings: settings,
                frame: frame
            ))
            presentations.append(resolved)
            #expect(resolved.selection == talking(1))
            #expect(resolved.outgoingSelection == nil)
            #expect(resolved.transitionProgress == 1)
        }
        #expect(Set(presentations.map(\.renderKey)).count == 1)
    }

    @Test func activeSpeechMouthColumnsFollowStoredVolume() throws {
        let settings = avatarSettings(mode: .automatic, seed: 212)
        let segment = subtitle(
            start: 0,
            end: 1,
            text: "abcdefghi",
            performance: SpeakerAvatarCuePerformance(
                modeOverride: .automatic,
                animationSeed: 20,
                voiceEnvelope: SpeakerAvatarVoiceEnvelope(
                    samples: [0, 64, 128, 255],
                    voiceActivityFrames: Array(repeating: 255, count: 30)
                )
            )
        )

        let mouthColumns = try [0, 3, 6, 9].map { frame in
            let resolved = try #require(presentation(
                segment: segment,
                settings: settings,
                frame: frame
            ))
            return (resolved.selection.tile - 1) % 5
        }

        #expect(mouthColumns == [1, 2, 3, 4])
    }

    @Test func speechStartsOnTheVADFrameWithTwoFrameTransition() throws {
        let settings = avatarSettings(mode: .automatic, seed: 812)
        let activity = Array(repeating: UInt8(0), count: 10)
            + Array(repeating: UInt8(255), count: 20)
        let segment = subtitle(
            start: 0,
            end: 1,
            text: "hi",
            performance: SpeakerAvatarCuePerformance(
                modeOverride: .automatic,
                animationSeed: 19,
                voiceEnvelope: SpeakerAvatarVoiceEnvelope(
                    samples: Array(repeating: 220, count: 12),
                    voiceActivityFrames: activity
                )
            )
        )

        let silent = try #require(presentation(segment: segment, settings: settings, frame: 9))
        let first = try #require(presentation(segment: segment, settings: settings, frame: 10))
        let second = try #require(presentation(segment: segment, settings: settings, frame: 11))
        let settled = try #require(presentation(segment: segment, settings: settings, frame: 12))

        #expect((silent.selection.tile - 1).isMultiple(of: 5))
        #expect(!(first.selection.tile - 1).isMultiple(of: 5))
        #expect(first.outgoingSelection == silent.selection)
        #expect(first.transitionProgress == 0.5)
        #expect(second.outgoingSelection == silent.selection)
        #expect(second.transitionProgress == 1)
        #expect(settled.outgoingSelection == nil)
    }

    @Test func speechStopsOnTheFirstSilentVADFrameAndThenStaysStill() throws {
        let settings = avatarSettings(mode: .automatic, seed: 813)
        let activity = Array(repeating: UInt8(255), count: 10)
            + Array(repeating: UInt8(0), count: 20)
        let segment = subtitle(
            start: 0,
            end: 1,
            text: "abcdefghi",
            performance: SpeakerAvatarCuePerformance(
                modeOverride: .automatic,
                animationSeed: 21,
                voiceEnvelope: SpeakerAvatarVoiceEnvelope(
                    samples: Array(repeating: 220, count: 12),
                    voiceActivityFrames: activity
                )
            )
        )

        let lastSpeech = try #require(presentation(segment: segment, settings: settings, frame: 9))
        let silence = try (10..<30).map { frame in
            try #require(presentation(segment: segment, settings: settings, frame: frame))
        }

        #expect(lastSpeech.selection != talking(1))
        #expect(silence.allSatisfy { $0.selection == talking(1) })
        #expect(silence.allSatisfy { $0.outgoingSelection == nil })
        #expect(Set(silence.map(\.renderKey)).count == 1)
    }

    @Test func subtitleDensityUsesActiveSpeechDurationForCadence() {
        let fullSpeech = SpeakerAvatarVoiceEnvelope(
            samples: [220],
            voiceActivityFrames: Array(repeating: 255, count: 120)
        )
        let halfSpeech = SpeakerAvatarVoiceEnvelope(
            samples: [220],
            voiceActivityFrames: Array(repeating: 0, count: 60)
                + Array(repeating: 255, count: 60)
        )

        let fullStep = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: "twelve units",
            durationFrames: 120,
            fps: 30,
            voiceEnvelope: fullSpeech
        )
        let compressedStep = SpeakerAvatarFrameResolver.mouthStepFrameCount(
            subtitleText: "twelve units",
            durationFrames: 120,
            fps: 30,
            voiceEnvelope: halfSpeech
        )

        #expect(compressedStep < fullStep)
        #expect(fullStep >= SpeakerAvatarFrameResolver.transitionFrameCount + 1)
        #expect(compressedStep >= SpeakerAvatarFrameResolver.transitionFrameCount + 1)
    }

    @Test func voiceActivityEnvelopeSurvivesProjectRoundTrip() throws {
        let original = SpeakerAvatarVoiceEnvelope(
            samples: [0, 80, 220],
            voiceActivityFrames: [0, 255, 255, 0]
        )
        let restored = try JSONDecoder().decode(
            SpeakerAvatarVoiceEnvelope.self,
            from: JSONEncoder().encode(original)
        )

        #expect(restored == original)
        for frame in 0..<4 {
            #expect(
                restored.isVoiceActive(atFrameOffset: frame, fps: 30)
                    == original.isVoiceActive(atFrameOffset: frame, fps: 30)
            )
        }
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
        #expect(SpeakerAvatarExpressionCatalog.descriptor(for: 22)?.semanticTag == "satisfied")
        #expect(SpeakerAvatarExpressionCatalog.descriptor(for: 23)?.semanticTag == "hungry")
        #expect(SpeakerAvatarExpressionCatalog.descriptor(for: 24)?.semanticTag == "hot")
        #expect(SpeakerAvatarExpressionCatalog.descriptor(for: 25)?.semanticTag == "cold")
    }

    private func avatarSettings(
        mode: SpeakerAvatarPlaybackMode,
        seed: UInt64 = 123,
        character: SpeakerAvatarCharacterReference = SpeakerAvatarBuiltInPacks.defaultCharacter
    ) -> SubtitleStyleSettings {
        var settings = SubtitleStyleSettings()
        settings.setSpeakerAvatarCharacter(
            character,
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
        text: String = "Speaker line",
        performance: SpeakerAvatarCuePerformance? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: 1,
            start: start,
            end: end,
            text: text,
            speaker: "00",
            speakerLineAssignments: ["00"],
            speakerAvatarLinePerformances: performance.map { [$0] }
        )
    }

    private func selectionChangeFrames(
        segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        frameRange: Range<Int>
    ) throws -> [Int] {
        var previous: SpeakerAvatarTileSelection?
        var changes: [Int] = []
        for frame in frameRange {
            let current = try #require(
                SpeakerAvatarFrameResolver.presentation(
                    segment: segment,
                    lineIndex: 0,
                    settings: settings,
                    projectFrame: frame,
                    fps: 30
                )
            ).selection
            if let previous, current != previous {
                changes.append(frame)
            }
            previous = current
        }
        return changes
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
