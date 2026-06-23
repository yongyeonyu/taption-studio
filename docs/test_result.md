# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은
`Reports/Logs/`, `Reports/Snapshots/`, `docs/releases/`, git history에 맡긴다.

## Current Verification Snapshot

- date: `2026-06-23`
- branch: `main`
- scope: build 63 playback invariant metric proof and TestFlight upload gate
- release baseline: `v01.00.15`
- latest accepted TestFlight baseline: build `63`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`

## Focused Proof For Playback Metrics And Invariants

- Metal full migration protocol first draw-loop patch passed:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -quiet`
- Metal draw-loop coverage:
  renderable `TimelineMetalSurfaceView` frames now schedule draw immediately
  instead of taking the old fixed 50ms delay; only layout-not-ready retries keep
  a short 120Hz frame retry delay.
- Metal surface cadence coverage:
  `TimelineMetalSurfaceView` now applies `MTKView.preferredFramesPerSecond`
  from the render packet display Hz, clamped by playback FPS cap, while keeping
  the existing on-demand draw model:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -quiet`
- Metal/Layer visual ownership coverage:
  `SegmentTimelineChromeOverlayView` now mounts only for the `swiftui` backend;
  `layer` and `metal` use the render surface segment fill/stroke path and
  report a lower SwiftUI overlay node estimate. Metal dashed segment chrome
  omits the base solid stroke so boundary-adjusted dashed primitives are not
  filled back in by the base segment stroke:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUINodeEstimateDropsChromeOverlayForLayerAndMetal -only-testing:TaptionTests/TimelineRenderPacketTests/packetCarriesBackendLayoutAndSegmentState -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
- UIKit input-overlay pass-through coverage:
  `TimelineInputOverlayUIView.point(inside:)` now captures only overlay-owned
  candidate targets and passes segment body/global-canvas/empty-area touches
  through to the existing SwiftUI/text-input/viewport path. Playhead and
  boundary handles are the current overlay-owned routes. The overlay also
  exposes `onCapturedInput` for playhead/boundary commit routing without
  changing callers outside the overlay flag. Captured `.playhead` input
  now routes through the existing trackpad playhead scrub callbacks with
  content-coordinate conversion, release-only `finished = true`, cancel cleanup,
  and duplicate in-flight frame filtering:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterPrioritizesPlayheadBoundaryAndSegmentTargets -only-testing:TaptionTests/TimelineRenderPacketTests/inputSampleKeepsPredictedTouchesOutOfCommitLocation -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayPlayheadRouteUsesContentCoordinateAndPhaseSemantics -quiet`
- Boundary handle input metadata coverage:
  `TimelineRenderPacket` now carries mounted boundary handle input targets for
  diamond and arrow controls, and `TimelineInputRouter` resolves those explicit
  content-space rects before falling back to generic segment-boundary tolerance.
  This metadata is now used by the overlay boundary route when
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/boundaryInputTargetFactoryMatchesMountedHandleRects -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
- Boundary overlay route-policy coverage:
  `TimelineInputOverlayPreview` can carry captured boundary target metadata, and
  `TimelineInputOverlayBoundaryRoutingPolicy` now maps boundary overlay samples
  to the existing handle semantics. Coverage proves touch-offset preservation,
  arrow `.singleEdge`, late-bound
  `.singleEdgeMove`, diamond `.pairedBoundary` clamping, ended finish, and
  cancelled cleanup decisions:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -only-testing:TaptionTests/TimelineRenderPacketTests/boundaryInputTargetFactoryMatchesMountedHandleRects -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
- Boundary overlay capture coverage:
  with `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, boundary handles are now captured
  by the UIKit overlay and forwarded to the existing boundary gesture manager
  paths. The overlay preserves the existing 0.4s/10px arrow long-press
  threshold for `.singleEdgeMove`, sends the same haptic on activation, and
  keeps segment/global/text surfaces plus generic boundary hits without
  explicit metadata pass-through:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation -quiet`
- Global canvas overlay route-policy coverage:
  `TimelineInputOverlayGlobalCanvasRoutingPolicy` now maps global-canvas overlay
  samples to the same frame calculation used by
  `SubtitleGlobalCanvasSnapshot.frame(atViewportX:width:)`, with began/moved
  preview, ended commit, and cancelled cleanup phase decisions. With
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, `globalCanvas` is now captured by the
  UIKit overlay and routed back through the existing global-canvas navigation
  path. The SwiftUI global-canvas scrub gesture is disabled while the overlay
  flag is active so the smoke test proves the overlay-owned route instead of a
  legacy gesture fallback. Edit-mode keyboard preservation uses the same
  touch-began/touch-ended callbacks as the trackpad and boundary handles, but
  only while timeline text editing or keyboard preservation is active:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-overlay-globalcanvas-smoke-after4.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-overlay-globalcanvas-smoke-13-after.xcresult -quiet`
- Metal default-candidate flag-combination smoke coverage:
  `TimelineRenderDiagnosticsView` now logs the active optimization flags in
  `timeline_render_packet_sample`. The global-canvas UI smoke runs the combined
  candidate with `AISS_TIMELINE_RENDER_BACKEND=metal`,
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`,
  `AISS_TIMELINE_ON_DEMAND_HANDLES=1`,
  `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=1`, and
  `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1`. The test asserts the Metal
  backend, all candidate flags, `playback_render_fps_cap == 120`, Metal node
  estimate parity, and a captured `global_canvas` ended overlay sample with
  actual commit location. Latest simulator samples report `display_hz == 60`,
  so ProMotion 120Hz remains a real-iPad default-switch proof:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/renderOnlySubtitleDragPreviewDefaultsToRenderOnlyPath -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/onDemandTimelineHandleMountingDefaultsToFullVisibleChrome -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/onDemandTimelineChromeOverlaysDefaultToFullVisibleChrome -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-default-candidate-globalcanvas-11b.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-default-candidate-globalcanvas-13c.xcresult -quiet`
- Metal default-candidate boundary handle smoke coverage:
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
  runs the same candidate flags and now verifies the hard-unmount path where
  SwiftUI `DiamondHandleView` / `SubtitleBoundaryArrowHandleView` are not
  mounted for Metal + UIKit overlay. The test reads a diagnostics snapshot from
  `TimelineInputOverlayUIView`, sends a coordinate drag to the overlay, and
  verifies that visible diamond/arrow boundary drags are captured through
  `timeline_input_overlay_sample target_kind == "boundary_handle"` and
  `capture_decision == "capture"`. The patch also fixes two false-confidence
  traps found by the failing smoke: explicit boundary input targets now win over
  playhead tolerance in `TimelineInputRouter`, and
  `TimelineInputOverlayUIView.point(inside:)` no longer lets an out-of-bounds
  playhead hit in a lower overlay steal a touch meant for an upper boundary
  handle. The smoke accepts either concrete `diamond` or `arrow` kind when
  overlapping handle targets resolve differently by device size, but still
  verifies boundary edge, actual terminal commit-location source, keyboard
  preservation, and capture-lock samples that do not drift away from
  `boundary_handle`:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforePlayheadTolerance -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayPointInsideNormalizesBoundsOriginForBoundaryTargets -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-hardunmount-boundary-11-final.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-hardunmount-boundary-13b.xcresult -quiet`
  Real-device input proof was not run in this batch because
  `cd ios && Scripts/list_test_devices.sh` reported the connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`.
  Sequential Metal-only 60-second follow-up after hard-unmount:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-hardunmount-metal-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-hardunmount-metal-60s-13.xcresult -quiet`
  Latest hard-unmount Metal-only samples:
  11-inch `metal`: CPU p95 `54.3`, frame-drop p95 `0ms`, drop count `0`;
  13-inch `metal`: CPU p95 `70.7`, frame-drop p95 `20.55ms`, drop count `12`.
  The 13-inch result is a default-switch blocker and the next performance owner.
