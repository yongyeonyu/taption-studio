# iPad device-log performance findings — 2026-07-14

Device-free analysis of captured physical-iPad logs (no live device; iPad was
offline). Source: `ios/Reports/BetaDeviceTest/` build `01.02.25 (257)` physical
runs, primarily the STT2 refinement captures, cross-checked against the
`video-analysis-alignment` and codec-route captures. Goal per owner: identify
where performance can still improve.

## Method

Parsed the `automation-latest.jsonl` / `beta-device-test.jsonl` event streams
and `beta-device-test-analysis.json` summaries. Extracted every numeric `*_ms` /
`elapsed` metric grouped by event, ranked by max/p95, and correlated the worst
main-actor stalls against neighbouring events by timestamp. `process_uptime_ms`
(wall clock) was excluded as noise.

## Where the perf signal lives

Only the STT2 physical runs populate main-actor responsiveness metrics (7 of the
captures). The functional/video-analysis runs leave heartbeat/latency null, so
they carry no timing signal. Key measured values (worst-of-runs):

- `main_actor_heartbeat` during STT2 prewarm probe: **p50 ≈ 17 ms, p95 ≈ 73 ms,
  max ≈ 116 ms** (sample_count 12; consistent across 5 STT2 runs: p95 54–73,
  max 86–116).
- `nle_multisource_composition_rebuild_completed`: **44 ms median, 78 ms max**
  (n=9), `reason=clip_split`.
- `waveform_loaded elapsed_ms`: up to **3277 ms** (median 712); partial load
  615 ms.
- `cut_boundary_background_scan_started waited_for_waveform_ms`: up to **350 ms**.
- STT2 playback heartbeat p95 ≈ 17–24 ms; playback start latency ≈ 7–9 ms.

At 120 Hz the frame budget is 8.33 ms, so a 73 ms p95 main-actor stall drops
~9 frames and the 116 ms max ~14 frames — a direct hit to the ★always-120Hz
invariant while it occurs.

## Findings (ranked)

### P1 — Waveform-load completion re-renders on the main actor (73 ms p95 / 116 ms max)

**Evidence.** The heartbeat probe labelled `main_actor_heartbeat_during_prewarm`
is the only source of the 73/116 ms stall. Correlating the worst sample
(19:34:52.274Z) against the event stream:

```
-331 ms  whisper_menu_model_cache_restored (preflight)
-327 ms  whisper_menu_model_prewarm_started
-204 ms  waveform_loaded  elapsed_ms=3277   ← completes inside the probe window
```

The stall coincides with **waveform-load completion**, not with the prewarm task
itself. The prewarm task is already clean: `WhisperKitRecognitionRuntime` is an
`actor` (model load / Core ML compile run off-main), and the model-artifact
checksum is wrapped in `Task.detached(priority: .utility)`
(`ContentViewModel+WhisperMenuRecognition.swift:855` and `:2796`). So prewarm is
not the culprit — it merely overlaps the window.

**Root cause.** `applyWaveformLoadResult` (`ContentViewModel+Waveform.swift:634`)
runs on the main actor and performs three `@Published` mutations back to back —
`waveformPeaks` (all peaks for the clip), `waveformCache`, `waveformLoadState`.
The handler body is cheap, but the three separate mutations drive a synchronous
SwiftUI re-render of the waveform track that builds visuals from the full peak
array (tens of thousands of peaks for 180 s audio) on the main thread. That
render pass is the stall.

**Direction (needs device validation by Dex).**
- Window the waveform render to the visible range + LOD, mirroring build 258's
  subtitle-track static-render retention and the existing C103 “visible-range /
  render-node fan-out” item — the waveform track is the same shape of problem.
- Coalesce the three completion mutations into a single transaction so the view
  invalidates once, not three times.
- Prepare render-ready data (downsampled peaks / path geometry) off-main in the
  loader and hand the main actor a ready-to-draw payload.
- Files: `ContentViewModel+Waveform.swift:634` (`applyWaveformLoadResult`) and
  the waveform track view it feeds.

**Confidence.** Medium. The correlation is a single decisive window (n=1) over a
12-sample heartbeat; the waveform handler is confirmed main-actor by code. A
secondary contributor — Core ML load system contention during prewarm — cannot
be ruled out from these logs. Recommend Dex add per-subsystem main-actor
attribution (or a signpost around the waveform render) to split the two before
committing a fix.

### P2 — NLE composition rebuild costs 44–78 ms per clip edit

**Evidence.** `nle_multisource_composition_rebuild_completed`
`composition_rebuild_elapsed_ms` 44 (median) → 78 (max), n=9, `reason=clip_split`,
`clip_count=5`, single video track. `operation_elapsed_ms == rebuild_elapsed_ms`,
so the rebuild is the whole cost.

**Direction.** A clip split rebuilds the whole `AVMutableComposition`. Build the
composition off the main actor and/or incrementally (only the changed
segment range) rather than a full rebuild per edit. Discrete-action hitch, not a
continuous one, so lower priority than P1 — but 78 ms is still ~9 dropped frames
at the moment of a split.

**Confidence.** High on the measurement; the off-main/incremental split needs
Dex to confirm against the composition builder’s threading.

### P3 — Waveform load latency and downstream serialization

**Evidence.** Full `waveform_loaded` up to 3277 ms; `waveform_partial_loaded`
615 ms; `cut_boundary_background_scan_started` waited up to 350 ms for the
waveform.

**Direction.** Partial/progressive waveform already exists (615 ms to first
partial). Ensure downstream consumers (cut-boundary scan, VAD) act on the
partial rather than blocking on the full 3.3 s load. Mostly a scheduling/
dependency-ordering improvement, not a main-thread hitch.

**Confidence.** Medium; the 350 ms wait is real but the load itself is async
(off-main), so user-visible impact is start-of-analysis latency, not frame drops.

## Confirmed healthy — no action (avoid false leads)

- **Trackpad drag** is responsive: `first_move_to_first_preview_ms` 10.7,
  `mode_lock_to_first_preview_ms` 2.4, `render_packet_rebuild_count` 0,
  `snap_candidate_lookup_count` 0, coalesced 230 touches → 15 model commits →
  11 SwiftUI publishes. The one-off 286 ms touch→visual gap was gesture-start
  arbitration (n=2), not a systemic hitch.
- **Publish coalescing is working**: the `swiftui_playback_publish_budget`
  c107b/c109/c110/c111/c117/c127 counters show the existing throttle
  (125 ms publish interval, 83 ms boundary-suppression window) suppressing/
  coalescing as designed. The large `frame_time_*_ms` on that event reflects the
  intentional throttle window, not per-frame render time — do not treat as a hitch.
- STT2 playback heartbeat (p95 17–24 ms) and start latency (7–9 ms) are within a
  reasonable range.

## Suggested priority

P1 (waveform completion render / windowing) is the highest-value 120 Hz win and
aligns with the already-open C103 windowing direction. P2 (composition rebuild
off-main/incremental) is a clean secondary. Both need Dex device measurement to
validate the fix before landing; P1 additionally needs one instrumentation pass
to separate waveform-render cost from Core ML contention.
