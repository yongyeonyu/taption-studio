# KPD — 30-min / 1,000-subtitle editing latency + lag test matrix — 2026-07-15

Purpose: make **every felt delay/lag** during editing of the owner's target
project measurable on a connected iPad, so a regression or an improvement is a
number, not a feeling. This spec is for Dex to implement + run; it extends the
existing `BetaDeviceTestRunner+InteractionPerformance` lane rather than replacing
it.

## Fixture (reuse the accepted device fixture)

- **1,800 s (30 min) source video, 1,000 subtitle cues, 300 clips** — the same
  fixture Dex already runs (session `2F6FBC29-…`). Source FPS pinned (declare the
  value; expect 30 fps).
- Cue distribution must be realistic, not uniform: mixed durations, some tight
  back-to-back cues, some long gaps, a few same-start/overlap groups, non-ASCII
  text in a subset (CJK width). Silence gap rows generated as in production.
- Declared **starting state** per case (playhead position, visible viewport
  window, zoom scale, edit-mode on/off) — latency depends on it.
- Every run records: app version/build, device thermal state at start, and
  whether editor viewport windowing is enabled (already logged as
  `editor_viewport_windowing_enabled`).

## The core gap this matrix closes

The current lane measures **Tier A only** — synchronous model/gesture *computation*
time (`timelineDerivedState`, gesture resolve), and it is honest that it "does not
claim SwiftUI focus latency or real-finger touch-to-photon." **But the lag the
owner feels lives mostly outside Tier A**: body-eval cascades, main-actor hops,
async settle, and dropped frames can all stall the screen while every synchronous
computation is under the 8.33 ms budget. So this matrix adds Tier B and Tier C and
requires **all three tiers per interaction**, not compute-ms alone.

### Tier A — synchronous computation (ms) — *exists, keep*
Per-operation model/gesture compute. Budget **8.33 ms** (120 Hz frame). Hook: the
existing `interactionPerformance*` sample/percentile helpers + `timelineDerived
State` substage profiler. Report p50/p95/max.

### Tier B — input-to-photon + frame health — *the felt-lag tier, NEW*
For each interaction, measure the path from the input event to the pixels
changing, and the frame health during it:
- **input→commit latency (ms)**: `os_signpost` interval from the gesture
  event handler (touch-down / drag-change / key event) to the `CATransaction`
  commit (or the next `CADisplayLink` callback) that reflects it. Use the existing
  `PerfSignpost` infrastructure; add begin/end points at the event entry and a
  post-commit observer. Report p50/p95/max **and the worst single hitch**.
- **dropped frames during the interaction window**: a `CADisplayLink` probe that
  counts frames whose timestamp delta exceeds `1.5 × (1/refreshRate)` over the
  scripted gesture. Report count + longest stall (ms). *Compute under budget must
  still show **0 dropped frames** to pass — this is the discriminator.*
- **body re-eval count**: count `NLEReactiveBodyInstrumentationPolicy.logReactive
  BodyEval` fires per interaction, by surface. A single tap that triggers many
  full `ContentView.body` / `EditorCanvasView` re-evals is felt lag even at low
  per-eval cost. Report count/interaction and the top surfaces.
- **main-actor hop + allocation**: count `logPlaybackTickMainHop(allocated:)` (and
  the equivalent for edit ticks) — a per-tick main hop that allocates is a jank
  source. Report hops/tick and allocated-hop ratio.
- **maximum refresh held**: must stay **120 Hz** through the interaction.

### Tier C — sustained resource — *partially exists, extend*
Over a long scripted session (see H-cases): CPU % p50/p95 (`PlaybackResource
Sampler` thread-CPU), process RSS drift (`MemorySnapshot` / `PlaybackResource
Sampler.rssBytes`), `ProcessInfo.thermalState` transitions, and whether max
refresh degrades over time. Report series, not just a point.

## Test-case matrix

Legend — **Cov**: `E` already in the lane (extend with Tier B/C), `N` new. Every
case runs Tier A+B; Tier C only where marked.

### A. Load / entry
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| A1 | Project open (cold) → first interactive timeline | app cold, project on disk | A,B,C | open→first-interactive p95 budgeted; 0 dropped frames after interactive |
| A2 | First cold `timelineDerivedState` build | just-opened | A | **known OPEN: cold p95 9.632 > 8.33** — track, don't gate green |
| A3 | Enter edit mode on a row | viewing, playhead mid | A,B | tap→caret-ready p95; body-eval count bounded; 0 drop |
| A4 | Exit edit mode | in edit mode | A,B | 0 drop |

### B. Scroll / zoom / navigation
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| B1 | Timeline horizontal fling across 30 min | zoomed to triangle | A,B | 0 dropped frames over the fling; 120 Hz held; input→commit p95 |
| B2 | Subtitle list fast scroll (1,000 rows) | list view top | A,B | 0 drop; materialized-row window stays bounded |
| B3 | Seek/jump playhead to distant timestamp (e.g. 2:00→27:30) | paused | A,B | seek→playhead-visible p95; 0 drop |
| B4 | Pinch zoom in/out across the triangle threshold | mid-zoom | A,B | pinch-classify p95 (reuse pinch-threshold work); zoom re-render 0 drop |
| B5 | Zoom to triangle then idle (steady-state redraw) | triangle | A,B,C | steady 120 Hz, no residual redraw churn |