- Metal static-geometry vertex cache and no-ad metric harness coverage:
  `TimelineMetalSurfaceView` now caches static geometry vertices separately from
  playhead vertices, so playback-only playhead ticks do not rebuild/upload the
  dense static vertex batch every draw. The 60s metric harness now preserves an
  explicit `AISS_FORCE_LAUNCH_AD_MODE=0` override, disables system-volume bridge
  work, and keeps waveform viewport clocks from duplicating hitch diagnostics:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelMonetizationTests/launchInterstitialEnvironmentForStartPreservesExplicitDisableOverride -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-static-cache-noad-metal-60s-13.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-static-cache-noad-metal-60s-11.xcresult -quiet`
  Latest no-ad Metal-only samples:
  11-inch `metal`: CPU p95 `57.0`, frame-drop p95 `24.04ms`, drop count `3`;
  13-inch `metal`: CPU p95 `61.4`, frame-drop p95 `29.74ms`, drop count `8`.
  The 13-inch CPU p95 improves versus the hard-unmount regression (`70.7`), and
  launch ad events now resolve as `launch_interstitial_skipped`, but simulator
  frame-drop gates still block Metal default switch.
- Metal overlay-off input-target pruning coverage:
  `SubtitleFrameTrackView` skips overlay-only boundary input target creation when
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` is off, preserving visible handle chrome and
  fallback gestures while reducing overlay-off Metal playback packet work:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-no-overlay-targets-metal-60s-13.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-no-overlay-targets-metal-60s-11.xcresult -quiet`
  Latest no-ad Metal-only samples:
  11-inch `metal`: CPU p95 `53.4`, frame-drop p95 `0ms`, drop count `0`;
  13-inch `metal`: CPU p95 `56.5`, frame-drop p95 `72.39ms`, drop count `4`.
  A Metal pipeline prewarm experiment was rejected and reverted after it worsened
  the 13-inch metric to CPU p95 `57.1`, frame-drop p95 `50ms`, drop count `7`
  in `/tmp/taption-pipeline-prewarm-metal-60s-13.xcresult`.
- Metal default-candidate 60-second playback metric coverage:
  `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`
  now measures the combined candidate separately from the plain Metal lane:
  `metal`, UIKit input overlay, on-demand handles/chrome, render-only drag
  preview, no launch ad, no system-volume bridge, and hitch diagnostics enabled:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-default-candidate-metal-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-default-candidate-metal-60s-13.xcresult -quiet`
  Latest default-candidate samples:
  11-inch `metal`: CPU p95 `57.1`, frame-drop p95 `78.43ms`, drop count `1`;
  13-inch `metal`: CPU p95 `57.9`, frame-drop p95 `237.61ms`, drop count `4`.
  The candidate does not pass the Metal default-switch gate yet; keep Metal
  feature-flagged and continue with the next outlier/publish-cost patch.
- Active-subtitle indexed lookup coverage:
  `ContentViewModel` now keeps a displayed-subtitle
  `PlaybackSubtitleRangeIndex` in the timeline cache, resolves
  `activeSubtitleID` through that index, resolves `activeSubtitleText` through
  cached `displayedSubtitleIndexByID`, and reuses the already-resolved playback
  `activeEntry` during active-subtitle sync. This preserves the existing
  playback/selection policy while reducing per-frame lookup work:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlaybackSubtitleSyncTests -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-index-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-index-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples:
  11-inch `metal`: CPU p95 `51.9`, frame-drop p95 `71.07ms`, drop count `1`;
  13-inch `metal`: CPU p95 `56.1`, frame-drop p95 `124.02ms`, drop count `2`.
  This improves the prior default-candidate samples but still does not pass the
  Metal default-switch frame-drop gate.
- Phase8 frame-drop event detail metric coverage:
  `TaptionUITests` now writes top frame-drop event details into each
  `timeline_playback_60s_default_candidate` JSON as `frame_drop_events`, so the
  next patch can target a concrete frame instead of only aggregate p95/count:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-events-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-events-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples with event details:
  11-inch `metal`: CPU p95 `53.1`, frame-drop p95 `72.42ms`, drop count `1`,
  top event `anchor_frame=902`, `predicted_frame=902`, `missed_frames=4`;
  13-inch `metal`: CPU p95 `57.2`, frame-drop p95 `163.34ms`, drop count `1`,
  top event `anchor_frame=905`, `predicted_frame=905`, `missed_frames=10`.
  The 60s fixture SRT starts the next real caption at frame `900`, confirming
  that the remaining outlier is tied to active-subtitle entry rather than a
  generic all-frame Metal draw-loop cost.
  Rejected follow-up experiments: active subtitle overlay presentation passing
  worsened 13-inch to CPU p95 `61.7`, frame-drop p95 `232.86ms`, drop count
  `6`; automation logger directory caching worsened 13-inch to CPU p95 `66.0`,
  frame-drop p95 `230.42ms`, drop count `3`; shared timestamp formatter
  worsened 11-inch drop count to `4`; video subtitle overlay pre-mount worsened
  13-inch frame-drop p95 to `184.21ms`. All were reverted.
