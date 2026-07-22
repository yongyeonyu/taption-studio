# Taption 01.03.96 (428)

- Release app version: `01.03.96`
- Document version: `01.03.96-ios`
- App build number: `428`
- Bundle identifier: `com.taption.app`

## Scope

- Continues the PR20 D3 retained-playhead checkpoint (01.03.95 / 427). Adds two
  isolation fixes so a spine-enabled paused global-canvas overview scrub stops
  re-evaluating the timeline Canvas body and stops republishing root selection
  through delayed asynchronous callbacks.
- Root cause A — legacy render-clock isolation. `TimelineViewportCanvas` owns the
  legacy `TimelinePlaybackRenderClock` as a `@StateObject`. During a spine-enabled
  non-interpolating paused overview scrub its `@Published interpolatedTime` was
  still mutated by `playbackRenderClock.sync` on every leaf tick, re-evaluating
  the whole `TimelineViewportCanvas.body` per input even though the retained
  `spineRenderClock` already moves the CALayer playhead leaf. The leaf-tick
  `sync` is now skipped for the spine-enabled non-interpolating paused case only
  (`TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock`). The
  legacy `@State` fallback with the spine off, and actual/centered interpolating
  playback, keep syncing unchanged.
- Root cause B — persistent asynchronous overview selection deferral. The 427
  deferral flag was only synchronous-stack scoped, so asynchronous seek /
  periodic time-observer callbacks arrived after the `defer` cleared and
  republished `selectedSubtitleID` and `selectedNLEClipID` 1–3 times per gesture.
  A gesture-persistent flag now keeps the two root selection publishes deferred
  for the whole active preview (gated by a live `activeTimelineScrubPreviewFrame`
  so a stale flag can never suppress selection after the preview ends). It is
  cleared before the exact release so the final selection publishes exactly once,
  and cleared safely on cancel, playback toggle, media swap, or a non-overview
  transition. Late stale callbacks after release cannot double-publish.
- The exact 44-step (zoomIn 22 + zoomOut 22) bidirectional zoom sweep harness and
  its fail-closed per-scale contract are preserved: mid-drag selected subtitle
  `0`, selected NLE clip `0`, suppressed selection `> 0`, committed root video
  publish `<= 1`, body-eval attribution captured. Physical p95 / max remain
  device-only acceptance.

## Verification

- Exact-head generic iOS build, simulator build-for-testing, focused route-policy
  and overview selection-deferral tests (including the new delayed asynchronous
  callback tests), connected USB iPad install/launch, and installed metadata
  readback are the required gates before pushing this checkpoint.
- The bidirectional 22-step warm latency, the ≥50% `TimelineViewportCanvas`
  body-eval A/B reduction (spine on vs off), the mid-scrub root-publish contract,
  the D3 root selection-publish contract, and the `<= 1` committed root-publish
  contract remain physical-device runtime gates owned by Dex; foreground
  build/install proof does not close them.
- Runtime behavior and the open PR performance gates remain separate from
  build/install proof.
