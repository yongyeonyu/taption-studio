DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T030248Z-cpd
TIMESTAMP=2026-07-06T03:07:48Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T030248Z-cpd.json

Both targets verified in source: `SubtitleFrameTrackView.swift:1106` (`staticTextSourceResolution`) and `:1111` (`textLayoutPass`) run unconditionally in the render closure, in sequence, with `textLayoutPass` consuming the resolution's output. This confirms the second agent's map. I have everything needed. No files were modified — advisory only.

DEX_REVIEW_READY
역할: 크피디 (KPD)
범위: post-C154 simulator-feasible NLE/app-launch/subtitle-generation performance next slice — advisory review, no file changes

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md, docs/quality_validation/VALIDATION.md
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift (C154 owner; verified lines 1095–1134, 184–252 region, 649/704)
- ios/Taption/UX/Release/{TimelineRulerRenderDataCache, WaveformSpeechOverlayMergeCache, WaveformColumnRenderCache}.swift, ios/Taption/UI/Release/{SegmentTimelineChromeStyleResolver, WaveformPanelView}.swift
- ios/TaptionTests/UX/{SubtitleFrameTrackBlockCollectionCacheTests, WaveformColumnRenderCacheTests, TimelineViewportLayoutTests, TimelineRenderSurfaceStaticCacheTests, NLEClipStripTimelineLayoutTests}.swift
- ios/Scripts/analyze_nle_perceived_delay.py (+ test suite name)
- git history C149–C154 via delegate (HEAD = bd372a423 "Memoize subtitle track block collection")

결론:
- **Recommend exactly one next slice: `C155` — memoize the two remaining per-tick pure transforms in `SubtitleFrameTrackView.body`'s render closure: `staticTextSourceResolution(for:sourceWindow:criticalSegmentIDs:)` (SubtitleFrameTrackView.swift:1106) and the `textLayoutPass(for:)` it feeds (SubtitleFrameTrackView.swift:1111), as one signature-keyed cache following the exact C154 `resolve(build:)` + hit/rebuild-counter shape.**
- This continues the **NLE-responsiveness** direction, which is the only one of the three requested directions with a strong simulator/source/build proof path and low false-confidence risk given the device is unavailable.
- Candidate comparison (device-unavailable constraint applied):
  - **A. NLE responsiveness (C155 memoization) — SELECTED.** These two transforms currently run unconditionally on every publish tick, sitting in the gap between the already-cached C154 block-collection / visible-layout caches and the already-cached static-text raster/surface caches. Both are pure functions of their inputs; correctness AND recompute-avoidance are provable on the iPad simulator/host with a `rebuildCount`/`hitCount` unit test (the WaveformColumnRenderCache / C154 pattern directly asserts `rebuildCount == 1` for an identical signature). No device, no GPU timing, no model needed.
  - **B. App launch speed — REJECTED.** Simulator cold-start does not represent device disk I/O, ANE/model hydration, or dyld cost; any launch-metric claim carries high false-confidence risk, and the prior post-C153 handoff already rejected launch for this series. Excluded per "no connected-device proof."
  - **C. Subtitle generation speed — REJECTED.** Real Whisper throughput is ANE/CPU inference the simulator cannot reproduce; timing is unrepresentative and the recognition path is release-sensitive (Medium lifecycle still blocking). Would require device proof — excluded.

