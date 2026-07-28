import CoreGraphics
import Testing
@testable import Taption

/// Reverse-verification for the `landscape_main_playback_frame` overlap fix:
/// a known-normal field geometry must read as no-overlap, and a known
/// overlapping geometry must still be caught.
struct LandscapeEditingMainPlaybackFrameHealthPolicyTests {
    // Exact build 654 field measurement (64/64 needs_tuning events, all
    // transport_overlaps_video=true): video occupies [0, 409.8], the
    // centered transport occupies [661.8, 1114] — a real ~252pt gap, not an
    // overlap. `EditorFrameLayout+LandscapeEditing.swift` deliberately
    // reserves this gap (see `landscapeEditingMainPlaybackHalfWidth`'s
    // "never overlaps" comment), so the previous always-true reading was a
    // detection bug, not a real layout regression.
    @Test func knownNonOverlappingFieldGeometryReadsAsNoOverlap() {
        #expect(
            !LandscapeEditingMainPlaybackFrameHealthPolicy.overlapsVideo(
                transportMinX: 661.8,
                transportMaxX: 1114,
                videoMinX: 0,
                videoMaxX: 409.8
            )
        )
    }

    // Known-stall counterpart: a transport that actually creeps into the
    // video's occupied span must still trip the gate after the fix.
    @Test func genuineOverlapIsStillDetected() {
        #expect(
            LandscapeEditingMainPlaybackFrameHealthPolicy.overlapsVideo(
                transportMinX: 200,
                transportMaxX: 500,
                videoMinX: 0,
                videoMaxX: 409.8
            )
        )
    }

    @Test func overlapBoundaryRequiresMoreThanTheEpsilonTolerance() {
        // Transport starts exactly at the video's right edge (touching, not
        // overlapping) must not trip the gate.
        #expect(
            !LandscapeEditingMainPlaybackFrameHealthPolicy.overlapsVideo(
                transportMinX: 409.8,
                transportMaxX: 700,
                videoMinX: 0,
                videoMaxX: 409.8
            )
        )
        // Crossing by more than the 0.5pt tolerance must trip it.
        #expect(
            LandscapeEditingMainPlaybackFrameHealthPolicy.overlapsVideo(
                transportMinX: 409.0,
                transportMaxX: 700,
                videoMinX: 0,
                videoMaxX: 409.8
            )
        )
    }

    // `overflowsSlot` is untouched by the overlap fix; locked in against the
    // same field measurement (slot_width=546.4, transport_reserved_width=
    // 452.2, transport_overflows_slot=false) so a future edit cannot
    // silently change its behavior alongside the overlap math.
    @Test func overflowsSlotIsUnchangedByTheOverlapFix() {
        #expect(
            LandscapeEditingMainPlaybackFrameHealthPolicy.overflowsSlot(
                transportReservedWidth: 452.2,
                slotWidth: 400
            )
        )
        #expect(
            !LandscapeEditingMainPlaybackFrameHealthPolicy.overflowsSlot(
                transportReservedWidth: 452.2,
                slotWidth: 546.4
            )
        )
    }
}