- Phase8 nearby-event frame-drop correlation coverage:
  `TaptionUITests` now includes nearby diagnostics in `frame_drop_events` as
  `nearby_events`, covering playback active-subtitle sync and playback
  performance samples around the drop window:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-nearby-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-nearby-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples with nearby event details:
  11-inch `metal`: CPU p95 `50.3`, frame-drop p95 `76.42ms`, drop count `5`,
  top drop frame `900`, nearby active-subtitle sync at frame `900` (`-76ms`)
  and playback performance sample at frame `907` (`+157ms`);
  13-inch `metal`: CPU p95 `59.8`, frame-drop p95 `215.06ms`, drop count `9`,
  top drop frame `900`, nearby playback performance sample at frame `905`
  (`-3ms`) and active-subtitle sync at frame `900` (`-221ms`).
  A deferred `playback_active_subtitle_synced` logging experiment was rejected
  and reverted after worsening the candidate profile: 11-inch CPU p95 `52.8`,
  frame-drop p95 `87.63ms`, drop count `1` in
  `/tmp/taption-deferred-active-log-default-candidate-60s-11.xcresult`;
  13-inch CPU p95 `75.5`, frame-drop p95 `148.79ms`, drop count `3` in
  `/tmp/taption-deferred-active-log-default-candidate-60s-13.xcresult`.
  Focused playback sync tests passed after revert:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -quiet`
- Subtitle overlay line-width measurement gate coverage:
  `StyledSubtitleTextView` skips line-width `GeometryReader` preference
  emitters and the preference observer on the default single-line /
  icon-alignment-off path, while preserving measurement for multiline and
  `.longestLine` speaker icon layout:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-linewidth-gate-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-linewidth-gate-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after the line-width gate:
  11-inch `metal`: CPU p95 `53.7`, frame-drop p95 `65.03ms`, drop count `2`;
  13-inch `metal`: CPU p95 `56.5`, frame-drop p95 `247.41ms`, drop count `7`.
  This removes unnecessary default subtitle-entry preference work, but frame
  `900` remains the top outlier and the patch is not a default-switch pass.
- Active-transition playback performance sampling deconflict coverage:
  `samplePlaybackPerformanceIfNeeded` skips interval resource sampling on the
  same tick as an active subtitle transition; sampling remains eligible on the
  next non-transition playback tick:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-sample-skip-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-sample-skip-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after sampling deconflict:
  11-inch `metal`: CPU p95 `56.0`, frame-drop p95 `77.47ms`, drop count `2`;
  13-inch `metal`: CPU p95 `60.0`, frame-drop p95 `219.63ms`, drop count `4`.
  The 13-inch drop count improves versus the line-width-gate run, but the top
  drop remains frame `900`; Metal default switch remains blocked.
- Active-subtitle presentation cache coverage:
  `ContentViewModel` resolves active subtitle id, text, and segment in one
  `ActiveSubtitlePresentation` snapshot from `TimelineCache`; `ContentView`
  reads it once per render pass, and `EditorCanvasView+Widgets` no longer scans
  `editorSubtitles` to build `VideoPlayerPanelView`'s active segment:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-presentation-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-presentation-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after active presentation caching:
  11-inch `metal`: CPU p95 `51.9`, frame-drop p95 `61.1ms`, drop count `2`;
  13-inch `metal`: CPU p95 `59.7`, frame-drop p95 `182.97ms`, drop count `2`.
  This improves the sample-skip run but remains above the Metal default-switch
  frame-drop gate. A follow-up `0.35s` active-transition sampling cooldown was
  rejected and reverted after worsening frame-drop smoothness: 11-inch CPU p95
  `50.2`, frame-drop p95 `71.67ms`, drop count `3` in
  `/tmp/taption-sample-cooldown-default-candidate-60s-11.xcresult`; 13-inch CPU
  p95 `57.2`, frame-drop p95 `190.48ms`, drop count `9` in
  `/tmp/taption-sample-cooldown-default-candidate-60s-13.xcresult`.
  Follow-up rejected experiments:
  applying a no-animation transaction to the video subtitle overlay regressed
  the 11-inch candidate and was reverted (`/tmp/taption-overlay-transaction-default-candidate-60s-11.xcresult`:
  CPU p95 `54.5`, frame-drop p95 `78.51ms`, drop count `3`;
  `/tmp/taption-overlay-transaction-default-candidate-60s-13.xcresult`:
  CPU p95 `57.7`, frame-drop p95 `121.37ms`, drop count `3`).
  Skipping normal-playback `editorMode = .normal(selectedID:)` was rejected by
  Jammini handoff
  `.agents/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md`
  due playback-to-edit, shortcut navigation, and stop-focus risks. A narrower
  no-animation transaction around that same state update was also reverted after
  worsening both candidates (`/tmp/taption-editor-mode-transaction-default-candidate-60s-11.xcresult`:
  CPU p95 `54.0`, frame-drop p95 `89.3ms`, drop count `2`;
  `/tmp/taption-editor-mode-transaction-default-candidate-60s-13.xcresult`:
  CPU p95 `60.0`, frame-drop p95 `201.57ms`, drop count `3`).
  A `StyledSubtitleTextView` local text metrics cache experiment was also
  rejected and reverted after worsening the candidate profile:
  `/tmp/taption-text-metrics-cache-default-candidate-60s-11.xcresult` produced
  CPU p95 `56.1`, frame-drop p95 `64.73ms`, drop count `2`;
  `/tmp/taption-text-metrics-cache-default-candidate-60s-13.xcresult` produced
  CPU p95 `58.3`, frame-drop p95 `255.63ms`, drop count `4`.
  An inactive outline/shadow effect-gate experiment in
  `StyledSubtitleTextView` was also rejected and reverted:
  `/tmp/taption-effect-gate-default-candidate-60s-11.xcresult` produced CPU p95
  `52.9`, frame-drop p95 `66.39ms`, drop count `3`;
  `/tmp/taption-effect-gate-default-candidate-60s-13-retry.xcresult` produced
  CPU p95 `58.5`, frame-drop p95 `193.35ms`, drop count `4`. The first
  13-inch run failed from a simulator UITest bundle-instantiation error and was
  rerun successfully.
- render-only preview commit-split coverage:
  delete row, delete selection, silence delete, undo, and redo now clear stale
  `subtitleDragPreviewSubtitles` before mutating or restoring source subtitles.
  Existing merge/overwrite paths already clear preview before source commit, and
  save/autosave document content is verified to ignore render-only preview rows:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -quiet`
- Metal surface fast-path and diagnostics gating coverage:
  `TimelineMetalSurfaceView` uses `framebufferOnly == true` and
  `presentsWithTransaction == false` for the screen-only drawable path.
  `TimelineRenderDiagnosticsView` is no longer mounted by default; UI tests that
  need `timeline_render_packet_sample` opt in with
  `AISS_TIMELINE_DIAGNOSTICS_LOGGING=1`. This is a path-prep proof, not a new
  p95 performance claim:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/timelineRenderDiagnosticsLoggingDefaultsToUnmountedPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -resultBundlePath /tmp/taption-metal-diagnostics-gated-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -resultBundlePath /tmp/taption-metal-diagnostics-gated-13.xcresult -quiet`
  Sequential Metal-only 60-second follow-up with diagnostics unmounted by
  default:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-fastpath-60s-11-seq.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-fastpath-60s-13-seq.xcresult -quiet`
  Latest Metal-only samples:
  11-inch `metal`: CPU p95 `54.1`, frame-drop p95 `16.67ms`, drop count `1`;
  13-inch `metal`: CPU p95 `55.3`, frame-drop p95 `17.73ms`, drop count `2`.
  This does not replace the full default-switch rebaseline because `swiftui` and
  `layer` were not rerun in the same sequence and real iPad proof is still
  unavailable.
- remaining `optimize.md` regression checklist items passed:
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/mediaOpenCommitsWaveformBeforeSlowVADCompletesAndKeepsProgressVisible -only-testing:TaptionTests/TaptionTemporaryWorkspaceTests -quiet`
- final regression checklist coverage:
  slow-VAD media open now proves waveform cache/peaks commit before VAD
  completion, VAD display progress advances while loading remains visible, and
  Files-visible storage prerequisites stay enforced through both unit tests and
  `validate_version.sh` plist checks.
- build `63` prep checks passed:
  `git diff --check`
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- 11-inch and 13-inch 60-second playback metric UITests passed for `swiftui`,
  `layer`, and `metal` backends:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-postharvester-rebaseline-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-postharvester-rebaseline-13.xcresult -quiet`
- latest metric samples:
  11-inch `swiftui`: CPU p95 `52.3`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  11-inch `layer`: CPU p95 `55.5`, frame-drop p95 `17.74ms`, drop count `6`,
  source `drop_events`;
  11-inch `metal`: CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  13-inch `swiftui`: CPU p95 `51.1`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  13-inch `layer`: CPU p95 `54.6`, frame-drop p95 `22.85ms`, drop count `6`,
  source `drop_events`;
  13-inch `metal`: CPU p95 `58.2`, frame-drop p95 `23.47ms`, drop count `26`,
  source `drop_events`.
- default Metal switch decision:
  keep `.metal` feature-flagged. The post-harvester rebaseline shows Metal is
  roughly tied with SwiftUI on 11-inch, but 13-inch Metal still regresses CPU and
  frame-drop p95 versus SwiftUI.