findings:
- **Owner files (single-file slice + one new test):**
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift` — add a `@StateObject` cache owner (mirror `SubtitleFrameTrackBlockCollectionCache` at lines 184–252 / instantiated ~649; invoke at 1106–1111). Cache both transforms together because `textLayoutPass` consumes `c125StaticTextSourceResolution.blockLayouts`; caching #1 alone still forces #2 to recompute each tick.
  - `ios/TaptionTests/UX/SubtitleFrameTrackTextLayoutPassCacheTests.swift` — NEW, mirror `SubtitleFrameTrackBlockCollectionCacheTests.swift`.
- **Invalidation signature (must be complete — under-keying is the one dangerous failure mode):** resolved visible block layouts' `(id, segment.text, isGap, visualX/startX, visualWidth)` + `c125StaticTextSourceWindow.(minX,maxX)` + `criticalSegmentIDs` (sorted-array, order-independent) + `context.editingSubtitleID` + editor font/scale from `editorInterfaceSettings` + the aggressive-text-simplification threshold. **Must NOT include** playhead position or any playback-tick-only field — excluding those is precisely what keeps the signature stable during playback (the source of the win).
- **Cache/multicore/resource considerations:**
  - Reuse the series' two load-bearing disciplines where applicable: fps → `Int64` milliframe quantization, and dictionary→UUID-sorted-array flattening for any set/dict input so iteration order never causes false misses.
  - Keep it MainActor-isolated exactly like the existing body caches; do **not** introduce concurrency/threads — this is a single-owner memo, not a parallel workload. The per-segment `displayLineCache` already exists; key the new pass-level cache *above* it, do not double-cache.
  - Bounded memory: retain one signature + one payload (like C154); no unbounded growth. Retention during playback must not pin stale layout after an edit — the signature above guarantees invalidation on text/geometry/selection/font change.
  - Preserve the source-space vs timeline-space invariant (ACTION_ITEMS remaining action #8): this is a read-only render transform, writes nothing back to source-space caches — safe.
- **Focused tests / build commands (all simulator/host, no device):**
  - New unit test asserting: first call `cacheHit==false`, identical second call `cacheHit==true` & `rebuildCount==1`; then rebuild on each of — text change, source-window shift, critical-ID change, editing-ID change, font/scale change.
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackTextLayoutPassCacheTests -quiet`
  - `cd ios && xcodebuild build -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet` + generic iOS build (`-destination 'generic/platform=iOS'`)
  - `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` (host analyzer stays green; no new fixture field required — do not add one)
  - `git diff --check`
- **Exact docs updates:**
  - `docs/planning_queue/ACTION_ITEMS.md` → item `touch-latency-procreate-class-input-pipeline`: append "C155 static-text-source resolution + text-layout-pass memoization" to the landed-slice lists in evidence #4 and remaining-action #6; keep the item OPEN (physical two-finger UITouch proof still missing).
  - `docs/planning_queue/complete_action_item.md` → add C155 completion row with proof (unit-test `rebuildCount==1` + builds).
  - `docs/quality_validation/test_result.md` → add latest validation snapshot row (C155 focused test + build).
  - `docs/workflow_operations/HANDOFF.md` → continuity line only if a new session needs it.
  - AGENTS.md snapshot narrative (the "latest simulator-feasible NLE" line, ~line 132 region of ACTION_ITEMS mirror): optional light append of C155; no version bump implied, so not required this slice.

defer:
- Absolute device frame-time / p95 magnitude proof — requires connected iPad; out of scope, state honestly that this slice proves recompute-avoidance mechanism + correctness only, not on-device milliseconds.
- Targets #3 (`c114InteractionCriticalSegmentIDs` / `c116StaticTextLayerExclusionIDs` dual set-builds + `c114PrimitivePartition`) and #4 (preview-active `renderedOverlapSegmentIDs`) — viable later slices, deferred to keep this increment single-purpose. #4 is lowest value (non-preview path already cheap).
- Retained CALayer/Metal-backed timeline surfaces — genuinely needs device GPU proof; explicitly not this slice.
- Final patch application, commit, release — Dex-owned.

덱스 확인 포인트:
1. Approve slice scope: combined #1+#2 in one cache (recommended, because #1 depends on #2's output) vs #1 only. Combined is the correct minimal unit.
2. Confirm the invalidation-signature field list is complete for your build — especially the aggressive-text-simplification threshold and `editorInterfaceSettings` font/scale; under-keying would surface as stale/missing display lines after an edit.
3. Confirm SubtitleFrameTrackView.swift is acceptable to touch: it is in the "handle carefully" timeline set, but this slice adds no UI/UX change and stays inside the file's own established C104/C114/C116/C154 cache pattern.
4. Confirm the touch-latency live item stays OPEN after landing (this is a simulator/source/build slice, not physical UITouch closure).

DEX_VERDICT=수정채택
REVIEWED_BY=Codex
REVIEW_TIMESTAMP=2026-07-06T12:32:30+09:00

- C155 was implemented as the combined static-text-source resolution +
  text-layout-pass cache. The cache is one-entry, MainActor-owned, and keyed by
  visible block layouts, source window, sorted critical IDs, editing ID,
  timeline text size, and phone simplification inputs.
- Dex corrected the implementation during validation: the cache owner now has
  explicit `ObservableObjectPublisher`, and the interactive block path uses the
  resolved cached text-layout pass rather than the old `textLayoutPass` symbol.
- Proof passed: `git diff --check`, focused simulator
  `TaptionTests/SubtitleFrameTrackTextLayoutPassCacheTests` on `iPad (A16)`,
  and generic iOS build. This remains source/simulator/build proof only; no
  connected-iPad runtime, physical UITouch, release, or TestFlight claim is made
  by this handoff.
