import CoreGraphics
import Testing
@testable import Taption

@Suite struct PlaybackSearchModePickerLayoutPolicyTests {
    @Test func stackClearsThePillOnEitherSide() {
        let margin = PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
        let height = PlaybackSearchModePickerLayoutPolicy.stackHeight(buttonSize: 44, spacing: 6)
        let above = PlaybackSearchModePickerLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: true,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        #expect(above + height / 2 == 700 - 5 - margin)
        let below = PlaybackSearchModePickerLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        #expect(below - height / 2 == 744 + 5 + margin)
    }

    @Test func stackMovesPastAVisibleFastSearchGuide() {
        let plain = PlaybackSearchModePickerLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        let withGuide = PlaybackSearchModePickerLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: true)
        #expect(withGuide - plain == PlaybackShuttleGuideLayoutPolicy.guideHeight
            + PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin)
    }
}

/// PLAYRT1129 (owner 2026-12-04): hold Play, pick the hare or the tortoise.
@MainActor
@Suite(.serialized) struct PlaybackSearchModePickerTests {
    private let store = TimelinePlayheadKnobModeStore.shared

    private func withCleanStore(_ body: () -> Void) {
        store.setPlaybackSearchMode(.normal)
        body()
        store.setPlaybackSearchMode(.normal)
    }

    @Test func holdOpensAndClosesThePickerWithoutChangingTheMode() {
        withCleanStore {
            store.toggleSearchModePicker()
            #expect(store.isSearchModePickerPresented)
            #expect(store.playbackSearchMode == .normal)
            store.toggleSearchModePicker()
            #expect(!store.isSearchModePickerPresented)
        }
    }

    @Test func pickingAButtonSelectsItsModeAndKeepsThePickerOpen() {
        withCleanStore {
            store.toggleSearchModePicker()
            store.pickSearchMode(.fast)
            #expect(store.playbackSearchMode == .fast)
            store.pickSearchMode(.precise)
            #expect(store.playbackSearchMode == .precise)
            #expect(store.isSearchModePickerPresented)
        }
    }

    @Test func pickingTheLitButtonReturnsToNormalAndCloses() {
        withCleanStore {
            store.toggleSearchModePicker()
            store.pickSearchMode(.fast)
            store.pickSearchMode(.fast)
            #expect(store.playbackSearchMode == .normal)
            #expect(!store.isSearchModePickerPresented)
        }
    }
}
