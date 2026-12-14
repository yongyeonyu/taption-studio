# ADR CANVENC1201: Canvas adjustments in the encoded output, and the BOKKI encoder

**Status:** Accepted 2026-12-01: Option B, connected as B1 (see Decision)
**Date:** 2026-12-01
**Deciders:** 대표님 (owner)
**Request:** "캔버스에서 조정한 출력으로 인코딩 되도록 연결해 주고, 인코딩 엔진은 bokki encoder를 그대로 가져와서 적용해줘"

## Context

### Who owns the canvas state

- Value: `VideoCanvasDisplaySettings` in
  `ios/Taption/Core/Release/Media/VideoPresentationState.swift` (resolution
  preset, aspect preset, fit method, custom size/aspect, linked/axis scale,
  `positionX`/`positionY`). There is no background field; every output fills
  outside the picture with black.
- Input and draft: `VideoPlayerPanelView.swift`, `VideoPlayerPanelOverlays.swift`,
  `EditorCanvasView+PrimaryPanelWidgets.swift`. Publication and persistence:
  `ContentViewModel+Settings.swift` (one atomic value), `SubtitleEditHistory.swift`
  (Undo snapshot), project manifest keys `position_x`/`position_y`
  (`editor-timeline.md` "Video-canvas draft and Undo boundary").
- Geometry: `VideoCanvasDisplayLayout` (same file) computes the preview's guide
  rectangle and the adjusted source rectangle.

### Which outputs already read it

| Output | Reads canvas? | Where |
|---|---|---|
| Burned subtitle video (foreground, background job, AV1/WebM) | Yes: canvas size, fit, scale, position | `BurnedSubtitleVideoExportRenderer.transformedSourceFrame`, `BackgroundBurnedExportJobStore`, `AV1WebMExportCoordinator` path |
| Subtitle-only alpha overlay | Canvas size only (no source picture) | `SubtitleVideoExportRenderer.makePlan` |
| Third-party / Final Cut bundle | Passes the value through | `ContentViewModel+ExportThirdParty.swift`, `+FinalCutBundleExport.swift` (transform mapping not verified here) |
| Smart Cut and collection cut | No, by design: stream copy | `SmartCut/`, `CollectionCutVideoExporter` (uses `.default`) |

So the connection the request asks for mostly exists. What does not hold is
**parity**: the exported picture is not where the canvas showed it.

### The parity defect (source reading; a failing test must confirm it first)

1. **Unit.** The preview stores `positionX/Y` as finger translation in the
   preview container's points (`VideoPlayerPanelView.snapResult`,
   `applyClampedPosition`). The export adds the same number as render pixels.
   On an iPad whose canvas guide is ~600 pt wide and a 1920 px output, a move
   shows about one third as far in the file as on screen. The stored value also
   depends on the device's container size, which breaks the iPad/iPhone shared
   project-meaning invariant.
2. **Vertical direction.** The preview's +Y is downward (SwiftUI). The export
   adds +Y in Core Image space, whose origin is bottom-left, so a downward move
   may come out upward.
3. **Fit/fill origin (found by the parity test, 2026-12-02).** The export's
   base transform translated to the fit/fill origin *before* scaling, so the
   letterbox or pillarbox offset was scaled too. Any canvas whose aspect
   differs from the source (1:1, 9:16 on a 16:9 source) exported the picture
   off-centre: 52 px low on a 1080 × 1080 canvas at 50 % scale. Fixed by
   scaling first, then translating.

Frame timing is not involved: the transform is applied per decoded frame inside
the existing writer loop, which already keeps source FPS, frame boundaries and
subtitle timing (`export-video.md`).

### What "the BOKKI encoder" is on this Mac

| Candidate | Location | What it is | License / dependencies |
|---|---|---|---|
| `bokki-encoder-kit` 1.0.0 | `github.com/yongyeonyu/bokki-encoder-kit` (checkout `~/Documents/bokki-encoder-kit`, commit `d07b3e2`) | Shared encoder core for BOKKI Editor, BOKKI Encoder and FINALiER: `EncoderPerformanceHints`, `EncoderProfile`, `LosslessCopy` | Owner's own private repo, no LICENSE file; AVFoundation/VideoToolbox only |
| BOKKI Encoder app engine | `~/Documents/taption_encoder` (`TaptionEncoder/Core/Codecs/HW_AppleHEVCCodecAlgorithm.swift` 1,787 lines, `Core/VideoCore/` ~2,800 lines, `EncoderService.swift`) | Full HEVC conversion app: own writer loop, bitrate targeting, VLC/FFmpeg software fallback, ads/Stars | Imports `BokkiEncoderCore`; software fallback is LGPL (`Vendor/FFmpegLGPLDecodeBridge`, libVLC) with `legal-approval.pending.json` still **pending** |

FINALiER **already** builds against `bokki-encoder-kit` 1.0.0:
`ios/Packages/TaptionVideoOutputKit/Package.swift` pins it `exact: "1.0.0"`
(Package.resolved revision `d07b3e2`), and `HardwareVideoEncoder.swift` /
`VideoOutputPolicy.swift` use its performance hints and HEVC profile rule. The
kit's README states that bitrate, keyframe interval and frame reordering still
differ per app on purpose. `/Volumes/BOKKIFilterWork` and `/Volumes/BOKKICamWork`
belong to BOKKI Filter/Cam sessions, not to the encoder.

## Decision

The owner chose **Option B** on 2026-12-01, then **B1** when told the BOKKI
Encoder engine is a file-to-file transcoder:

