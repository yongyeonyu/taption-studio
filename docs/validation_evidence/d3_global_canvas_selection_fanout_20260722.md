# D3 global-canvas overview drag — root-selection fan-out root cause + bounded fix

Date: 2026-07-22
Branch: `kpd/d3-global-canvas-selection-defer` (from `origin/main` `4230b0182`)
Scope: D3 30-minute / 1000-subtitle global-canvas overview drag root selection
fan-out. Instrumentation + one bounded, explicit selection-deferral policy.
Out of scope (measure-and-recommend only): waveform scrub, detailed timeline
live selection, subtitle/NLE index, seek cadence, project format, undo/autosave,
keyboard contract, and every other interaction bottleneck.

## Fixed optimization fixture

- `taption-perf-30m.mp4` SHA-256
  `230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae`.
- `taption-perf-30m.srt` SHA-256
  `24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d`,
  exactly 1,000 cues, 1800.003 s timeline, 60000/1001 fps, ~300 NLE clips.
- Retained provisional D3 baseline (installed `01.03.73 (405)`,
  connected iPad Pro 12.9-inch 6th gen, 120 Hz): global-canvas scrub input p95
  `368.85 ms`, longest stall `561.80 ms`, `30` dropped frames
  (`docs/validation_evidence/whole_app_top10_latency_baseline_20260722.md`,
  rank 6). Current-source exact-SHA rerun is Dex's device A/B gate.

## Root cause (static call graph — proven, not assumed)

An intermediate global-canvas overview drag tick is
`scrubTimelineNavigation(..., finished: false, usesGlobalCanvasOverviewSeekThrottle: true)`.

The existing overview defer only covers ONE of the three selection writers:

- `syncTimelineNavigationSelection` (writes `selectedSubtitleID`) is gated by
  `shouldSyncNavigationSelection = finished || !usesGlobalCanvasOverviewSeekThrottle`
  (`ContentViewModel+PlaybackTimeline.swift`). Already deferred. ✔

But `scrubTimelineNavigation` calls `previewTimelinePosition(toFrame:)`
UNCONDITIONALLY (before that gate), and `previewTimelinePosition` — plus any
throttled `seek(...)` — leak the other two root selections on every tick:

1. `previewTimelinePosition` → `syncSelectedNLEClipWithPlayhead(frame)`
   (`ContentViewModel+Playback.swift`) assigns `@Published selectedNLEClipID` at
   every NLE-clip crossing. Also reached via `publishLivePlaybackPosition`
   (the leaf publisher itself calls the clip sync). With ~300 clips an overview
   sweep crosses dozens of clip edges → dozens of `selectedNLEClipID` publishes.
   → **LEAK #1 (NLE clip).**
2. `previewTimelinePosition` → `syncPlaybackActiveSubtitleIfNeeded` →
   `syncPlaybackSelectionForActiveSubtitleIfNeeded` →
   `applyPlaybackSelectionSyncIfNeeded` assigns `@Published selectedSubtitleID`.
   `shouldDeferPlaybackSelectionSync` requires `isPlaying`, which is FALSE during
   a scrub, so the assignment is immediate. Across 1,000 cues an overview sweep
   crosses hundreds of subtitle boundaries → hundreds of `selectedSubtitleID`
   publishes. The same publish point is also reachable from the throttled
   `seek(...)` (`seek` calls `syncPlaybackActiveSubtitleIfNeeded`).
   → **LEAK #2 (subtitle).**

`videoState` is NOT a mid-scrub leak: during an intermediate tick
`activeTimelineScrubPreviewFrame != nil`, so `previewTimelinePosition` writes the
non-published `silentVideoState` and publishes only the leaf `playTimePublisher`.
This is confirmed by the retained `editingLatencyMidScrubVideoStatePublishCount`
instrumentation (`== 0`). The fan-out was the two selection leaks, not
`videoState`.

`ContentView` is the god-object's only `ObservableObject` observer, and
`@Published` fires `objectWillChange` in `willSet` with no equality check, so
each leaked selection publish invalidated the whole editor tree — including
`TimelineViewportCanvas` and unrelated keyboard/layout surfaces — on every
intermediate tick. That is the D3 body-evaluation fan-out.

