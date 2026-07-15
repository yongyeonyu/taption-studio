# Handoff: ContentViewModel god-object — STEP 1 (timeline-scrub `videoState` coalescing)

**Author:** KPD · **Date:** 2026-07-15 · **Status:** design only, NOT implemented.
**For:** Dex (owner decision 2026-07-15 — this change touches scrub playhead *rendering*, so Dex implements + device-verifies rather than KPD landing it build-unverified).

Line numbers are verified against `main` at handoff time (`4a801ce85` era) but this file
is actively edited — **fresh-read every site before editing**; treat line numbers as hints.

---

## Why this is STEP 1

`ContentViewModel` (`ios/Taption/UI/Release/ContentViewModel.swift`) is a 89-`@Published`
god-object. `@Published var videoState: VideoPresentationState` (~:342) fires
`objectWillChange` → re-runs the whole `ContentView.body` (which eagerly rebuilds
`EditorCanvasView` with ~150 args + non-Equatable closures) on **every** assignment.

Live **playback** already avoids this: it routes position through the narrow
`playTimePublisher = PassthroughSubject<(currentTime, currentFrame), Never>()`
(`ContentViewModel.swift:293`) via `publishLivePlaybackPosition(...)`
(`ContentViewModel+Playback.swift:~819`), and keeps a non-`@Published` mirror
`silentVideoState` (`ContentViewModel.swift:340`). So playback does **not** churn
`@Published videoState` per frame.

**Timeline scrub does.** `previewTimelinePosition(toFrame:)`
(`ContentViewModel+Playback.swift:~1586`) and the coalesced `seek(...)`
(`~1536-1571`) assign `videoState = targetState` per tick. This STEP removes that
asymmetry: route scrub position through the narrow publisher + `silentVideoState`,
and only commit `@Published videoState` at scrub-end.

Full #2 plan: **(1) this** → (2) wrap stable `EditorCanvasView` inputs in
Equatable subviews for diff-skip → (3) split remaining `@Published` into
domain sub-`ObservableObject`s. Do 1 first, verify, then reassess.

---

## Verified consumer map (evidence)

**Q1 — `TimelinePlayerSync.synchronizedTimelineState(from:targetFrame:)`**
(`ios/Taption/UX/Common/PlaybackSync/TimelinePlayerSync.swift:116-133`) changes only
`currentTime` + `currentFrame`; `totalFrames`/`fps` are recomputed from the source
state's own duration/fps so they resolve to the **same** values mid-scrub. Effectively
**position-only**. The `videoState.didSet` cache-invalidation guard
(`ContentViewModel.swift:342-359`) keys on `normalizedFPS`+`totalFrames` only, so during
scrub `oldSignature == newSignature` → **no cache invalidation today**; the per-tick cost
is purely `objectWillChange` → `body`. (Edge: only a first-tick `totalFrames: 0 → resolved`
flip would invalidate — not steady state.)

**Q2 — `playTimePublisher` subscribers** (sole producer `publishLivePlaybackPosition` →
`.send` at `ContentViewModel+Playback.swift:~830`):

| # | Subscriber (`.onReceive`) | Effect |
|---|---|---|
| 1 | `TimelinePlayheadOverlayComponents.swift:~374` | `@State livePlaybackPosition` (frame-deduped ~:382) → overlay **time/frame TEXT** + diagnostics only |
| 2 | `VideoPlayerPanelOverlays.swift:~733` (`LivePlaybackPositionBadge`) | badge **text** (no dedup) |
| 3 | `WaveformPanelView.swift:~210` | `livePlaybackFrame` (clip-crossing gated) → NLE clip highlight |
| 4 | `SubtitleGlobalCanvasView.swift:~129` | pixel-bucketed → mini-map/global playhead marker |
| 5 | `SubtitleFrameTrackView.swift:~2813` | diagnostics only |
| 6 | `TimelineViewportCanvas.swift:~1320` | when **not** interpolating (i.e. scrub) sets `localPlayheadFrame = timeInfo.currentFrame` (~:1322) → viewport playhead via `renderFrame` (~:1092). **Publisher-ready.** |