- **B1 (accepted):** copy the BOKKI Encoder HEVC engine code into a FINALiER
  package, without the FFmpeg/libVLC (LGPL, legal approval pending) and
  ads/Stars paths, and encode FINALiER's composited frames once with the
  engine's HEVC writer settings (bitrate rule, one-second keyframe interval,
  no frame reordering, `EncoderProfile` level, performance hints).
- Bitrate: BOKKI's `max(2 Mbps, width × height × fps × 0.25)` replaces
  FINALiER's base rate for HEVC output. FINALiER's existing source-scaled floor
  and 120 Mbps cap stay, so a high-bitrate source is not encoded below its own
  rate. H.264 and the transparent HEVC-alpha overlay keep their rule.
- Rejected B2: write an intermediate file and re-encode it with the engine
  (about twice the time and a second generation loss).
- Canvas parity is fixed in the same change. Position is stored as a fraction
  of the canvas (+Y down) under new keys; positions saved by earlier builds
  return to the centre (owner's choice). Scale, fit and size keep their values.
- Smart Cut stays lossless. When the canvas is not the source presentation,
  the user is told the canvas is not applied and the export proceeds (owner's
  choice).

## Options Considered

### Option A: One canvas geometry for preview and export; keep the shared kit

Store position in a device-independent canvas unit (fraction of the canvas,
+Y down), convert once in `VideoCanvasDisplayLayout`, and have
`transformedSourceFrame` call the same function, flipping Y only at the Core
Image boundary.

| Dimension | Assessment |
|---|---|
| Complexity | Low–Med: two geometry functions, one manifest key, renderer call site |
| Cost | ~1 day plus simulator/physical proof |
| Output risk | None to codec, bitrate, FPS or timing |
| Team familiarity | High: existing owners and tests |

**Pros:** fixes exactly what the user sees; same meaning on iPad and iPhone;
encoder already is the BOKKI core. **Cons:** positions saved before the fix
need a one-time interpretation (see Action Items); BOKKI Encoder's own bitrate
and keyframe choices are not adopted.

### Option B: Copy the BOKKI Encoder app engine into FINALiER

Vendor `HW_AppleHEVCCodecAlgorithm`, `VideoCore/` and `EncoderService` and route
burned export through them, plus the Option A fix.

| Dimension | Assessment |
|---|---|
| Complexity | High: ~6k lines built around another app's types, ads/Stars and VLC/FFmpeg routes |
| Cost | Days to weeks, every export test re-proven |
| Output risk | High: writer loop, keyframe = 1 s, no reordering, different bitrate targeting; FINALiER's frame-exact subtitle compositing, alpha overlay, loudness and background-job checkpoints would need rebuilding |
| Licensing | Software fallback is LGPL with legal approval pending; must be excluded |

**Pros:** literally "the same engine". **Cons:** a second copy that drifts,
contradicts the shared-kit decision, large regression surface, licence gate.

### Option C: Grow `bokki-encoder-kit` (1.1.0) with BOKKI Encoder's writer settings

Move the bitrate/keyframe/reordering rule BOKKI Encoder uses into the shared
kit, tag 1.1.0, bump FINALiER's pin, plus the Option A fix.

| Dimension | Assessment |
|---|---|
| Complexity | Med: cross-repo change, three apps' regression |
| Cost | ~2–3 days; needs push/tag authorization on the kit repo |
| Output risk | Medium: FINALiER file sizes/quality change by design |

**Pros:** one shared rule, no copy. **Cons:** changes output of other apps;
a quality/speed decision the kit README reserves for the owner.

### Porting mechanics (if B or C were chosen)

| Mode | Fit |
|---|---|
| File copy into `ios/Packages` | Drifts immediately; duplicates the kit's purpose |
| Git submodule | Not used anywhere in this repo; breaks the pinned-archive guard |
| Shared SwiftPM package with exact pin (current) | Already in place, matches `finalier-kit`, audited by `DependencyVersions.json` |

## Trade-off Analysis

The visible problem is placement, not compression. Option A fixes placement
without touching the encoder, which is already the BOKKI core. Options B and C
change compression for reasons the request does not show, and B also pulls in
code under a pending LGPL review. C remains the right path later if the owner
wants BOKKI Encoder's specific quality/speed settings in FINALiER.

## Consequences

- Easier: what the canvas shows is what the file contains, on both devices.
- Harder: positions saved by earlier builds need the one-time interpretation.
- Unchanged: Smart Cut/collection cut copy source samples and cannot apply a
  canvas; with a non-identity canvas the user needs a defined behavior there.
- Revisit: Final Cut/third-party transform mapping; a canvas background
  setting (none exists today).

## Action Items

1. [x] Owner chose B (B1), legacy positions to centre, Smart Cut notice.
2. [x] Coordinate with the 1:1 preview layout session before editing
       `VideoPresentationState.swift` / `VideoPlayerPanelView.swift` (landed in 387, `CANVENC1201`).
3. [x] Failing behavior test: render one marked frame through
       `transformedSourceFrame` with position/scale/fill and compare its pixel
       rectangle with `VideoCanvasDisplayLayout.adjustedSourceRect` scaled to
       the render size (X, Y sign, iPad and iPhone container sizes).
4. [x] Implement the shared geometry, manifest key and legacy decode.
5. [x] Frame-count/FPS/subtitle-timing checks on the burned export (existing
       oracle) plus simulator before/after screenshots and exported frames under
       `ios/Reports/CANVENC1201/`.
6. [ ] Physical iPad/iPhone export proof listed in `planning_queue/ACTION_ITEMS.md` (§2A).
