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
        #expect(r.isMenuEnabled)
    }

    @Test func clipDeleteDisabledOnSingleClipTimeline() {
        // Mirrors ContentViewModel+NLEClipDeletion: deleting the only clip is
        // a no-op there, so the menu must not offer it.
        let r = resolve(clipCount: 1, clip: true, subtitle: false)
        #expect(!r.isClipDeleteEnabled)
        #expect(!r.isMenuEnabled)
    }

    @Test func clipDeleteDisabledWhenNoClipAtPlayhead() {
        #expect(!resolve(clip: false, subtitle: true).isClipDeleteEnabled)
    }

    @Test func subtitleDeleteEnabledWhenSubtitleAtPlayhead() {
        let r = resolve(clip: false, subtitle: true)
        #expect(r.isSubtitleDeleteEnabled)
        #expect(!r.isClipDeleteEnabled)
        #expect(r.isMenuEnabled)
    }

    @Test func subtitleDeleteIndependentOfClipCount() {
        // The subtitle row delete has no multiclip requirement.
        #expect(resolve(clipCount: 1, clip: false, subtitle: true).isSubtitleDeleteEnabled)
    }

    @Test func bothDisabledWhenVideoNotLoaded() {
        let r = resolve(loaded: false, clip: true, subtitle: true)
        #expect(!r.isClipDeleteEnabled)
        #expect(!r.isSubtitleDeleteEnabled)
        #expect(!r.isMenuEnabled)
    }

    @Test func menuDisabledWhenNothingAtPlayhead() {
        #expect(!resolve(clip: false, subtitle: false).isMenuEnabled)
    }

    @Test func bothEnabledWhenBothTargetsPresent() {
        let r = resolve(clip: true, subtitle: true)
        #expect(r.isClipDeleteEnabled)
        #expect(r.isSubtitleDeleteEnabled)
    }
}
