# Taption 01.06.31 (663)

- Release app version: `01.06.31`
- Document version: `01.06.31-ios`
- App build number: `663`

## The render clock idles when playback stops

- The spine clock had no playback-stop edge: the legacy clock's
  play-state hook never migrated, live position publishing stops on pause
  so nobody delivers `isPlaying=false`, and with no attached player the
  clock extrapolated uptime forever — a stopped editor kept a 120 Hz
  display link and ~30% of the main thread alive (658 device evidence).
- Playback claims are now a lease the link callback expires (one settle
  tick, then pause; anchors untouched; fail-closed on unmeasurable rates),
  and the spine canvas notifies the clock on the play-state edge through
  the geometry-only path — the committed-time rewind removed in 661 stays
  removed. Scrub ticks, settle ticks, the 100 ms stall gate and the
  background anchor reset are unchanged.
- `timeline_render_clock_health` gains `idle_state`
  (`playing`/`settled`/`stale_playback_anchor`) and `instance_id`, with
  the idle transition forced into the log regardless of tick cadence.

## The promoted scrub surface no longer swallows accessibility

- The always-on transcript surface (opaque host, zIndex 40, no
  accessibility hiding) occluded the editor list's accessibility tree —
  list, rows, `field.subtitle_segment_text.*` — and stamped the active
  subtitle text as its own accessibilityValue, the exact `.contain+value`
  shape known to drop containers from the physical-iPad query tree. This
  is why both keyboard lanes lost their focused text input on 661/662.
  The surface is visual-only and is now fully accessibility-hidden at
  init, independent of the visual mask.
- The `-5481.5` retime-handle frame is not an accessibility-transform
  defect: contract tests prove all three placement paths reflect the
  screen transform within 1.5 pt. The remaining suspect is a
  gesture-gated stale resident page — needs harness-side logging of lane
  materialization identity plus content offset at query time.

## Evidence status

- Focused tests: 75/75 (render clock, nine mutation-failing pins), 14/14
  (AX transparency + retained-surface AX frames). Generic build and
  build-for-testing verified on an isolated snapshot.
- Device gates, in priority order:
  1. Keyboard lanes: with the surface AX-hidden, both keyboard selectors
     should now find the focused subtitle text input and reach their
     actual assertions (hide-on-press, `explicit_hide_request_to_resign_ms`,
     caret fields).
  2. Idle clock: after stopping playback, `timeline_render_clock_health`
     shows `idle_state != playing` within one lease (≤500 ms at 30 fps)
     and tick cadence stops; scrub immediately revives it.
  3. Post-recognition heartbeat: re-read
     `playback_main_thread_busy_attribution` on this build — vector render
     remains a named owner; the 178 ms unattributed component and the
     low-zoom node-density policy are the open items.
  4. Carried: vector budget at the 490-node class, presentation-ack
     counters, trim/retime handle placement (log materialization identity
     + offset), white-mode eyeball, 0% decoder settle, guide glow.
- Known open: low-zoom visible vector node density (owner decision);
  scrub-commit view-update warning bisect; the unattributed 178 ms CA
  commit component.