The prior hypothesis (`scrubTimelineNavigation → previewTimelinePosition →
syncSelectedNLEClipWithPlayhead / syncPlaybackActiveSubtitleIfNeeded leaking root
selection ahead of the overview defer) is CONFIRMED by the call graph. The
companion claim that `TimelineViewportCanvas` accounts for the majority of the
retained 128 body evaluations is a SwiftUI-internal quantity that only the
device A/B can attribute; this PR proves and removes the causal driver (the
selection publishes) and instruments it, but does not itself measure body counts.

## Bounded fix (explicit deferred-until-release selection policy)

One gesture-scoped flag, `isDeferringGlobalCanvasOverviewSelectionPublication`,
set at the top of `scrubTimelineNavigation` iff
`usesGlobalCanvasOverviewSeekThrottle && !finished`, and cleared on the same
synchronous call via `defer`. It gates the TWO lowest-level root-selection
publish points — so every call path (`previewTimelinePosition`,
`publishLivePlaybackPosition`, `seek`) is covered by one seam:

- `syncSelectedNLEClipWithPlayhead`: computes the synced clip as before, then
  returns without assigning `selectedNLEClipID` while deferring.
- `applyPlaybackSelectionSyncIfNeeded`: returns without assigning
  `selectedSubtitleID` while deferring, and without arming the playback pending
  mechanism (no cross-tick state).

Projection/active-marker bookkeeping in `syncPlaybackActiveSubtitleIfNeeded`
still runs each tick (only the selected-ID publication is separated out and
deferred). The leaf playhead (`playTimePublisher` via
`publishLivePlaybackPosition`) publishes every tick — unchanged. On the release
(`finished`) tick the flag is off, so the final `selectedNLEClipID` and
`selectedSubtitleID` publish exactly once through the existing normal path;
release behavior is byte-for-byte the pre-existing behavior. A cancelled drag
(no `finished` tick) leaves selection at its pre-drag value with no lingering
pending state — which is the correct deferred-until-release outcome.

Detailed navigation (`usesGlobalCanvasOverviewSeekThrottle == false`) and
waveform scrub never set the flag → their live selection semantics are
unchanged.

### Files changed (product)

- `ios/Taption/UI/Release/ContentViewModel.swift` — flag + DEBUG instrumentation
  counters; `selectedNLEClipID`/`selectedSubtitleID` publish counters.
- `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift` — set/clear
  the flag around an intermediate overview tick.
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift` — gate the NLE-clip
  publish point.
- `ios/Taption/UI/Release/ContentViewModel+PlaybackSubtitleSync.swift` — gate
  the subtitle publish point.

### Instrumentation (device A/B + source proof)

- `#if DEBUG` counters on `ContentViewModel`:
  `editingLatencySelectedSubtitlePublishCount`,
  `editingLatencySelectedNLEClipPublishCount`,
  `editingLatencyOverviewDeferredSelectionSuppressedCount`.
- `BetaDeviceTestRunner+EditingLatencyMatrixCases.swift` D3 reports
  `mid_drag_selected_subtitle_publish_count`,
  `mid_drag_selected_nle_clip_publish_count`,
  `overview_deferred_selection_suppressed_count`,
  `d3_root_selection_publish_contract_passed`; D2 reports the same selection
  counts to prove detailed-navigation live selection did not regress.

## Source-level proof (this PR, KPD)

Focused suite `GlobalCanvasOverviewSelectionDeferralTests`
(`ios/TaptionTests/UI/`) — foreground simulator run
`6 executed / 6 passed / 0 failed / 0 skipped` (xcresult `totalTestCount 6`):

- `intermediateOverviewDragDefersRootSelectionAndKeepsLeafLive`: 36 intermediate
  overview ticks → `selectedSubtitleID`/`selectedNLEClipID` publishes `0/0`,
  suppressed-count `> 0`, leaf `playTimePublisher` delivered every input,
  `videoState` frozen. PASS.
- `overviewReleasePublishesFinalSelectionExactlyOnce`: release → each selection
  publishes ≤ 1 with the exact final value; exact final root frame. PASS.
- `detailedNavigationScrubKeepsLiveSelection`: same drag without the overview
  throttle still publishes selection live (non-regression). PASS.
- `cancelWithoutReleasePublishesNoSelectionAndLeavesFlagClear`. PASS.
- `singleClipTimelineNeverPublishesClipSelectionDuringOverview`. PASS.
- `overviewReleaseIntoGapResolvesFinalSubtitleAndClipExactly`. PASS.

### Foreground verification gates (2026-07-22, no background execution)

Base: `origin/main` `4230b0182`. Simulator: iPad Pro 11-inch (M5), iOS 26.
Every command ran in the foreground to a real exit code; a prior interrupted
build bundle was discarded and a fresh timestamped bundle was used.

- `xcodebuild build-for-testing` (Debug, simulator): exit `0`, `0` errors —
  `ios/Reports/Logs/d3-buildfortest-20260722T155844Z.log`.
- Focused `GlobalCanvasOverviewSelectionDeferralTests`
  (`test-without-building`): exit `0`, `6/6 passed` —
  `ios/Reports/TestResults/d3-focused-20260722T155857Z.xcresult`,
  `ios/Reports/Logs/d3-focused-20260722T155857Z.log`.
- Adjacent playback-selection suites
  (`PlaybackSelectionSyncFramePolicyTests`,
  `PlaybackBoundaryRootInvalidationTests`, `PlaybackPublishBudgetProofTests`):
  exit `0`, `10/10 passed` (xcresult `totalTestCount 10`) —
  `ios/Reports/TestResults/d3-adjacent-20260722T155958Z.xcresult`,
  `ios/Reports/Logs/d3-adjacent-20260722T155958Z.log`.
- `git diff --check`: exit `0`.
- `ios/Scripts/validate_version.sh`: `Version OK: 01.03.90` (version unchanged —
  no bump in scope).
- `xcodebuild build -destination 'generic/platform=iOS'` (arm64 device): exit
  `0`, `0` errors — `ios/Reports/Logs/d3-generic-arm64-20260722T160025Z.log`.

Device acceptance (leaf p95 / body-count attribution) remains Dex's USB iPad A/B
gate against this exact PR head, per the section above.

## Device acceptance (Dex, exact PR head, USB iPad, same fixture)

Tier-B timeout `0`; leaf input→display p95 ≤ 16.67 ms, max ≤ 33.33 ms; total
body `128 → ≤ 64` or an evidence-based revised surface gate; D1/D2 latency and
body evaluation ≤ 10% regression; release final frame/IDs exact;
`d3_root_selection_publish_contract_passed == true`.

## Next-ranked bottlenecks (report-only, not in this PR)

Per the retained ranking, the dominant end-to-end cost remains waveform load /
project-open first-interactive (rank 1–2, ~45 s), owned by the separate
project-open/waveform candidate (PR #19). After D3, the next bounded interaction
targets are rank 4 rapid play/pause and rank 5 scrub-release commit.
