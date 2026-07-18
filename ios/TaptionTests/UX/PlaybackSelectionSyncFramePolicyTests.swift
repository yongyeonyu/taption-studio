import Foundation
import Testing
@testable import Taption

/// v360: regression coverage for the touch-widget "playhead flies to the front"
/// bug from device log 20260718-164344 — while editing segment [893…1080) at
/// frame 969, a nil-preferredFrame re-anchor of the already-selected segment
/// (trackpad relayout / text-focus reacquisition) sought to 893. The policy keeps
/// the current frame for a same-segment re-anchor whose playhead is already
/// inside the segment, and preserves every other existing behavior.
struct PlaybackSelectionSyncFramePolicyTests {
    // Device evidence geometry: segment 6 spans [893…1080), upper playable 1079.
    private static let start = 893
    private static let upper = 1079

    @Test func sameSegmentReanchorInsideSegmentKeepsCurrentFrame() {
        // The exact device scenario: editing [893…1080) at 969, nil re-anchor.
        #expect(
            PlaybackSelectionSyncFramePolicy.targetFrame(
                preferredFrame: nil,
                segmentStartFrame: Self.start,
                upperPlayableFrame: Self.upper,
                isReanchorOfSelectedSegment: true,
                currentFrame: 969
            ) == 969
        )
    }

    @Test func sameSegmentReanchorAtBoundsKeepsCurrentFrame() {
        for frame in [Self.start, Self.upper] {
            #expect(
                PlaybackSelectionSyncFramePolicy.targetFrame(
                    preferredFrame: nil,
                    segmentStartFrame: Self.start,
                    upperPlayableFrame: Self.upper,
                    isReanchorOfSelectedSegment: true,
                    currentFrame: frame
                ) == frame
            )
        }
    }

    @Test func sameSegmentReanchorWithPlayheadOutsideSeeksSegmentStart() {
        // Playback moved past the segment: an explicit same-row re-select brings
        // the playhead back to the subtitle (the pre-v360 intent, kept).
        for frame in [Self.start - 1, Self.upper + 1, 0, 5000] {
            #expect(
                PlaybackSelectionSyncFramePolicy.targetFrame(
                    preferredFrame: nil,
                    segmentStartFrame: Self.start,
                    upperPlayableFrame: Self.upper,
                    isReanchorOfSelectedSegment: true,
                    currentFrame: frame
                ) == Self.start
            )
        }
    }

    @Test func differentSegmentSelectionStillSeeksSegmentStart() {
        // Selecting a NEW row with no preferred frame lands on its start even if
        // the playhead happens to sit inside the new segment's range.
        #expect(
            PlaybackSelectionSyncFramePolicy.targetFrame(
                preferredFrame: nil,
                segmentStartFrame: Self.start,
                upperPlayableFrame: Self.upper,
                isReanchorOfSelectedSegment: false,
                currentFrame: 969
            ) == Self.start
        )
    }

    @Test func preferredFrameIsHonoredAndClampedIntoPlayableRange() {
        // Explicit frames always win — including for same-segment re-anchors —
        // and clamp into [start…upperPlayable] (the 355 << / >> contract).
        #expect(
            PlaybackSelectionSyncFramePolicy.targetFrame(
                preferredFrame: 1124,
                segmentStartFrame: Self.start,
                upperPlayableFrame: Self.upper,
                isReanchorOfSelectedSegment: true,
                currentFrame: 969
            ) == Self.upper
        )
        #expect(
            PlaybackSelectionSyncFramePolicy.targetFrame(
                preferredFrame: 100,
                segmentStartFrame: Self.start,
                upperPlayableFrame: Self.upper,
                isReanchorOfSelectedSegment: false,
                currentFrame: 969
            ) == Self.start
        )
        #expect(
            PlaybackSelectionSyncFramePolicy.targetFrame(
                preferredFrame: 951,
                segmentStartFrame: Self.start,
                upperPlayableFrame: Self.upper,
                isReanchorOfSelectedSegment: false,
                currentFrame: 100
            ) == 951
        )
    }
}
