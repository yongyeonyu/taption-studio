import Testing
@testable import TaptionSubtitlePolicy

/// JAM1125A01: the typing states match what the two-set Korean input method
/// shows key by key, and the cues cover the caption exactly.
struct JamoTypingEffectTests {
    private func states(_ text: String) -> [String] {
        JamoTypingDecomposer.steps(for: text).map(\.text)
    }

    @Test func bridgeExampleShowsEveryInputMethodState() {
        #expect(states("표현을") == ["ㅍ", "표", "푷", "표혀", "표현", "표현ㅇ", "표현으", "표현을"])
    }

    @Test func finalConsonantMovesToTheNextSyllable() {
        #expect(states("가나") == ["ㄱ", "가", "간", "가나"])
    }

    @Test func compoundVowelIsTypedWithTwoKeys() {
        #expect(states("와") == ["ㅇ", "오", "와"])
        #expect(states("의") == ["ㅇ", "으", "의"])
        #expect(states("왜") == ["ㅇ", "오", "왜"])
    }

    @Test func compoundFinalSplitsWhenAVowelFollows() {
        // 앉아: ㄴ+ㅈ joins as ㄵ, then ㅈ stays because ㅇ starts the next syllable.
        #expect(states("앉아") == ["ㅇ", "아", "안", "앉", "앉ㅇ", "앉아"])
        // 안자: the transitional 앉 appears, then ㅈ moves on.
        #expect(states("안자") == ["ㅇ", "아", "안", "앉", "안자"])
        #expect(states("닭이") == ["ㄷ", "다", "달", "닭", "닭ㅇ", "닭이"])
    }

    @Test func shiftedDoubleConsonantsAreOneKey() {
        #expect(states("까") == ["ㄲ", "까"])
        #expect(states("있어") == ["ㅇ", "이", "있", "있ㅇ", "있어"])
    }

    @Test func consonantThatCannotBeFinalStartsANewSyllable() {
        #expect(states("아빠") == ["ㅇ", "아", "아ㅃ", "아빠"])
    }

    @Test func standaloneJamoNextToASyllableStaysApart() {
        // Without a commit ㄱ would join 가 as 각.
        #expect(states("가ㄱ") == ["ㄱ", "가", "가ㄱ"])
        #expect(states("ㅋㅋㅋ") == ["ㅋ", "ㅋㅋ", "ㅋㅋㅋ"])
        #expect(states("ㅠㅠ") == ["ㅠ", "ㅠㅠ"])
    }

    @Test func otherCharactersAppearOneGraphemeAtATime() {
        #expect(states("Hi 2!") == ["H", "Hi", "Hi ", "Hi 2", "Hi 2!"])
        #expect(states("👍🏽ok") == ["👍🏽", "👍🏽o", "👍🏽ok"])
    }

    @Test func mixedLineEndsWithTheExactOriginalText() {
        let lines = ["오늘 Swift 6.2 배웠어요!", "괜찮아? ㅎㅎ", "뷁 쀍 똠방각하", "  앞뒤 공백  ", ""]
        for line in lines {
            #expect(JamoTypingDecomposer.steps(for: line).last?.text ?? "" == line)
        }
    }

    @Test func everyStateIsAPrefixOrATransientOfTheNextCharacter() {
        // Each step either extends the previous text or replaces only its
        // last syllable, never anything earlier.
        let steps = states("안녕하세요 반갑습니다")
        for (previous, next) in zip(steps, steps.dropFirst()) {
            let stablePrefix = previous.dropLast()
            #expect(next.hasPrefix(stablePrefix))
        }
    }

    // MARK: Cues

    @Test func cuesCoverTheCaptionExactlyAndEndWithTheFullLine() {
        let cues = JamoTypingCuePlanner.cues(text: "표현을", startFrame: 100, endFrame: 160, fps: 30)
        #expect(cues.first?.startFrame == 100)
        #expect(cues.last?.endFrame == 160)
        #expect(cues.last?.text == "표현을")
        #expect(cues.map(\.text) == ["ㅍ", "표", "푷", "표혀", "표현", "표현ㅇ", "표현으", "표현을"])
        for (a, b) in zip(cues, cues.dropFirst()) {
            #expect(a.endFrame == b.startFrame)
            #expect(a.endFrame > a.startFrame)
        }
    }

    @Test func spaceIsFoldedIntoTheNextStateButKeepsItsPause() {
        let cues = JamoTypingCuePlanner.cues(text: "가 나", startFrame: 0, endFrame: 600, fps: 60)
        #expect(cues.map(\.text) == ["ㄱ", "가", "가 ㄴ", "가 나"])
        let durations = cues.map { $0.endFrame - $0.startFrame }
        // The state before the word boundary lasts longer than a plain key.
        #expect(durations[1] > durations[0])
    }

    @Test func shortCaptionDropsIntermediateStatesButKeepsTheFullLine() {
        let cues = JamoTypingCuePlanner.cues(text: "안녕하세요", startFrame: 0, endFrame: 5, fps: 30)
        #expect(cues.count <= 5)
        #expect(cues.first?.startFrame == 0)
        #expect(cues.last?.endFrame == 5)
        #expect(cues.last?.text == "안녕하세요")
    }

    @Test func oneFrameCaptionIsLeftAsOneCue() {
        let cues = JamoTypingCuePlanner.cues(text: "안녕", startFrame: 7, endFrame: 8, fps: 24)
        #expect(cues == [JamoTypingCue(startFrame: 7, endFrame: 8, text: "안녕")])
    }

    @Test func typingFitsInsideTheAllowedShareSoTheLineHolds() {
        let rhythm = JamoTypingRhythm(maximumTypingShare: 0.5)
        let cues = JamoTypingCuePlanner.cues(text: "안녕하세요 반갑습니다", startFrame: 0, endFrame: 60, fps: 30, rhythm: rhythm)
        let lastOnset = cues.last?.startFrame ?? 0
        #expect(lastOnset <= 30)
        #expect(cues.last?.text == "안녕하세요 반갑습니다")
    }

    @Test func fasterSpeedFinishesTypingEarlier() {
        let slow = JamoTypingCuePlanner.cues(text: "표현을", startFrame: 0, endFrame: 600, fps: 60, rhythm: JamoTypingRhythm(speed: 1))
        let fast = JamoTypingCuePlanner.cues(text: "표현을", startFrame: 0, endFrame: 600, fps: 60, rhythm: JamoTypingRhythm(speed: 2))
        #expect((fast.last?.startFrame ?? 0) < (slow.last?.startFrame ?? 0))
    }

    @Test func repeatedKeysAreTypedFaster() {
        let cues = JamoTypingCuePlanner.cues(text: "aㅋㅋㅋ", startFrame: 0, endFrame: 600, fps: 60)
        let durations = cues.map { $0.endFrame - $0.startFrame }
        // a → ㅋ is a new key; ㅋ → ㅋ repeats.
        #expect(durations[2] < durations[0])
    }
}
