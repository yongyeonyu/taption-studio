import Testing
@testable import Taption

struct EditorPlayheadSliceActionPolicyTests {
    private func resolve(
        _ target: TimelineSliceEditTarget,
        loaded: Bool = true,
        clip: Bool,
        subtitle: Bool
    ) -> EditorPlayheadSliceActionPolicy.Resolution {
        EditorPlayheadSliceActionPolicy.resolve(
            configuredTarget: target,
            isVideoLoaded: loaded,
            hasClipAtPlayhead: clip,
            hasSubtitleAtPlayhead: subtitle
        )
    }

    @Test func clipModeEnabledWhenClipAtPlayhead() {
        let r = resolve(.clip, clip: true, subtitle: false)
        #expect(r.target == .clip)
        #expect(r.isEnabled)
    }

    @Test func clipModeDisabledWhenNoClipAtPlayhead() {
        #expect(!resolve(.clip, clip: false, subtitle: true).isEnabled)
    }

    @Test func subtitleModeEnabledWhenSubtitleAtPlayhead() {
        let r = resolve(.subtitle, clip: false, subtitle: true)
        #expect(r.target == .subtitle)
        #expect(r.isEnabled)
    }

    @Test func subtitleModeDisabledWhenNoSubtitleAtPlayhead() {
        #expect(!resolve(.subtitle, clip: true, subtitle: false).isEnabled)
    }

    @Test func disabledWhenVideoNotLoaded() {
        #expect(!resolve(.clip, loaded: false, clip: true, subtitle: true).isEnabled)
    }

    @Test func configuredTargetDrivesActionRegardlessOfOtherTargetPresence() {
        // Clip mode with only a subtitle present: button targets clip and is
        // disabled (does not silently fall back to subtitle).
        let r = resolve(.clip, clip: false, subtitle: true)
        #expect(r.target == .clip)
        #expect(!r.isEnabled)
    }
}