**Q3 — during scrub, per element:**
- **(a) Video preview frame:** AVPlayer-driven via `playbackController.scrubSeek(to:)`
  (`ContentViewModel+Playback.swift:~1563`), NOT `videoState`. `VideoPlayerPanelView`
  renders from `let player: AVPlayer` (`:36,158,337`); `videoState` supplies only
  `.resolution`/`.sourceName`. **Unaffected by coalescing.** ✅
- **(b) Timeline playhead — MIXED (the crux):**
  - `TimelineViewportCanvas` reads `localPlayheadFrame` (`:1093`); its `onReceive` branch
    (`:1322`) already handles scrub — just isn't fired today. **Publisher-ready, no change.** ✅
  - `TimelinePlayheadOverlayView` (waveform↔subtitle **bridge line + interactive slice
    handle**) renders from the prop `playheadBridge` and from **`videoState.currentFrame`
    directly** (`TimelinePlayheadOverlayComponents.swift:305,320` bridge;
    `:338-344` slice `positionFrame: FrameClockSync.clampedFrame(videoState.currentFrame,…)`).
    The prop is computed by the parent from `videoState.currentFrame`
    (`EditorCanvasView+Widgets.swift:200,241`). **Hard dependency on the `@Published`
    tick → requires Edit D.** ⚠️
- **(c) Active-subtitle highlight:** via `selectedSubtitleID` (`@Published`) set inside
  `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` (`:~1045`) from the **passed**
  `currentFrame` param (called by `previewTimelinePosition` ~:1591). Boundary-crossing only,
  not per-tick, no `videoState.currentFrame` publish dependency. **Unaffected.** ✅

**Q4 — callers of `previewTimelinePosition(toFrame:)`** (only two, both scrub entry points,
in `ContentViewModel+PlaybackTimeline.swift`):
- `scrubWaveform(...)` (~:259): reads `videoState.currentFrame` as a **dedup guard** (~:265)
  and `snapPlayheadFrameToVAD` reads it for **haptic dedup** (~:475) — both go stale under
  coalescing → **Edit C**. After the call it reads only `videoState.durationFrameTime` (stable).
- `scrubTimelineNavigation(...)` (~:349): reads only stable fields after the call
  (`durationFrameTime`, `normalizedFPS`); seek/selection use the local `targetFrame`. No
  new-frame dependence.
- Derived `@Published`s are safe: `editableTimelineTotalFrames` uses `totalFrames` (stable);
  `canvasVideoState` feeds only AVPlayer resolution/sourceName.

**Q5 — `publishLivePlaybackPosition` safe during scrub?** Yes
(`ContentViewModel+Playback.swift:~819-834`): **not** gated to `isPlaying`; its internal
`syncSelectedNLEClipWithPlaybackFrame` **is** gated `guard isPlaying || playbackController.isPlaying`
(~:838) → no-op during scrub; then dedups on frame and `.send`s. `resetPlaybackPositionPublisher`
(~:929) is already called inside `seek()` (~:1567). `playbackPositionPublishMinimumInterval = 1/15`
(~:34) is used only by the *playback* coalescer, not by the raw publisher call.
**Coupling caveat:** subscribers #1/#2 **nil out** `livePlaybackPosition` on
`onChange(of: videoState.currentFrame)` — so publishing during scrub only "sticks" if
`videoState` is **also** frozen mid-scrub. **Edits A+B must land atomically.**

---

## STEP-1 edits (minimal, behavior-preserving) — 3 files

Scrub-end is already signalled: callers set
`activeTimelineScrubPreviewFrame = finished ? nil : targetFrame` **before**
calling `previewTimelinePosition` (`+PlaybackTimeline.swift:~266,~365`), and `seek(...)`
is invoked `usesScrubCoalescing: !finished` (~:424). Use `activeTimelineScrubPreviewFrame != nil`
as the "mid-scrub" predicate.