- frame-drop harvester audit coverage:
  playback metric UI tests now opt in to subtitle-track hitch diagnostics with
  `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and metric JSON records
  `frame_drop_p95_source`. Focused 11-inch SwiftUI rerun:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -resultBundlePath /tmp/taption-harvester-audit-swiftui-11.xcresult -quiet`
  Result: CPU p95 `53.0`, frame-drop p95 `11.06ms`, drop count `2`,
  source `drop_events`. Full post-harvester rebaseline now records source for
  all backends; future comparisons must treat `no_drop_events` as "no hitch
  event captured in this run", not as a visual proof.
- Metal draw-loop optimization focused proof passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
- Metal draw-loop optimization metric proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-drawloop-13b.xcresult -quiet`
  Result: 13-inch `metal` CPU p95 `59.3`, frame-drop p95 `19.9ms`, drop count
  `4`, source `drop_events`, RSS p95 `498335744`.
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-drawloop-11.xcresult -quiet`
  Result: 11-inch `metal` CPU p95 `55.1`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `553287680`.
  Interpretation: this patch improves 13-inch Metal frame-drop count versus the
  post-harvester baseline (`26` to `4`) but does not pass the CPU/default-switch
  gate. Synchronous draw, immediate-draw coalescing, and GPU vertex-normalization
  experiments were measured and rejected because they worsened CPU or frame-drop
  metrics.
- Metal visual ownership focused proof passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentPlayheadTailOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUIBoundaryHandleHitTargetsRemainFallbackUntilInputOverlayOwnsThem -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPacketTests/packetCarriesPlayheadTailAndHandlePrimitives -quiet`
- Metal visual ownership 11/13-inch UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-visualownership-tail-boundary-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-visualownership-boundary-13.xcresult -quiet`
- Metal visual ownership metric proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-visualownership-metal-13.xcresult -quiet`
  Result: 13-inch `metal` CPU p95 `59.7`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `492830720`.
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-visualownership-metal-11b.xcresult -quiet`
  Result: 11-inch `metal` CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `558809088`.
  Interpretation: segment-local SwiftUI playhead-tail overlays are now SwiftUI
  backend only, and hidden SwiftUI boundary handles are disabled when the UIKit
  input overlay owns layer/Metal boundary input. This improves visual ownership
  and false-confidence protection, but Metal default remains blocked by CPU and
  real iPad ProMotion gates.
- real-device availability check:
  `cd ios && Scripts/list_test_devices.sh`
  Result: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone
  `C44AF739-127D-572D-AD83-417C7E879045` were both `unavailable`, so real iPad
  ProMotion proof remains pending.
- zoomed playback invariant UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- invariant coverage:
  center-locked playhead viewport position, non-collapsed playhead tail bounds,
  advancing playhead content position, and moving shared timeline content offset
  during playback.
- TestFlight archive/export/upload passed for build `63`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-63.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-63/Taption.ipa`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`.

## Focused Proof For Post-Build-61 Optimize Preservation Gates

- status:
  packaged in TestFlight build `62`.
- VAD async cache race fixed:
  `WaveformAsyncSpeechRegionMemoizer` now checks cached speech regions and
  registers shared in-flight extraction in one actor call so concurrent VAD
  requests for the same media cannot run duplicate extractors between cache
  lookup and in-flight registration.
- focused VAD dedupe test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused version and VAD dedupe test passed for build `62`:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused optimize Phase 8 preservation bundle passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/dirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/timingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/autosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/deleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile -only-testing:TaptionTests/ContentViewModelTests/saveWithoutLoadedSRTCreatesManagedProjectFile -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsFreeAdGateBeforeExportSheet -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsAdGateWhenSaveAdOverrideForcesAd -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportUses20PercentProbabilityHitWithoutOverride -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter -only-testing:TaptionTests/ContentViewModelTests/unavailableSRTExportAdFallsBackToExporter -only-testing:TaptionTests/LocalAISSProjectStoreTests/savesManagedProjectInProjectDirectoryAndReloadsFinalTrack -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -quiet`
- focused recent/mixed project restore tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/importingAISSProjectRecordsRecentProjectAndReopensFromHome -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -quiet`
- focused normal/edit mode and cursor sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -only-testing:TaptionTests/TimelineRenderPacketTests/normalSelectedSegmentRemainsSameEditingAndPacketTarget -quiet`
- focused boundary/diamond/merge/overwrite/split regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests -only-testing:TaptionTests/TouchWidgetPopupRoutingTests -only-testing:TaptionTests/SubtitleSplitDraftStateTests -only-testing:TaptionTests/SubtitleTextSliceTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/SubtitleTimelineRowsSingleEdgeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentClampsToMinimumFrameSpan -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText -only-testing:TaptionTests/ContentViewModelTests/diamondBoundaryAdjustmentMovesAttachedNeighborEdges -only-testing:TaptionTests/ContentViewModelTests/boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt -only-testing:TaptionTests/ContentViewModelTests/liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite -quiet`
- focused launch ad regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateForcesFreeInReleaseAndInternalChannels -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateRespectsDisableOverride -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialForcesLaunchAdPathForReleasePaidState -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -only-testing:TaptionTests/ContentViewModelTests/requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/ContentViewModelTests/onAppearRestoresFromPersistedPaidStateThenLaunchInterstitialPlays -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -quiet`
- focused 11-inch normal/edit drag UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/TaptionUITests/testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext -quiet`
- `optimize.md` updated:
  Phase 8 project load/save/autosave, ad/save popup, VAD cache/project restore,
  normal/edit mode sync, normal/edit drag workflows, boundary/diamond behavior,
  merge/overwrite/split behavior, launch ad behavior, and matching regression
  checklist items are now checked with focused XCTest/UI smoke evidence.
  Playback center-lock/tail visual proof, large-file waveform/VAD progress, and
  Files-visible folder gates were closed in later build `63` optimize proof.
  Real iPad ProMotion proof remains a separate device-performance evidence item.
- TestFlight archive/export/upload passed for build `62`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-62.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-62/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-62.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `29abb853-ab0c-4e7f-856f-16961c985d07`

## Focused Proof For `01.00.15 (61)` Metal Drawable Guard

- release commit:
  `08ebf4f8 Prepare build 61 Metal drawable guard`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused version and Metal drawable guard tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-61.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-61/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-61.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `a3ef7d60-203d-4e73-bb90-979e6d81c8e0`
- non-gating observation:
  exploratory trackpad UI smoke exposed an existing `button.trackpad.show_ten_seconds`
  / time-label automation issue, so the new UI smoke was not added to this release
  gate. Metal drawable crash was eliminated before upload.

## Focused Proof For `01.00.15 (60)` Metal Timeline Validation

- release commit:
  `a6d1717d Advance Metal timeline validation`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- version smoke test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-version-tests-20260623.log`
- focused render-only drag preview, render packet, VAD silence fill, boundary
  primitive, and normal/edit sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-focused-tests-20260623.log`
- 11-inch and 13-inch backend diagnostic UI tests passed for `swiftui`,
  `layer`, and `metal`.
- 11-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.0, RSS p95 554418176, frame-drop p95 18.48 ms
  - `layer`: CPU p95 58.2, RSS p95 553844736, frame-drop p95 0.00 ms
  - `metal`: CPU p95 51.5, RSS p95 491372544, frame-drop p95 19.87 ms
- 13-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.4, RSS p95 477085696, frame-drop p95 20.03 ms
  - `layer`: CPU p95 63.0, RSS p95 443514880, frame-drop p95 31.00 ms
  - `metal`: CPU p95 50.6, RSS p95 499728384, frame-drop p95 26.68 ms
