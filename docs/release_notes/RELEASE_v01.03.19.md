# RELEASE v01.03.19

Release app version: `01.03.19`
Document version: `01.03.19-ios`
App build number: `351`

Status: `PERF_MINIMAP_CACHE_KEY` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Follow-up test fix-forward (post-352, test-only, no product/version change)

- The 351 signature change added a required `subtitlesRevision:` argument to
  `SubtitleGlobalCanvasSnapshotGeometryCacheOwner.geometry(...)`, but the five
  call-sites in `SubtitleGlobalCanvasSnapshotTests.swift` were not updated, so the
  `TaptionTests` target failed to compile (Dex reported `focused` xcresult 0-executed;
  the `\.isSelected` key-path errors were downstream of the untyped return).
- Fix-forward: all five test call-sites now pass `subtitlesRevision:`, and the
  revision contract is strengthened — same revision serves the cached geometry
  (`geometryCacheReusesSubtitleAndClipGeometryAcrossPlayheadFrames`), a revision bump
  or clip-geometry change rebuilds (`geometryCacheRebuildsWhenSubtitleOrClipGeometryChanges`),
  and a new `geometryCacheKeysOnRevisionNotSubtitleContent` locks the O(1) invariant:
  a stale revision paired with changed subtitle content is a cache HIT (content is no
  longer hashed on the hot path); only a revision bump rebuilds.
- Proof: focused `SubtitleGlobalCanvasSnapshotTests` on iPad Pro 11-inch (M5) sim →
  xcresult **13 executed / 13 PASS / 0 FAIL**. No product source or version file touched.

## Scope (owner perf batch — part 1, low-risk win)

- perf(minimap): the global subtitle mini-map (`SubtitleGlobalCanvasView`) rebuilt
  an O(N) geometry signature (mapping ALL subtitles) on every call — even on cache
  hits, and the mini-map re-evaluates per playback tick — so with many subtitles it
  was a per-frame O(N) allocation. Key the geometry cache on the monotonic
  `subtitlesRevision: Int` instead (equivalent, O(1) on the hit path).

## Investigated + handed to Dex (need device-verified render/perf work)
- Low-zoom subtitle-segment text visibility: fix is to render the cached static
  text raster below the edit-zoom threshold WITHOUT re-enabling interactive bodies
  (decouple `materializesTextAndEditBodies`), so text shows at lower zoom without
  adding low-zoom interaction jank. Delicate tiled-raster change → Dex device-verifies.
- Structural large-N stutter: `subtitles.didSet` O(N) cascade + editor viewport
  index O(N) rebuild per edit — splice/incremental rebuilds.
- No source file exceeds 5000 lines (largest: SubtitleFrameTrackView.swift, 3307);
  mandatory-refactor threshold not triggered, and refactors would collide with the
  in-flight kpd-main migration.
