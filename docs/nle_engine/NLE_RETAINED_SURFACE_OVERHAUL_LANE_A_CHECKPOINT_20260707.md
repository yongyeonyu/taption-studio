# NLE Retained-Surface Overhaul — Lane A Checkpoint (2026-07-07)

Living dev doc for the KPD-owned render-engine overhaul
(`nle-render-engine-restructure-retained-surfaces`, ACTION_ITEMS order 1).
Captures the retained-surface design + slice progress so any agent can pick
up the lane. Cross-refs: `NLE_GOAL_PROTOCOL.md` (model-bookkeeping owner is
untouched), `optimize.md`, OpenCut deep-dive handoff `20260706T172704Z`.

## Program shape

Two-lane strangler-fig overhaul, KPD executor (owner escalation 2026-07-07):

- **Lane A — retained render engine.** Replace immediate-mode SwiftUI
  `Canvas` surfaces (re-rasterized + tree-diffed per signature change) with
  retained `CALayer` surfaces whose `contents` is a background-rendered
  CGImage reused verbatim while the tile identity is unchanged. Scroll =
  layer transform carried by the parent content-space offset.
- **Lane B — `ContentViewModel` decomposition** (33 files / ~27k lines / 83
  `@Published`). Incremental, quiet-extensions-first. **Currently blocked**
  by Dex in-flight extensions (`+MediaOpen/+Waveform/
  +WhisperProgressiveRecognition/+NLEMulticlip`).

### Non-overlap protocol (mandatory)

- Work only in the **isolated worktree** `kpd/nle-overhaul-lane-a`
  (`/Users/u_mo_c/Documents/taption-kpd-lane-a`). Commit + push each slice
  immediately. **Never leave uncommitted work in the main working tree** — a
  release (`01.00.64 build 121`, `bf81a1a87`) clean-checkout wiped a first
  slice-1 attempt mid-edit (main is NOT quiescent; dozens of active codex
  worktrees).
- Every slice is **dark/additive** behind a launch-frozen flag; legacy path
  stays shipped. No `main` merge, no legacy deletion, no default-on, no
  cutover until device proof + Dex in-flight lanes land + a coordinated
  window.
- File-lane scoping: touch only the slice's retained-tile files + policy
  tests + the host view's flag-branch wiring. Stay off Dex hot zones
  (spine 3 files, `ios/Scripts`, `ContentViewModel*`, Group C/D/E).

## Retained-tile design pattern (reusable)

Each surface follows the same shape:

1. **Policy** `XxxRetainedTilePolicy` — launch-frozen `isEnabled` flag
   (`getenv`, default off) + POD render spec(s), `Equatable`/`Sendable`.
2. **Tile identity** — a key of `(contentSignatureHash, widthPixels,
   heightPixels)`; `needsRerender(previous, next)` is `previous != next`.
   Clip highlights / overlays that move independently of the column
   signature fold into the content hash.
3. **UIViewRepresentable + UIView host** — owns one `CALayer`; on
   `configure`/`layoutSubviews`, renders the spec into a CGImage via
   `UIGraphicsImageRenderer` ONLY when the tile key changed, then sets
   `layer.contents` inside a `CATransaction` with implicit actions disabled.
4. **SwiftUI wrapper** resolves the same signature-keyed model the legacy
   view used (parity) and builds the POD spec.
5. **Host view flag-branch** — `if Policy.isEnabled { RetainedTile } else {
   legacy Canvas }`, wired at the existing call sites; unrelated overlays
   (marker pins, background, dividers) stay as SwiftUI.

## Lane A slice progress

| slice | surface | flag | commit | status |
| --- | --- | --- | --- | --- |
| 1 | waveform tile preflight (baseline+bars) | `AISS_WAVEFORM_RETAINED_TILES` | `df76b8d61` | dark, pushed |
| 2 | waveform tile **parity** (clip colors, speech bands, `waveformRect` placement) | (same) | `5ec456494` | dark, pushed |
| 3 | ruler tile (ticks + timestamp labels) | `AISS_RULER_RETAINED_TILES` | `f62b1248b` | dark, pushed |
| 4-seam | subtitle-track scene flag/policy | `AISS_SUBTITLE_TRACK_RETAINED_SCENE` | `af46d78b3` | dark, pushed |
| 4a | subtitle **static-chrome** retained surfaces (fill + static text composited CGImages → pooled CALayers) | (`+_STATIC_CHROME`) | `eaf7a4a2f` | dark, pushed |

### Subtitle-track scene (slice 4) — how 4a works

