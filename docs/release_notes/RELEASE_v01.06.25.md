# Taption 01.06.25 (657)

- Release app version: `01.06.25`
- Document version: `01.06.25-ios`
- App build number: `657`

## Clip lane joins the retained translation (drag no longer freezes it)

The owner's build 656 report was exact: clip segments did not move during a
drag. The clip overlay role `waveform_clip_overlay` was split out of
`waveform_panel` on July 28 but never added to the retained-translation
whitelist in `TimelineLiveSurfacePresentationPolicy`, so the clip page fell to
the SwiftUI offset path — projection callbacks kept computing (240-sample
batches in the field log) while the visible page waited for a view update.
The whitelist now includes the clip overlay; escape hatch
`AISS_NLE_CLIP_RETAINED_LANE=0` restores the previous path and unknown values
keep the new behaviour.

- The double selected-clip highlight after a pinch came from the same split:
  the vector surface drew at the new scale while the stale SwiftUI clip page
  drew at the old one. Inside the retained path the page hides during the
  pinch and restores in the atomic commit, so single ownership holds.
- New drag diagnostics: `timeline_drag_surface_frame_sync` reports per-lane
  presented frames; a passing drag shows `lane_count = 3`,
  `lane_frame_span = 0`.

## Zoom no longer animates block regrouping at scale ~211

The "weird zoom scale" was the editing threshold, not LOD:
`totalDuration / detailWindowDuration` (211.577 on the representative
project). Crossing it flips `allowsTimelineEditing`, which merges or splits
adjacent read-only blocks 60–460 ms after the pinch commits, and that root
swap ran with implicit Core Animation animations. Re-materialisation now
applies inside a disabled-actions transaction. Zoom and pan still cause zero
static rebuilds.

## Waveform present mode defaults to immediate (mode B)

Mode A failed its published device criteria: `drawable_wait_ms` p50 5.94 /
max 14.78 against the 4.167 ms budget across 177 stall records, with the wait
landing at the head of the render tick and pushing every later consumer. It
also failed to deliver its own benefit — `presented_latency_ms` reached
p95 309.8 / max 689.4 ms despite transaction coupling. `AISS_METAL_PRESENT_MODE=a`
keeps mode A selectable; `presented_latency_ms` and packet generation stay
instrumented to catch any cross-surface frame drift under mode B.

## Keyboard hide button survives a stale focus shield

The device log recorded four consecutive `resign_first_responder_blocked`
entries while the hide key was pressed and swallowed. The focus-acquisition
shield re-armed against the outgoing row and its only release sat below the
gate it blocked — the fifth clockless blocker of the B-4 family. The shield
now carries a 2-second clock with an unconditional upstream retire, the
0.3-second zoom retry yields to an explicit hide, and
`keyboard_focus_acquisition_shield_*` diagnostics expose the state.

## Waveform length is frame-quantized at the source

The extractor derived its canonical duration from raw `CMTimeGetSeconds`, so
the peak grid was built on unquantized seconds and the frame mapper trimmed or
zero-padded the tail — the last points were synthetic. Duration now snaps to
the frame grid through `FrameClockSync`, fps hints reach the three call sites
that silently lacked them (the Whisper VAD path could fall back to 30 fps on
audio-only files), and `waveform_length_delta_frames` reports the remaining
delta, which should be zero. Existing project-bundle peaks restore unchanged —
the fingerprint never included duration — proven by a legacy-payload test.

## Subtitle editor viewport index stops rebuilding on retimes

A drag-release retime scheduled a full 646-row CoreText rebuild because the
invalidation key was the global subtitles revision. Timing-only and
layout-neutral revisions now leave the index and any in-flight build alone;
small text and count edits splice incrementally with bit-identical results and
fall back to a full rebuild whenever a precondition fails. The 250 ms debounce
sleep is no longer billed as build time (`background_build_elapsed_ms` once
reported 270.9 ms for an empty document), and every timing field is a single
monotonic delta with the start time attached.

## Evidence status

- Focused tests per track: 270/270 (timeline), 224/224 (keyboard), 122/122
  (waveform), 101/101 (index). Generic build succeeded on an isolated snapshot
  of these changes; a concurrent in-progress speech edit kept the live tree
  unbuildable at times, which does not affect this commit set.
- Physical gates for this build, in priority order:
  1. Drag the representative project: clip segments, subtitle segments,
     waveform and ruler move together on every input frame
     (`timeline_drag_surface_frame_sync`: `lane_count = 3`,
     `lane_frame_span = 0`, `status = pass`).
  2. Pinch across scale ≈211: no shrink/grow animation, no double highlight,
     subtitle segments correct without a follow-up drag.
  3. Edit mode: keyboard hide button hides the keyboard on first press;
     `keyboard_focus_acquisition_shield_expired` appears if a stale shield is
     retired.
  4. Waveform A/B: default run (mode B) vs `AISS_METAL_PRESENT_MODE=a`;
     compare `drawable_wait_max_ms`, `presented_latency_ms`,
     `drawable_nil_count`, `unreturned_drawable_count`.
  5. High-zoom waveform tail: right edge lands on the last frame;
     `waveform_length_delta_frames = 0`.
  6. Editor retime drags: viewport index rebuild count and `rebuild_reason`
     distribution; `cache_instance` disambiguates duplicate timing records.
- Escape hatches: `AISS_NLE_CLIP_RETAINED_LANE=0`, `AISS_METAL_PRESENT_MODE=a`.
- Clip-lane touch semantics (trim handles, cut-delete, drag recognisers) moved
  into a hosting controller with the retained lane; simulator cannot prove
  physical touch, so handle hit-testing is an explicit device gate.
