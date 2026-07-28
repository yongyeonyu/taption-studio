# Taption 01.06.24 (656)

- Release app version: `01.06.24`
- Document version: `01.06.24-ios`
- App build number: `656`

## Waveform GPU scene stops hiding its own stall

The scene set `presentsWithTransaction = true` and then presented through
`MTLCommandBuffer.present(_:)`, which Apple documents as the one combination
that bypasses the synchronization the flag exists to provide. The layer starts
hidden and only becomes visible at the legacy-to-GPU swap, so the misuse stayed
latent until that swap — which is exactly where the build 655 device log shows
input gaps of 3.10 s, 1.08 s, 2.11 s, 3.01 s and 3.19 s beginning half a second
after `timeline_gpu_waveform_surface_swap`.

- Presentation mode is now one decision behind `AISS_METAL_PRESENT_MODE`.
  Mode A (default) uses `commit()` → `waitUntilScheduled()` →
  `drawable.present()`; mode B disables transaction synchronization and keeps
  the command-buffer present. The layer flag and the present call can no longer
  disagree.
- `nextDrawable()` moved behind every fallible precondition, and the command
  buffer is now acquired before the drawable, so neither former early return
  can strand one. The two post-acquisition exits commit explicitly.
- Submissions are capped one below the drawable pool. When the GPU is two
  frames behind, the main thread skips a submission instead of blocking and
  replays the newest packet on completion.
- New telemetry closes the blind spot that made this look like an idle
  renderer: `drawable_wait_ms`, `drawable_nil_count`,
  `unreturned_drawable_count`, `schedule_wait_ms`, `in_flight_frames`,
  `render_entry_count` versus `submitted_frame_count`, and twelve
  `exit_<reason>_count` buckets. `encode_submit_ms` (0.095 ms in the field)
  never included the drawable wait.
- `presented_waveform_revision` logged `9223372036854775807` for every
  revision: a 64-bit FNV-1a hash written through `Int(clamping:)` saturates.
  Revisions are now hex strings and `nil` is `"none"`.

## Zoom and pan no longer rebuild the static subtitle surface

`reason:"geometry"` covered 151 of 195 rebuilds in the field — one every
6.9 seconds. The signature compared absolute block rectangles, so a zoom, a
pan and an edit all collapsed into the same bucket, and viewport size and
viewport offset had no independent representation at all.

- Rebuild classification moved to `SegmentTimelineStaticSurfaceRebuildPolicy`.
  Viewport size, palette, font size, merge preview, render quality and content
  revision rebuild. Zoom scale and pan offset are placement updates. Content
  checks run before the zoom check, so an edit during a zoom still rebuilds.
- Pan offset is not part of the rebuild key. A pan that keeps the same visible
  window does not fire the gate at all.
- The `onChange` key dropped from an up-to-575-element rectangle array to
  scalar comparison. That comparison ran on every subtitle-track body
  evaluation, including each pinch, pan and playback input frame.
- `rebuild_reason` now distinguishes ten causes and `static_rebuild_count_by_role`
  reports uninstrumented surfaces as `n/a` rather than `0`.

## Global mini-map and subtitle editor follow the frame domain

- The mini-map playhead multiplied its relative position by the already-inset
  viewport box stroke rect. The error is `totalFrames / miniMapWidth` frames
  and is invisible at centre playback because the inset is symmetric: 52.7
  frames (≈1.76 s) on a 30-minute 30 fps timeline, 210.9 frames (≈3.5 s) at
  60 minutes and 60 fps. Both the mini-map playhead and the viewport box now
  resolve from frames.
- The retained scrub transcript centred the first and last rows through
  half-viewport section insets. The first subtitle now starts at the top and
  the last one lands at the bottom, matching the shipping list, which already
  clamped both edges.
- New diagnostics: `global_canvas_frame_sync` (with `global_playhead_delta`
  and `global_viewport_box_delta`, both targeting zero) and
  `subtitle_editor_focus_anchor` (with `editor_anchor_zone` and
  `editor_center_violation`).

## Editor keyboard suppression states all carry a clock

Four suppression flags could latch with no timeout while their only release
sat downstream of the gate they blocked. None of them fired in the field logs,
so this is a structural fix rather than a confirmed root cause; the observed
8.8-second focus stall came from a 1,999-subtitle stress fixture occupying the
main thread.

- The gap branch clears its suspension before returning instead of after.
- The explicit-hide latch expires after 5 seconds, and its resume moved above
  the zoom gate.
- Hardware-keyboard presence now separates evidence grades: `GCKeyboard`
  coalesced input latches indefinitely, a notification-only presumption
  expires after 3 seconds and can never downgrade a real connection.
- `EditorKeyboardSuppressionClockTests` enforces both invariants — every
  release precedes the early returns of the entry point it unblocks, and every
  suppression either expires or has an unconditional upstream release.
- New diagnostics make all four states readable in the next device log.

## Render clock health can now fail

`timeline_render_clock_health` reported `status="ok"` for all 995 field
records, including one carrying a 10,765.3 ms gap. A 100 ms threshold now
fails the check — twelve times the 120 Hz interval and eight times the
existing per-tick late criterion, so ordinary jitter stays clear of it.
Background transitions are excluded structurally by re-anchoring the tick
clock on `didEnterBackgroundNotification` rather than by guessing from gap
size.

## Landscape transport overlap was a telemetry defect, not a layout defect

All 64 `needs_tuning` records were false. The check compared only the outer
pair of edges, and the video's `minX` sits at zero in this layout, so it read
true wherever the transport was. Measured geometry puts video at `[0, 409.8]`
and the transport at `[661.8, 1114]` — 252 pt apart. The predicate is now a
proper interval-overlap test and the layout is unchanged.

## Notes

- `NLEClipStripTimelineLayoutTests` pinned the pre-01.06.23 implementation of
  the destination guide and the segment text alignment through source strings.
  Those assertions now pin the current contract, including negative assertions
  against the previous forms.
- Agent definitions were corrected: the speaker-diarization engine is
  first-party and FluidAudio is a deliberately rejected alternative, and the
  primary performance gate is the 240 Hz `4.167 ms` synchronous budget.

## Evidence status

- Focused tests across every affected suite: 416 executed / 416 passed.
- Generic iOS build succeeded.
- Physical install, installed-version readback and observed touch behaviour are
  separate gates and are not claimed here.
- The waveform stall root cause remains a hypothesis. Confirmation requires
  `drawable_nil_count > 0` on device. Run the same project with
  `AISS_METAL_PRESENT_MODE` unset (mode A) and set to `b`, and with
  `AISS_TIMELINE_GPU_SCENE=0|1`. Pass when `drawable_nil_count == 0`,
  `drawable_wait_max_ms < 4.167`, `unreturned_drawable_count == 0` and
  `schedule_wait_max_ms < 4.167`; fall back to mode B if the last one exceeds.
  `ios/Scripts/run_beta_device_test.sh` does not yet pass the new key.
- Zero static rebuilds under zoom and pan is proven in simulator logic only.
  The field `reason` distribution is a separate device gate.
