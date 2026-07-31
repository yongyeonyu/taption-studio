import Testing
@testable import Taption

struct EditorPlayheadEraseActionPolicyTests {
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
