# RELEASE v01.03.19

Release app version: `01.03.19`
Document version: `01.03.19-ios`
App build number: `351`

Status: `PERF_MINIMAP_CACHE_KEY` / `HALF_COMPLETE` / `NOT_UPLOADED`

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