- Phase 8 conclusion:
  Metal lowers simulator CPU p95 on both iPad simulator sizes, but it does not
  satisfy the default-switch frame-drop criteria. Keep Metal feature-flagged
  until connected iPad ProMotion proof exists.
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-60.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-60/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-60.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `b9de9b4d-2468-45f0-aa69-f1743178e46a`

## Focused Proof For `01.00.15 (59)` Playback And Waveform Coalescing

- release commit:
  `fbb7d916 Advance playback waveform coalescing`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused playback sync, waveform memoization, render packet, and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncDoesNotCoalescePendingOverrideExpiration -only-testing:TaptionTests/ContentViewModelTests/playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel -only-testing:TaptionTests/WaveformLowResolutionCacheTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-focused-tests-20260623.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-59.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-59/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-59.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `fd644c1d-c84f-478d-a551-d90028421c77`

## Focused Proof For `01.00.15 (58)` Render-Only Drag Preview Decoupling

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render-only drag preview and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveFeedsTimelineRenderPacketPreviewState -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSelectionMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/mergeSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/ContentViewModelTests/overwriteSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TaptionTests -quiet`
- focused gesture manager regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-58.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-58/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-58.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `5d742d9a-e939-4412-9935-381b008d8834`

## Focused Proof For `01.00.15 (57)` Metal Timeline Preview Visibility

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render packet, gesture-manager, and version smoke tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/TaptionTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-57.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-57/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-57.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `0000a1d8-c6fc-4eb9-8753-6321db1d59b0`

## Focused Proof For Fullscreen Ad And P0/P1 Safety Hardening

- static diff check passed:
  `git diff --check`
- fullscreen ad dedupe focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests/fullScreenAdGateBlocksConcurrentAndCoolOffRequests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/fullscreen-ad-dedup-cooloff-tests-20260623.log`
- ad adapter / launch interstitial adjacent tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSRTExportAdRetriesWithSampleInterstitial -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSubtitleVideoExportAdRetriesWithSampleRewardedAd -quiet`
  log: `ios/Reports/Logs/ad-adapter-and-launch-ad-tests-20260623.log`
- Photos / AVAssetWriter / ad adapter focused safety tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PhotoLibraryVideoPlaybackPipelineTests -only-testing:TaptionTests/AVAssetWriterFeasibilityTests -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-focused-tests-20260623.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-safety-build-20260623.log`
- Latest connected iPad install / launch proof for this line succeeded on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

## Focused Proof For Project Delete And Autosave Recovery

- static diff check passed:
  `git diff --check`
- focused project/autosave/monetization/string tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/RecentProjectStoreTests -only-testing:TaptionTests/ContentViewModelTests/testProjectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/testDeleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/testDirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/testTimingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/testAutosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/testLaunchSkipsAutosaveRecoveryPromptWhenBackupHasNoSubtitles -only-testing:TaptionTests/ContentViewModelTests/testRequestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/MonetizationStateTests -only-testing:TaptionTests/AppUIStringsTests -quiet`
- focused playback/render performance tests in the same worktree passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackBlockCacheTests -only-testing:TaptionTests/SubtitleGlobalCanvasSnapshotTests -only-testing:TaptionTests/PlaybackRefreshClockTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackSubtitleSyncTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Jammini review adopted:
  `.agents/sentinel/handoffs/review_project_browser_delete_autosave_recovery_20260622.md`
  and
  `.agents/sentinel/handoffs/review_autosave_recovery_project_delete_qa_20260622.md`
- project deletion is limited to managed `.aissproj` files directly under
  `Documents/project`; normal-mode timing edits and edit-mode text edits share
  the same `refreshSubtitleUnsavedChanges()` autosave scheduler.

## Focused Proof For Playback Render Publish Trim

- static diff check passed:
  `git diff --check`
- focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-focused-tests-20260622.log`
- 13-inch focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-13inch-focused-tests-20260622.log`
- viewport playback-center and scrub coalescer tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineViewportStateTests -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-viewport-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed. Playback display-link
  interpolation remains active, while playing time-only `videoState` ticks no
  longer republish the whole ViewModel state.

## Focused Proof For VAD Waveform Speech-Region Evidence

- static diff check passed:
  `git diff --check`
- focused VAD/waveform speech-region tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/AudioSpeechRegionExtractorTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderPublishesDetectedRangesAndProgress -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderClearsRangesWhenDisabled -only-testing:TaptionTests/ContentViewModelTests/playheadScrubSnapsToVADSpeechRanges -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-focused-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed in this evidence packaging patch.

## Focused Proof For `01.00.15 (52)` Release Prep

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-11inch-volume-keyboard-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-13inch-volume-keyboard-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-52.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-52/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-52.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `d5aca64c-55a9-4bc4-960b-15a507289f4a`
- Jammini review handoffs for video overlay deactivation, volume delayed
  cleanup, and volume window gesture removal were reviewed before this prep.

## Focused Proof For Project Browser / Touch Responsiveness

- static diff check passed:
  `git diff --check`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-13inch-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/project-browser-touch-generic-build-20260622.log`

## Focused Proof For Agent Harness Wiring

- source boundary: LazyCodex-style workflow was adapted as local Taption
  documentation and script wiring only; no external harness was installed and no
  external prompt/script code was copied.
- harness wiring check passed:
  `cd ios && Scripts/check_agent_harness.sh`
  output: `Agent harness wiring OK`
- static diff check passed:
  `git diff --check`
- Jammini architecture review arrived at
  `.agents/sentinel/handoffs/review_project_browser_latency_agent_harness_20260622.md`.
  Adopted: tiered evidence gates and clean-room local workflow. Deferred:
  always-on Xcode pre-build hooks and fixture expansion because they change
  developer workflow beyond this docs/script harness batch.

## Focused Proof For This Structural Refactor Step

- static diff check passed:
  `git diff --check`
- long-file audit passed:
  `find ios/Taption ios/TaptionTests -type f \( -name '*.swift' -o -name '*.m' -o -name '*.h' -o -name '*.c' \) -print0 | xargs -0 wc -l | awk '$2 != "total" && $1 > 2000 {print}'`
  produced no over-limit files.
- focused split tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -only-testing:TaptionTests/SubtitleTimelineRowsTests/singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand -quiet`
- focused mode/folder tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
- 11-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-11inch-tests-20260622.log`
- 13-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-13inch-tests-20260622.log`
- Jammini-requested version check passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.14`
- 11-inch `SubtitleTimelineRowsTests` full suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
  log: `ios/Reports/Logs/refactor-completion-11inch-timeline-rows-full-20260622.log`
