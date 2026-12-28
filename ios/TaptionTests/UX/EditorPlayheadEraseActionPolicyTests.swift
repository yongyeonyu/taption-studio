import Testing
@testable import Taption

struct EditorPlayheadEraseActionPolicyTests {
    @Test func emptyCueAndStoredGapUseTheSameTransportEdges() {
        let next = SubtitleSegment(index: 2, start: 1, end: 2, text: "B")
        for explicit in [false, true] {
            let gap = SubtitleSegment(index: 1, start: 0, end: 1, text: " ", isGap: explicit)
            func target(_ frame: Int, split: Bool, alone: Bool = false) -> SubtitleSegment? {
                EditorPlayheadEraseActionPolicy.vacancy(
                    in: alone ? [gap] : [gap, next], frame: frame, fps: 30, forSplit: split
                )
            }
            #expect(target(0, split: false) == gap)
            #expect(target(0, split: true) == nil)
            #expect(target(29, split: true) == gap)
            #expect(target(30, split: false) == nil)
            #expect(target(15, split: false, alone: true) == nil)
            #expect(target(15, split: true, alone: true) == gap)
        }
    }

    private func resolve(
        loaded: Bool = true,
        clipCount: Int = 2,
        clip: Bool,
        subtitle: Bool
    ) -> EditorPlayheadEraseActionPolicy.Resolution {
        EditorPlayheadEraseActionPolicy.resolve(
            isVideoLoaded: loaded,
            clipCount: clipCount,
            hasClipAtPlayhead: clip,
            hasSubtitleAtPlayhead: subtitle
        )
    }

    @Test func clipDeleteEnabledWhenMulticlipAndClipAtPlayhead() {
        let r = resolve(clip: true, subtitle: false)
        #expect(r.isClipDeleteEnabled)
        #expect(!r.isSubtitleDeleteEnabled)
        #expect(r.hasAvailableAction)
    }

    @Test func clipDeleteDisabledOnSingleClipTimeline() {
        // Mirrors ContentViewModel+NLEClipDeletion: deleting the only clip is
        // a no-op there, so clip-target erase must not offer it.
        let r = resolve(clipCount: 1, clip: true, subtitle: false)
        #expect(!r.isClipDeleteEnabled)
        #expect(!r.hasAvailableAction)
    }

    @Test func clipDeleteDisabledWhenNoClipAtPlayhead() {
        #expect(!resolve(clip: false, subtitle: true).isClipDeleteEnabled)
    }

    @Test func subtitleDeleteEnabledWhenSubtitleAtPlayhead() {
        let r = resolve(clip: false, subtitle: true)
        #expect(r.isSubtitleDeleteEnabled)
        #expect(!r.isClipDeleteEnabled)
        #expect(r.hasAvailableAction)
    }

    @Test func subtitleDeleteIndependentOfClipCount() {
        // The subtitle row delete has no multiclip requirement.
        #expect(resolve(clipCount: 1, clip: false, subtitle: true).isSubtitleDeleteEnabled)
    }

    @Test func bothDisabledWhenVideoNotLoaded() {
        let r = resolve(loaded: false, clip: true, subtitle: true)
        #expect(!r.isClipDeleteEnabled)
        #expect(!r.isSubtitleDeleteEnabled)
        #expect(!r.hasAvailableAction)
    }

    @Test func noEraseActionAvailableWhenNothingAtPlayhead() {
        #expect(!resolve(clip: false, subtitle: false).hasAvailableAction)
    }

    @Test func bothEnabledWhenBothTargetsPresent() {
        let r = resolve(clip: true, subtitle: true)
        #expect(r.isClipDeleteEnabled)
        #expect(r.isSubtitleDeleteEnabled)
    }
}
