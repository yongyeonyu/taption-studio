# Taption 01.06.30 (662)

- Release app version: `01.06.30`
- Document version: `01.06.30-ios`
- App build number: `662`

## Post-recognition playback stall becomes attributable

- The 658/661 heartbeat failures (p95 103 ms at 730 cues, 87 ms at 627) are
  a ~300 ms burst in the first four ticks after playback starts, not a
  steady per-tick cost: root SwiftUI publishes were zero, boundary snapshot
  lookups 27 µs over 834 boundaries, no render pass over 1.71 ms. The
  window was unattributable because the post-recognition cache prewarm
  suppresses static-render diagnostics for 2.5 s and the probe's playback
  window sits entirely inside it.
- The playback probe now arms the main-actor stall observer with named
  scopes (cache full rebuild, state transition, position publish, subtitle
  sync, vector prepare/render), reports residual recognition/autosave task
  state, and flags suppressed diagnostics at playback start. Armed only
  under the probe; zero cost on shipping paths. Dense 760-cue playback pins
  zero full rebuilds across 1,000 ticks.
- Follow-up observation, not yet fixed: the render clock keeps reporting
  `is_playing=true` at 120 Hz after playback stops.

## Presentation acknowledgement is now a real signal

- `calayer_presentation_acknowledged` was a hard-coded literal no code ever
  computed — now labeled uninstrumented. The one failing term of
  `content_translation_acknowledged` (applied transforms 16 < 120) gets a
  decisive readout: retained lanes count live-tick reach, live/settle
  transforms and unchanged-offset skips; a single mounted lane reports
  fail-closed as `single_lane_report`; and the Metal presented handler
  stamps packet generation (`submitted_generation` / `presented_generation`
  / lag max) — the only true visible-surface acknowledgement, device-only.

## Vector surface: per-node writes cut (D-1)

- The spike was not missing culling but up to twelve CA property writes per
  visible node per input. A per-node applied-rect cache skips identical
  rects and writes only position on pure translation; geometry digests
  match a fresh host exactly. Simulator p95 falls 32–42% from 226 visible
  nodes up; whether the on-device 490-node 4.33 ms sample now fits the
  4.167 ms budget is the device gate.

## Evidence status

- Focused tests: 18/18 (stall attribution, mutation-checked), 20/20 + 20/20
  (ack instrumentation + cost curve/regression), python analyzer 61/61.
  Generic build and build-for-testing verified on an isolated snapshot.
- Device gates, in priority order:
  1. Post-recognition playback: run the large-model lane once —
     `playback_main_thread_busy_attribution` names the burst owner (or a
     large `unattributed` value confirms the SwiftUI/CA-commit candidate);
     `playback_timeline_full_rebuild_count` > 0 would convict the O(n)
     rebuild; `post_stt_*` fields report residual tasks.
  2. Vector budget: `timeline_vector_surface_budget` on the representative
     project — the 490-node-class sample must sit under 4.167 ms.
  3. Presentation ack: during playback read the four new retained-lane
     counters, `single_lane_report`, and `presented_generation_lag_max`.
  4. Carried from 661: drag-lane frame agreement during live drags
     (`lane_frames`, `lane_clock_ids`), Whisper opt-in verdict is already
     green (627 cues, loops/enc median 114, empty 0), S2/S3 timing probe,
     keyboard/caret fields, trim/retime handle placement (frames now
     attached on failure), white-mode eyeball, 0% decoder settle.
- Known open: post-stop 120 Hz render clock; scrub-commit view-update
  warning (two bisect candidates); the two keyboard lanes' focused-input
  absence — suspect the promoted scrub surface occludes the AX tree
  (`AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0` is the A/B lever).