- 13-inch structural suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/completingSRTExportAdGateClearsPendingSaveAdRequirement -quiet`
  log: `ios/Reports/Logs/refactor-completion-13inch-structural-tests-20260622.log`
- Full `ContentViewModelTests` owner suite was attempted on 11-inch and failed in
  a broad mixed batch; the failing import/recent-project group and monetization
  group passed when run directly:
  - failed broad log: `ios/Reports/Logs/refactor-completion-11inch-owner-tests-serial-20260622.log`
  - direct pass logs: `ios/Reports/Logs/refactor-completion-import-failing-group-20260622.log`, `ios/Reports/Logs/refactor-completion-monetization-failing-group-20260622.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log`

## Behavior Coverage

- `Project` now opens an in-app project browser backed by the managed
  `Documents/project` folder; external `.aissproj` file import remains available
  as a secondary `Import Project File` action inside that browser.
- Trackpad touch point visual binding updates are coalesced on the main run loop
  while gesture callbacks remain immediate, reducing SwiftUI redraw pressure
  during fast finger movement without changing gesture policy.
- UI/UX and feature behavior were intentionally left unchanged.
- `ContentViewModelTests+Edit.swift` was split into `ContentViewModelTests+Boundary.swift` for boundary/split/playhead cases.
- `SubtitleTimelineRowsTests.swift` was split into `SubtitleTimelineRowsSingleEdgeTests.swift` for single-edge/boundary move cases.
- Low-risk mode/orientation app source files were physically moved into:
  - `UI/Release/Landscape/EditMode`
  - `UI/Release/EditMode`
  - `UI/Release/NormalMode`
  - `UI/Release/Mode`
  - `UX/Common/Orientation/{Landscape,Portrait}`
  - `UX/Common/Mode`
- `EditorMode.swift` now lives under `UI/Release/Mode`.
- Existing normal playback/scrub timeline navigation functions now live under
  `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift` with
  unchanged function names, call sites, and bodies.

## Device / Runtime Notes

- The 2,000-line limit is now satisfied for source/test code under `ios/Taption` and `ios/TaptionTests`.
- Orientation/mode physical folder separation now has explicit `Landscape`,
  `Portrait`, `EditMode`, `NormalMode`, and shared `Mode` owners for the low-risk
  files moved in this batch.
- Jammini structure audit arrived at
  `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md` with
  `ACCEPT (with caution on PBXProj Membership)`.
- Xcode file-move membership risk was checked through `PBXFileSystemSynchronizedRootGroup`
  project structure plus simulator test execution and generic iOS build proof.
- Any future physical source move should be followed by Xcode target membership proof plus focused compile/tests.

## 2026-06-23 Optimize Continuation Proof

- Start-state checks passed:
  `git status --short --branch`; `ios/Scripts/jammini_watchdog.sh --status`.
- Jammini review packet received:
  `.agents/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md`.
- Focused active-subtitle/playback tests passed after reverting rejected experiments:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -quiet`.
- Rejected experiment, playhead subtitle width-measurement bypass while playing:
  11-inch `/tmp/taption-playhead-measure-default-candidate-60s-11-174427.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T084539Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.5`, frame-drop p95 `76.55ms`, drop count `1`; 13-inch
  `/tmp/taption-playhead-measure-default-candidate-60s-13-174605.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T084742Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `57.3`, frame-drop p95 `255.91ms`, drop count `4`.
- Rejected experiment, extra `ActiveSubtitlePresentation` getter cache:
  11-inch `/tmp/taption-active-presentation-cache-default-candidate-60s-11-175008.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T085119Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `57.2`, frame-drop p95 `88.58ms`, drop count `2`; 13-inch
  `/tmp/taption-active-presentation-cache-default-candidate-60s-13-175143.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T085315Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `62.0`, frame-drop p95 `735.95ms`, drop count `2`.
- Both rejected experiments were removed from code. The accepted active-subtitle
  presentation snapshot path remains; Metal default switch remains blocked by
  frame `900` active-subtitle-entry hitch evidence and missing real iPad
  ProMotion proof.
- Rejected experiment, `PlaybackResourceSampler` CPU percent via
  `TASK_ABSOLUTETIME_INFO` delta instead of `task_threads` enumeration:
  focused sampler/monitor tests passed before and after revert, but 11-inch
  default-candidate metrics regressed. 11-inch first run
  `/tmp/taption-cpu-delta-default-candidate-60s-11-180238.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090350Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `59.0`, frame-drop p95 `166.5ms`, drop count `3`; 11-inch rerun
  `/tmp/taption-cpu-delta-default-candidate-60s-11-rerun-180633.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090749Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.0`, frame-drop p95 `81.68ms`, drop count `2`; 13-inch
  `/tmp/taption-cpu-delta-default-candidate-60s-13-180415.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090549Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `59.0`, frame-drop p95 `170.15ms`, drop count `1`.
  The sampler patch was removed because the 11-inch frame-drop regression
  outweighed the 13-inch improvement.
- Accepted diagnostic narrowing patch:
  `playback_active_subtitle_synced` now emits `sync_elapsed_ms`,
  `timeline_state_elapsed_ms`, `selection_changed`, and `used_indexed_entry`
  only when `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`; `TaptionUITests`
  preserves those fields in `frame_drop_events.nearby_events`. Focused tests
  passed:
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`.
  11-inch diagnostic metric:
  `/tmp/taption-active-sync-diagnostics-default-candidate-60s-11-181343.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T091455Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.0`, frame-drop p95 `71.36ms`, drop count `6`; top-drop nearby
  active sync reported `sync_elapsed_ms 0.03`, `timeline_state_elapsed_ms 0.01`,
  `selection_changed true`, `used_indexed_entry true`. 13-inch diagnostic
  metric:
  `/tmp/taption-active-sync-diagnostics-default-candidate-60s-13-181533.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T091705Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `56.2`, frame-drop p95 `179.62ms`, drop count `4`; top-drop nearby
  active sync reported the same `0.03ms` sync cost and `0.01ms` timeline-state
  cost. Conclusion: active subtitle lookup/sync is not the frame `900`
  bottleneck; the next owner is selection-change publish/layout fanout.
- Flagged candidate patch:
  `AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION=1` keeps subtitle
  editor selection follow active but disables animated editor-panel scroll while
  playing. The flag defaults off, preserving production UI/UX until explicitly
  promoted. Focused tests passed:
  `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
  `SubtitleEditorScrollFollowPolicyTests/playbackSelectionFollowDisablesAnimationWithoutDisablingFollow`,
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`.
  Candidate metrics: 11-inch first run
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-182223.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092335Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.9`, frame-drop p95 `48.72ms`, drop count `4`; 11-inch rerun
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-rerun-182626.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092743Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `53.2`, frame-drop p95 `65.94ms`, drop count `3`; 13-inch
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-13-182405.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092537Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `56.4`, frame-drop p95 `157.79ms`, drop count `2`. This improves
  the current diagnostic candidate p95 on both simulator sizes, but Metal
  default switch remains blocked.
- Rejected subtitle line-width measurement suppression experiment:
  a default-candidate-only flag skipped playback-time `StyledSubtitleTextView`
  line-width measurement while the video overlay was playing. Focused tests
  passed before metric collection, but the 11-inch candidate regressed, so the
  code was reverted. Metrics before revert: 11-inch
  `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-11.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T093928Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `76.39ms`, drop count `4`; 13-inch
  `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-13.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T094134Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `54.2`, frame-drop p95 `151.53ms`, drop count `1`. Revert proof:
  `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
  `SpeakerDecoratedTextLayoutTests/lineWidthMeasurementOnlyRunsWhenLongestLineFrameIsNeeded`,
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`
  passed on 11-inch `iPad Air 11-inch (M4)`.
- Rejected `SegmentTimelineBlockView` Equatable isolation proposal:
  Jammini handoff
  `.agents/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md`
  flagged text-focus/draft commit, geometry update, environment style, and
  gap/accessibility refresh risks. Dex accepted the rejection and did not apply
  the candidate.