Investigation (`SubtitleFrameTrackView.swift:1562+`) confirmed the two static
layers already blit ALREADY-baked CGImage surfaces:
`SubtitleSegmentTrackViewportStaticCanvasLayer` (fill, `:1564`) ←
`viewportStaticFillSurfaces` and `SubtitleSegmentTrackStaticTextLayer`
(text, `:1606`) ← `viewportStaticTextSurfaces`. Surface POD is
`{id, rect, cgImage, scale, cacheKey}` (`SegmentTimelineBlock.swift:64`,
`SegmentTimelineChromeStyleResolver.swift:1807`). Slice 4a hosts those SAME
CGImages on pooled `CALayer`s (`SubtitleTrackRetainedSurfaceSceneView`,
`RetainedSurfaceTile`), diffed by `cacheKey`, mutated inside a
`CATransaction` with actions disabled. Consumed verbatim — the TextKit
`renderTile` path (`:1990`, hardcoded `topInset=6`, `lineAdvance=fontSize+3`,
`edgeInset`) is untouched, preserving open-vocabulary CJK pixel parity. The
per-block vector fill + per-tile text fallback (empty-surface case for
segments wider than the 12288px composite cap) and ALL dynamic layers
(playback-highlight bus, dynamic fill, chrome borders, diamond/arrow
handles) stay on the legacy path.

Files:
- `Taption/UX/Release/WaveformRetainedTilePolicy.swift`,
  `Taption/UI/Release/WaveformRetainedTileView.swift`
- `Taption/UX/Release/TimelineRulerRetainedTilePolicy.swift`,
  `Taption/UI/Release/TimelineRulerRetainedTileView.swift`
- flag-branches in `Taption/UI/Release/WaveformPanelView.swift` and
  `Taption/UI/Release/TimelineRulerView.swift`
- tests: `TaptionTests/UX/WaveformRetainedTilePolicyTests.swift`,
  `TaptionTests/UX/TimelineRulerRetainedTilePolicyTests.swift`

Local proof: 13 policy/parity/spec tests + isolated-worktree generic-iOS
build green.

## Remaining Lane A (not low-effort)

1. **Mini-map / global canvas** (`SubtitleGlobalCanvasView`) — segment
   drawing; medium risk. A `SubtitleGlobalCanvasSnapshot` geometry cache
   (C149) already exists to key the tile.
2. **Subtitle-track pooled-CALayer scene** — the measured 77.4%
   text-visible headline AND the highest parity risk (per ACTION_ITEMS: the
   LAST slice). Prerequisites in the same PR chain: behavioral geometry
   tests on the scene builder, owner-approved rewrite of source-literal
   tests (e.g. `NLEClipStripTimelineLayoutTests`), engine analyzer profile
   replacing the c103/c104/c115/c116/c119/c122–c125/c132/c137 gate
   requirements. Sub-slices: static chrome → highlight-as-single-mutation →
   drag/handles. Reuse the EXISTING TextKit raster path verbatim for CJK
   pixel parity (no SDF/glyph atlas). **High reasoning effort + device
   proof required; do not rush.**

## Proof gates

- Local (per slice): policy/parity focused tests + generic iOS build.
- Device (Dex): flag-on (`=1`) connected-iPad visual parity, CPU / render
  logs, scrub/playback comparison on the NLE retained-engine proof lane.

### Parity gate — REVISED 2026-07-07 (Dex adopted Option I)

Byte-identical pixel parity (`channel_tolerance=0`,
`max_different_pixel_ratio=0.0`) is **retired** — a retained `CALayer`
compositing a CGImage and a SwiftUI `Canvas`/`Text` rasterizing the same
content use different pipelines (AA / resampling / color), so exact parity
is structurally unachievable even when the SAME CGImage is reused (proven:
subtitle static chrome showed 0.83% diff reusing the exact surface; a
frame-pixel-align "fix" made it worse and was reverted, `4710455f9`).
Root-cause evidence: the real differences are imperceptible
(`mean_absolute_channel_delta ≈ 0.04/255`).

New perceptual parity criteria:
- overall `different_pixel_ratio <= 1.0%`
- `mean_absolute_channel_delta <= 0.10/255`
- `max_channel_delta` is NOT a solo fail; but a large-area color/position
  shift IS a fail
- the diff mask must be limited to waveform / ruler / text edge AA
- FAIL on: segment/block position change, text baseline shift, clipping
  change, large-segment fallback change, CJK glyph-shape change
- subtitle static chrome additionally needs a CJK-fixture + large-segment
  fallback visual pass

### Two prerequisite gates before ANY dynamic sub-slice (Dex)

1. **CPU/render p95 proof unblock.** The app-container automation logs are
   too large for CoreDevice copy (`input.jsonl` ~183 MB, `latest.jsonl`
   ~36 MB, socket timeout). Needs proof-session-scoped log copy OR log
   rotate. Until unblocked the overhaul's actual value (CPU) is unmeasured.
2. **CJK-fixture parity.** English-only dense subtitles do not close the
   subtitle retained-scene parity (CJK glyph shape is a fail criterion).

Performance verdict rule: retained surfaces continue only if flag-on CPU/
render p95 `<=` flag-off. No CPU win (or worse) → waveform/ruler retained
are defer/abandon candidates; the subtitle track needs CJK + large-fallback
visual parity AND a CPU win together before the next dynamic layer.

## Cutover

Not open. Legacy deletion / `main` merge / default-on happens only after
device proof passes AND Dex retained-spine health + Group C VAD cut-boundary
+ Group D project-open/Photos + Group E staged trim + Whisper boundary lanes
land, in a coordinated window.
