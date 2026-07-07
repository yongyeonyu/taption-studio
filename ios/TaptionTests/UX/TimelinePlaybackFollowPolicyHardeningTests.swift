import CoreGraphics
import Foundation
import Testing
@testable import Taption

// Coverage hardening for TimelinePlaybackFollowPolicy.pageJumpContentOffset.
// New file — does not touch the existing TimelinePlaybackFollowPolicyTests.
// Default insets: leadingInsetRatio 0.12, trailingInsetRatio 0.06.
// For viewportWidth 1000 => leftBand 120, rightBand 940.
@Suite struct TimelinePlaybackFollowPolicyHardeningTests {

    @Test func onLeftBandBoundaryIsInsideAndReturnsNil() {
        // screenX = 620 + (-500) = 120 == leftBand.
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 620
        ) == nil)
    }

    @Test func onRightBandBoundaryIsInsideAndReturnsNil() {
        // screenX = 1440 + (-500) = 940 == rightBand.
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 1440
        ) == nil)
    }

    @Test func oneUnitPastEachBandTriggersAJump() {
        // screenX 119 < 120 (reverse exit) and 941 > 940 (forward exit).
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 619
        ) != nil)
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 1441
        ) != nil)
    }

    @Test func nonFinitePlayheadReturnsNil() {
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: .nan
        ) == nil)
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: .infinity
        ) == nil)
    }

    @Test func nonFiniteCurrentOffsetReturnsNil() {
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: .nan, playheadContentX: 1460
        ) == nil)
    }

    @Test func contentEqualToViewportReturnsNil() {
        // resolvedContentWidth > resolvedViewportWidth is strict.
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 1000,
            currentContentOffsetX: 0, playheadContentX: 3000
        ) == nil)
    }

    @Test func contentSmallerThanViewportReturnsNilEvenWithOutOfBandPlayhead() {
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 800,
            currentContentOffsetX: 0, playheadContentX: 5000
        ) == nil)
    }

    @Test func insetRatioAboveHalfIsClampedCollapsingTheBand() {
        // 0.9 clamps to 0.5 => leftBand == rightBand == 500 (single-point band).
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 1000,
            leadingInsetRatio: 0.9, trailingInsetRatio: 0.9
        ) == nil) // screenX 500 == the collapsed band
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: -500, playheadContentX: 1001,
            leadingInsetRatio: 0.9, trailingInsetRatio: 0.9
        ) != nil) // screenX 501 is outside the single-point band
    }

    @Test func nonFiniteInsetRatioIsTreatedAsZero() {
        // NaN ratio => leadingInset 0 => leftBand 0; screenX 0 is in-band => nil.
        // (If NaN propagated, the band comparisons would fail and force a jump.)
        #expect(TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1000, contentWidth: 4000,
            currentContentOffsetX: 0, playheadContentX: 0,
            leadingInsetRatio: .nan
        ) == nil)
    }

    @Test func zeroViewportWidthIsClampedAndDoesNotCrash() {
        // viewportWidth 0 => clamped to 1; just assert it returns without trapping.
        _ = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 0, contentWidth: 4000,
            currentContentOffsetX: 0, playheadContentX: 3000
        )
    }
}