- **Edit A — `previewTimelinePosition`** (`ContentViewModel+Playback.swift:~1586-1594`):
  when `activeTimelineScrubPreviewFrame != nil` (mid-scrub) → `silentVideoState = targetState`
  + `publishLivePlaybackPosition(targetState, reason: "timeline_scrub_preview")` instead of
  `videoState = targetState`; keep `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`. When
  `nil` (scrub-end/commit) → keep existing `videoState = targetState`.
- **Edit B — `seek(...usesScrubCoalescing:)`** (`~1536-1571`): when
  `usesScrubCoalescing == true`, skip the `videoState = targetState` at ~:1570 and
  `publishLivePlaybackPosition(targetState, …)` instead (`silentVideoState = targetState`
  at ~:1559 and `scrubSeek` at ~:1563 already run). When `false`, unchanged.
- **Edit C — stale synchronous reads → mirror**: `scrubWaveform` dedup guard
  (`+PlaybackTimeline.swift:~265`) and `snapPlayheadFrameToVAD` haptic compare (~:475)
  read `silentVideoState.currentFrame` instead of `videoState.currentFrame`.
- **Edit D (REQUIRED) — `TimelinePlayheadOverlayView`**
  (`TimelinePlayheadOverlayComponents.swift:~300-401`): render bridge + slice from the
  live position when `livePlaybackPosition != nil` — use the already-computed
  `liveProjectedBridge` (~:304) for `bridgeView`/localized-overlay x, and
  `positionState.currentFrame` (not `videoState.currentFrame`) for the slice `positionFrame`
  (~:341). Without D the bridge line + slice handle freeze at scrub-start while only the
  text tracks.

`TimelineViewportCanvas`, the badge, waveform clip highlight, and global mini-map need
**no change** — their `onReceive` branches already handle scrub once `videoState` stops
churning.

---

## Risks / must-verify

1. **`TimelinePlayheadOverlayView` bridge+slice freeze (HIGH, must-fix via Edit D).** A
   view-rendering change, not VM-contained.
2. **`livePlaybackPosition` nil-out race (HIGH, structural).** Only safe if A+B ship together
   with a frozen mid-scrub `videoState`.
3. **Stale dedup/haptic reads (LOW).** Edit C; cosmetic if missed.
4. **Badge re-eval every tick (LOW).** `publishLivePlaybackPosition` isn't interval-throttled
   here; same rate as today's churn but isolated to a leaf. Optionally add frame-dedup.
5. **Scrub-end double-assign (LOW).** At `finished`, Edit-A `nil` branch + `seek(finished)`
   both set `videoState` to the same final frame → `onChange` sees equal frames, no flicker.
   Verify no double cache-invalidate.
6. **Other playhead surfaces (MEDIUM — device).** Portrait waveform bridge, landscape editing
   frames (`TimelineLandscapeEditingFrameControls`, `TimelineDiamondHandleView`), global-canvas
   overview each host different renderers; only `TimelineViewportCanvas` + leaf badges are
   confirmed publisher-ready. Trace these before trusting.

## Device-verification checklist (why this can't land build-unverified)

Watch the playhead **track the finger continuously during an active drag** (no freeze,
no snap-back, no lag), then land cleanly at release, in each surface:
- [ ] Portrait waveform scrub (bridge line + interactive slice handle)
- [ ] Timeline-navigation scrub (`scrubTimelineNavigation`)
- [ ] Landscape editing frames
- [ ] Global mini-map marker
- [ ] Active-subtitle highlight still flips at boundary crossings during scrub
- [ ] Video preview frame still tracks (AVPlayer seek) — should be unchanged
- [ ] Confirm the win: `ContentView.body` / `EditorCanvasView` no longer re-materializes per
      scrub tick (Instruments or the existing DEBUG body/rebuild counters).

## Expected benefit

Removes per-scrub-tick `objectWillChange` → `ContentView.body` re-eval + ~150-arg
`EditorCanvasView` re-materialization. This is the medium-impact half of god-object #2;
STEP 1 in isolation is the highest value-per-risk slice. Combine with the already-landed
`editorPanelSubtitles` memo (commit `44b3308f5`) which removed the per-body sort.