- Accepted active-subtitle sync diagnostics split:
  `playback_active_subtitle_synced` automation logging now runs only with
  `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and the Metal default-candidate
  60-second metric lane uses `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=0`.
  Focused tests passed:
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`,
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsAutomationLogWhenHitchDiagnosticsDisabled`,
  `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`,
  and
  `TimelineRenderPerformanceTuningTests/timelinePlaybackHitchDiagnosticsDefaultsToMetricOptInPath`.
  11-inch metric:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-11.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T094945Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`. 13-inch metric:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-13.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T095148Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `61.3`, frame-drop p95 `0ms`, drop count `0`; 13-inch rerun:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-13-rerun.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T095419Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`.
- Backend comparison proof:
  sequential 60-second playback metrics were run for SwiftUI, layer, and Metal
  backends with playback hitch diagnostics off. 11-inch results: SwiftUI
  `/tmp/taption-backend-compare-60s-11-swiftui.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T095757Z-iPad Air 11-inch (M4)-swiftui-timeline_playback_60s.json`,
  CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`; layer
  `/tmp/taption-backend-compare-60s-11-layer.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T095940Z-iPad Air 11-inch (M4)-layer-timeline_playback_60s.json`,
  CPU p95 `54.5`, frame-drop p95 `0ms`, drop count `0`; Metal
  `/tmp/taption-backend-compare-60s-11-metal.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100115Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`,
  CPU p95 `54.7`, frame-drop p95 `0ms`, drop count `0`. 13-inch results:
  SwiftUI `/tmp/taption-backend-compare-60s-13-swiftui.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100318Z-iPad Pro 13-inch (M5)-swiftui-timeline_playback_60s.json`,
  CPU p95 `62.4`, frame-drop p95 `0ms`, drop count `0`; layer
  `/tmp/taption-backend-compare-60s-13-layer.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100507Z-iPad Pro 13-inch (M5)-layer-timeline_playback_60s.json`,
  CPU p95 `56.8`, frame-drop p95 `0ms`, drop count `0`; Metal rerun
  `/tmp/taption-backend-compare-60s-13-metal-rerun.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100739Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`,
  CPU p95 `58.1`, frame-drop p95 `0ms`, drop count `0`. The first 13-inch
  Metal attempt failed from a simulator UITest bundle-instantiation error and
  was rerun successfully. Simulator frame-drop comparison passes; Metal default
  switch still requires real iPad, touch/drag, visual parity, and full gate
  proof.
- Metal default-candidate touch/drag simulator smoke proof:
  `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke` passed
  on 11-inch `/tmp/taption-touch-proof-globalcanvas-11.xcresult` and 13-inch
  `/tmp/taption-touch-proof-globalcanvas-13.xcresult`.
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
  passed on 11-inch `/tmp/taption-touch-proof-boundary-11-edgeflex.xcresult`
  and 13-inch `/tmp/taption-touch-proof-boundary-13-edgeflex.xcresult`. The
  first 13-inch boundary attempt
  `/tmp/taption-touch-proof-boundary-13.xcresult` failed because the UITest
  asserted identical terminal `target_edge` after an overlapped diamond/end and
  arrow/start handle was re-evaluated during movement. The test now proves the
  intended product invariant instead: overlay-owned `boundary_handle` capture,
  concrete `start`/`end` edge reporting, moved overlay diagnostics, keyboard
  preservation, and actual commit-location routing. This is simulator smoke
  proof only. `ios/Scripts/list_test_devices.sh` reported the connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`, so real iPad
  ProMotion, Apple Pencil first-contact p95, and human proximity-jitter proof
  remain pending.
- Metal default-candidate 20-repetition global-canvas scrub proof:
  `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasRepeatedScrubTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-globalcanvas-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-globalcanvas-20-13.xcresult`. The test runs
  twenty alternating global-canvas scrubs and verifies keyboard retention,
  routed timeline-navigation context, no keyboard-drop diagnostics, at least
  twenty ended `global_canvas` overlay samples, Metal backend route, actual
  commit-location routing, and touch-began preview-latency diagnostic emission.
  This is `[Simulator 20-rep Stress: PASS]` for global canvas only. It does not
  replace real iPad 120Hz playback/drag proof, Apple Pencil first-contact p95,
  human jitter/proximity proof, or Instruments Metal/MTKView leak proof.
  Boundary-handle repetition is covered by the dedicated proof below.
- Metal default-candidate 20-repetition waveform scrub proof:
  `TaptionUITests/testWaveformPanelMetalRepeatedScrubTwentySmoke` passed on
  11-inch `/tmp/taption-repeated-waveform-scrub-20-11.xcresult` and 13-inch
  `/tmp/taption-repeated-waveform-scrub-20-13.xcresult`. This proof is separate
  from global-canvas scrub: waveform/ruler scrub is owned by
  `TimelineViewportScrubTouchOverlay` inside `WaveformPanelView` and completes
  through `ContentViewModel.scrubWaveform`, which logs
  `timeline_waveform_scrubbed`; it does not use the UIKit timeline input
  overlay sample path. The test verifies the full waveform panel target, Metal
  default-candidate render sample, visible keyboard retention, routed
  timeline-navigation context, no unsafe keyboard finalize/drop diagnostics, at
  least twenty completed `timeline_waveform_scrubbed` logs, and movement across
  multiple target frames. `WaveformPanelView` now exposes the non-visible full
  panel accessibility/test target `panel.waveform`, avoiding the previous 1pt
  sentinel target. The first 11-inch attempt over-asserted global-canvas
  scrub-transfer suppression diagnostics; that assertion was removed because
  waveform scrub can complete without that global-canvas-specific selected
  subtitle transfer event. This remains simulator proof only and does not
  replace real iPad 120Hz/Apple Pencil micro-jitter proof, waveform cache
  hit-rate bounds, VAD primitive mount verification, or Instruments
  texture/allocation leak proof.
- Boundary-handle keyboard-hide preservation proof:
  overlay-owned boundary handles now invoke the existing boundary-drag keyboard
  preservation owner at touch-began time, before the policy waits for the first
  moved sample to begin the real drag session. This preserves tap-vs-drag and
  model commit behavior while aligning the UIKit overlay path with the legacy
  SwiftUI boundary-handle keyboard retention timing. Focused tests passed:
  `SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation`
  and
  `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`
  on 11-inch. The boundary smoke that exposed the keyboard-hide instability now
  passes on both simulator sizes: 13-inch
  `/tmp/taption-boundary-keyboard-preserve-13.xcresult`, 11-inch
  `/tmp/taption-boundary-keyboard-preserve-11.xcresult`. Jammini handoff
  `.agents/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md`
  recommended broader state promotion/lifecycle hardening; that is deferred
  unless real iPad logs show this same hide/recreate pattern again.
- Metal default-candidate 20-repetition boundary-handle drag proof:
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-boundary-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-boundary-20-13.xcresult`. The test runs twenty
  alternating boundary-handle drags through the Metal input overlay and verifies
  visible keyboard retention, routed timeline-navigation context, no unsafe
  keyboard finalize/drop diagnostics, at least twenty terminal
  `boundary_handle` overlay samples, moved overlay diagnostics, Metal backend
  route, concrete `diamond`/`arrow` and `start`/`end` target reporting, actual
  commit-location routing, and touch-began preview-latency diagnostics. The
  13-inch simulator can emit boundary-preserved keyboard-hide notifications
  during this stress path, so the repeated proof uses a drop-safe diagnostic
  gate; the stricter zero-hide notification gate remains covered by the single
  boundary-handle preservation smoke above. This remains simulator proof only
  and does not replace real iPad 120Hz/Apple Pencil micro-jitter proof or
  Instruments leak/allocation proof.