### C. Playback
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| C1 | Tap play → first motion latency | paused mid-timeline | A,B | tap→first-frame-move p95 |
| C2 | Sustained playback 60 s | playing | B,C | dropped frames 0 (or budgeted); active-subtitle sync lag p95; CPU p95; thermal stable; 120 Hz |
| C3 | Active-subtitle highlight keeping up during playback | playing over dense cues | B | highlight-update lag p95; body-eval localized (not full re-eval) |
| C4 | Play → pause → play rapid toggling | playing | A,B | 0 drop on each toggle |

### D. Scrub / playhead (the god-object STEP 1 surface)
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| D1 | Waveform scrub drag (portrait) | paused | A,B | input→photon p95; **`@Published videoState` publishes == 0 mid-scrub** (STEP 1 contract); body-eval bounded; 0 drop |
| D2 | Timeline-nav scrub drag | paused | A,B | same contract; 0 drop |
| D3 | Global-canvas scrub | paused | A,B | 0 drop; playhead bridge tracks live frame |
| D4 | Scrub release → commit | mid-scrub | A,B | single `videoState` commit at release; no post-release stutter |

### E. Structural edit (D1 splice paths)
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| E1 | Boundary drag — trim start/end (length) | row selected | A,B | **already Tier A (5.41 ms)** → add Tier B: 0 drop, input→photon p95, body-eval count |
| E2 | Whole-subtitle move drag | row selected | A,B | already Tier A (5.21) → add Tier B |
| E3 | Edit-mode move drag | in edit mode | A,B | already Tier A (5.22) → add Tier B |
| E4 | Edit-mode boundary length | in edit mode | A,B | already Tier A (5.43) → add Tier B |
| E5 | Split a cue | playhead inside a cue | A,B | split→timeline-reflect p95; D1 supported (no full rebuild); 0 drop |
| E6 | Merge two cues | two adjacent selected | A,B | merge→reflect p95; D1 supported; 0 drop |
| E7 | Delete a cue | row selected | A,B | delete→reflect p95; D1 supported; 0 drop |
| E8 | Add a cue | playhead in a gap | A,B | add→reflect p95; D1 supported; 0 drop |
| E9 | Multi-select move | N rows selected | A,B | scales with selection, not with 1,000; 0 drop |

### F. Text edit
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| F1 | Per-keystroke typing latency | editing a row | A,B | **already Tier A (text input)** → add Tier B: key→glyph-visible p95; 0 drop while typing |
| F2 | Text commit (debounced) → timeline reflect | after typing pause | A,B | already logged (`post_text_commit`) → add Tier B |
| F3 | Undo | after an edit | A,B | undo→visible p95; changed-range splice (not full rebuild); 0 drop |
| F4 | Redo | after undo | A,B | same |
| F5 | Rapid typing burst (held key / fast input) | editing | A,B,C | sustained 120 Hz; no keystroke backlog; RSS stable |

### G. Selection / waveform
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| G1 | Tap a cue to select | viewing | A,B | tap→selection-visible p95; localized publish (no full re-eval); 0 drop |
| G2 | Waveform load → first render | just opened | A,B,C | load→visible p95; off-main; leaf-store update (no root invalidation) |

### H. Sustained / thermal (Tier C focus)
| ID | Interaction | Start state | Tiers | Pass |
|----|-------------|-------------|-------|------|
| H1 | 5-min mixed editing macro (scroll+scrub+drag+type+undo loop) | full project | C | CPU p95 bounded; RSS no monotonic growth; thermalState ≤ .fair; 120 Hz held throughout; dropped-frame total budgeted |
| H2 | 30-min-equivalent stress (accelerated edit stream) | full project | C | no thermal `.serious`; no refresh degradation; no leak |

## Reporting format (per case)

```
case <ID> <name>
  fixture: 1800s/1000cue/300clip  version:<v>  windowing:<bool>  thermal@start:<state>
  Tier A compute ms   p50/p95/max: __/__/__   (budget 8.33)
  Tier B input→photon p50/p95/max: __/__/__   worst hitch: __
         dropped frames: __   longest stall ms: __   maxRefresh: __Hz
         body-evals: __ (top surface: __)   main-hops/tick: __ (alloc ratio __)
  Tier C (if marked) CPU p50/p95: __/__  RSS start→end: __→__  thermal: __  refresh held: __
  document mutation: 0 (must)   D1 rebuild counts (edit cases): t/c/d/a
  verdict: PASS / OPEN(reason)
```

## Honest boundaries (state, don't paper over)

- The automatable Tier-B proxy is **touch-event → CATransaction commit**, not
  finger-to-emitted-light. True touch-to-photon (display pipeline + panel) still
  needs a **high-speed-camera manual owner check** for the handful of cases the
  owner reports as worst-feeling (portrait scrub, boundary drag, typing). Mark
  those cases as "auto Tier-B + manual photon confirm."
- `A2` cold p95 is a **known OPEN** item (9.632 ms); include it as tracked, not as
  a green gate, until its device owner closes it.
- Any case where Tier A passes but Tier B shows dropped frames is the **highest-
  signal finding** — it is exactly the felt lag that compute-only measurement
  misses, and it points at a body-eval/main-hop/async cause, not an algorithm.

## Suggested Dex implementation order

1. Add the Tier-B harness (signpost interval + `CADisplayLink` drop counter +
   body-eval/main-hop counters wired to the existing hooks), proven on E1/E2
   (already have Tier A) so the two tiers can be compared on a known case.
2. Extend the lane to the new interactions (A/B/C/D/E5–E9/F/G/H) reusing the
   fixture + scripted XCUI gestures.
3. Emit one structured record per case (format above) to the automation log +
   an `xcresult`, so runs are diffable across builds.
