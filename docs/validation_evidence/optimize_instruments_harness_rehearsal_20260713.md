# Optimize oldest-iPad Instruments harness rehearsal — 2026-07-13

## Purpose

Close the tooling gap for the remaining runtime optimization gate in
`docs/planning_queue/ACTION_ITEMS.md` without
misrepresenting the connected iPad Pro 12.9-inch (6th generation) as the oldest
supported device.

## Added gate tooling

- `ios/Scripts/run_oldest_ipad_instruments_ab.sh`
  - records baseline (`AISS_NLE_RENDER_SPINE=0`) and candidate (`=1`) on the
    same device and fixture;
  - uses the Instruments SwiftUI template, including Time Profiler;
  - drives the app's `nle_playback` plan with 320 dense subtitles;
  - attaches to the newly launched Taption PID, not a stale process;
  - rejects non-iPad-7 product types by default. `ALLOW_NON_OLDEST_DEVICE=1`
    produces rehearsal-only status and cannot close the completion gate;
  - supports partial-lane retries through `LANES=baseline` or `candidate`.
- `ios/Scripts/analyze_instruments_trace.py`
  - exports Time Profiler, SwiftUI updates, hitches and potential hangs;
  - isolates the Taption process case-insensitively (`Taption`/`taption`);
  - reports sampled CPU/main-thread CPU, P/E-core samples and dominant stack
    category (`swiftui_layout`, `text_measurement`, `media_decode`, allocation,
    other).
- Analyzer unit tests: `3/3 PASS`.

## Current-device rehearsal

Artifact root (local, ignored):
`ios/Reports/Instruments/optimize-instruments-rehearsal-245-r3/`.

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5,
`00008112-000964980E45401E`. Each trace is approximately 25 seconds and uses the
same 60-second 1080p media plus 320-subtitle fixture.

| Metric | Baseline | Candidate | Delta |
| --- | ---: | ---: | ---: |
| Sampled CPU | 26.679% | 28.131% | +1.452pp |
| Sampled main-thread CPU | 22.617% | 22.949% | +0.332pp |
| SwiftUI updates | 620,678 | 629,338 | +8,660 |
| SwiftUI update total | 3,628.510ms | 3,625.907ms | -2.603ms |
| SwiftUI update max | 7.924ms | 7.264ms | -0.660ms |
| Hitches | 0 | 0 | 0 |
| Potential hangs | 0 | 0 | 0 |

Both lanes classify `swiftui_layout` as the dominant sampled stack category.
The candidate fails the improvement gate because sampled CPU, main-thread CPU
and SwiftUI update count increased. No flag promotion or render-engine expansion
is justified from this rehearsal.

## Failed attempts kept separate

- All-process capture worked but produced a roughly 749MB trace and excessive
  host post-processing; it was replaced by PID attach.
- The first candidate attach selected a stale Taption PID and ended after
  1.318 seconds with zero samples. The harness now terminates the prior app and
  waits for the new PID. That attempt is runner noise, not product evidence.

## Remaining completion evidence

- iPad 7th generation (`iPad7,11` or `iPad7,12`) baseline/candidate traces.
- Retained physical scrub signpost comparison: FPS up, hitch ms/s down and
  device-max refresh held.
- Manual open/playback smoothness and text-editing/accessibility non-regression.

Final-device capture command:

```bash
cd ios
DEVICE_ID=<connected-iPad-7-coredevice-id> \
MEDIA_PATH=<60s-or-longer-video> \
SUBTITLE_PATH=<paired-subtitle-fixture> \
RUN_ID=optimize-oldest-ipad-final \
Scripts/run_oldest_ipad_instruments_ab.sh
```

Until all three exist, `completion_gate_closed` remains `false`.