- Metal default-candidate 20-repetition diamond-handle drag proof:
  `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-diamond-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-diamond-20-13.xcresult`. The test runs twenty
  alternating paired-boundary diamond drags through the Metal input overlay and
  verifies visible keyboard retention, routed timeline-navigation context, no
  unsafe keyboard finalize/drop diagnostics, at least twenty terminal
  `diamond` boundary overlay samples, Metal backend route, concrete
  `start`/`end` target reporting, actual commit-location routing, and
  touch-began preview-latency diagnostics. The first 13-inch attempt exposed
  an overlapped boundary target priority issue: the representative diamond was
  visible, but the router captured the overlapping arrow target. The router now
  resolves overlapping boundary targets by nearest center, uses diamond as the
  deterministic equal-distance tie-breaker, and preserves draw-order fallback
  when kind and distance are equivalent. Focused unit proof
  `TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance`
  passed on 11-inch, and the existing repeated boundary-handle smoke spot-check
  passed on 13-inch at
  `/tmp/taption-repeated-boundary-20-13-after-diamond.xcresult`. This remains
  simulator proof only and does not replace real iPad 120Hz/Apple Pencil
  micro-jitter proof, model-delta persistence proof, or Instruments
  leak/allocation proof.
- Metal default-candidate 20-repetition whole-segment move proof via moving
  arrow:
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-segment-move-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-segment-move-20-13.xcresult`. This proof uses
  the current product owner for whole-segment movement: body drag remains
  reserved for edit-mode surface pan, while segment movement is entered by long
  pressing an `arrow` boundary target whose `allowsMovingMode` flag is true,
  activating `.singleEdgeMove`. The smoke verifies the moving-arrow diagnostic
  snapshot, at least twenty long-press move-mode activations, at least twenty
  `singleEdgeMove` boundary session starts, at least twenty terminal
  `singleEdgeMove` overlay samples, visible keyboard retention, routed
  timeline-navigation context, no unsafe keyboard finalize/drop diagnostics,
  Metal backend route, concrete `start`/`end` target reporting, actual
  commit-location routing, and touch-began preview-latency diagnostics.
  `TimelineInputOverlayView` now emits a diagnostics-only
  `boundary_snapshot_role = moving_arrow` target snapshot so the test can hit
  the moving-mode owner without changing visible UI or routing behavior. The
  first 11-inch attempt showed XCUITest can compress this long-press path into
  terminal `cancelled` samples with actual commit locations and no intermediate
  `moved` phase, so the final proof intentionally does not assert a `moved`
  overlay phase for this simulator path. This remains simulator proof only and
  does not replace real iPad 120Hz/Apple Pencil micro-jitter proof, model
  reorder/undo persistence proof, overwrite-popup proof, or Instruments
  leak/allocation proof.
- Metal default-candidate 20-repetition zoom in/out many-segments proof:
  `TaptionUITests/testTimelineMetalZoomInOutManySegmentsRepeatedSmoke` passed
  on 11-inch `/tmp/taption-zoom-in-out-many-segments-11.xcresult` and 13-inch
  `/tmp/taption-zoom-in-out-many-segments-13.xcresult`. The test runs twenty
  zoom button inputs over a long subtitle fixture with up to 120 preloaded
  segments and verifies visible keyboard retention, routed timeline-navigation
  context, no unsafe keyboard finalize/drop diagnostics, at least twenty
  `trackpad_zoom_tool_used` logs, both `zoom_in` and `zoom_out` coverage,
  movement through multiple zoom scales without asserting exact CGFloat values,
  scaled timeline geometry outside fit-to-view, continued Metal render packet
  samples after zoom, and a many-segment visible window via
  `visible_segment_count`. This remains simulator button-input proof only and
  does not replace real iPad 120Hz pinch/Apple Pencil jitter proof, human
  gesture asymmetry proof, or Instruments Metal allocation leak proof.
- Metal default-candidate normal-mode repeated waveform plus zoom proof:
  `TaptionUITests/testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke`
  passed on 11-inch `/tmp/taption-normal-mode-waveform-zoom-11.xcresult` and
  13-inch `/tmp/taption-normal-mode-waveform-zoom-13.xcresult`. The test runs
  without forced timeline inline edit or forced keyboard navigation overlay,
  then performs twenty waveform scrubs and twenty zoom button inputs over the
  long subtitle fixture with up to 120 preloaded segments. It verifies the
  normal-mode keyboard stays hidden, Metal default-candidate render sample, no
  unsafe keyboard finalize/drop diagnostics, at least twenty
  `timeline_waveform_scrubbed` logs, waveform movement across multiple target
  frames, at least twenty `trackpad_zoom_tool_used` logs, both `zoom_in` and
  `zoom_out` coverage, movement through multiple zoom scales without asserting
  exact CGFloat values, continued Metal render packet samples after the
  composite input sequence, and a many-segment visible window through
  `visible_segment_count`. This remains simulator proof only and does not
  replace real iPad 120Hz waveform/zoom/Pencil jitter proof or Instruments
  Metal/VAD allocation leak proof.
- Metal default-candidate background/foreground resume proof:
  `TaptionUITests/testTimelineMetalBackgroundForegroundResumeKeepsRenderAndInputAlive`
  passed on 11-inch `/tmp/taption-metal-background-foreground-11.xcresult` and
  13-inch `/tmp/taption-metal-background-foreground-13-rerun.xcresult`. The
  test starts playback, backgrounds the app twice, activates it again, and then
  verifies the same diagnostics stream continues without a fresh `app_launched`
  event. It also verifies background playback pauses through
  `video_playback_paused_for_energy_saving`, normal-mode keyboard stays hidden,
  no unsafe keyboard finalize/drop diagnostics are emitted, and post-resume
  waveform scrub, zoom input, and Metal render packet samples are all emitted.
  The first 13-inch attempt at
  `/tmp/taption-metal-background-foreground-13.xcresult` failed while writing
  `simctl_diagnostics/.../system.logarchive` and left a corrupted xcresult with
  no `Info.plist`; the explicit-UDID rerun passed. This remains simulator
  lifecycle proof only and does not replace real iPad long-background
  GPU-driver behavior, 120Hz foreground hitch proof, or Instruments Metal
  allocation/leak proof.
- Connected iPad install proof for the current optimize lane:
  `Scripts/list_test_devices.sh` reported iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as available/paired.
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/install_connected_device.sh` built and installed Taption
  `01.00.15 (63)`. Install proof is in
  `ios/Reports/Logs/device-build.log` and
  `ios/Reports/Logs/device-install.log`. Launch proof is blocked:
  `ios/Reports/Logs/device-launch.log` reports the physical iPad was locked
  and denied launch with `Unable to launch com.taption.app because the device
  was not, or could not be, unlocked.` Device container collection wrote
  `ios/Reports/Automation/20260623-211935-ipad-metal-optimize-locked-install-*`,
  but those copied app/input logs are stale previous-run logs from
  `2026-06-23 01:28 KST` and show `render_backend="swiftui"`. Treat this as
  install/container visibility proof only, not as current Metal, 120Hz,
  ProMotion, Apple Pencil, or playback smoothness proof.

## Historical Pointers

- Detailed `01.00.15` release note: `docs/releases/RELEASE_v01.00.15.md`
- Previous `01.00.14` TestFlight upload proof remains in
  `docs/releases/RELEASE_v01.00.14.md` and prior git history.
- Previous edit-mode stabilization reference: `01.00.13 (48)`, archived in
  `docs/releases/RELEASE_v01.00.13.md` and git history.
