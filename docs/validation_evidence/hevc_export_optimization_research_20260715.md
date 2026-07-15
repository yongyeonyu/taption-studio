# HEVC subtitled-video export — research + code audit — 2026-07-15

Deep-research (25/25 claims verified 3-0 against Apple primary sources: WWDC
2013/608, 2014/513, 2015/510, 2017/511, AVFoundation/VideoToolbox docs, QA1744)
cross-referenced against Taption's two export renderers. Goal: optimal
hardware-accelerated H.265/HEVC MOV/MP4 export of subtitled video with minimum
export time and thermal load.

## Verified best-practice recipe (sources in each line)

- **API**: on iOS all three layers (AVKit / AVFoundation / VideoToolbox) drive
  the hardware HEVC encoder by default [WWDC14-513]; `VTCompressionSession` is
  only needed for frame-level control. The controllable offline path is
  `AVAssetWriter` + `AVAssetWriterInputPixelBufferAdaptor`; the low-effort path
  is `AVAssetExportSession` HEVC presets. `EnableHardwareAcceleratedVideoEncoder`
  is a macOS-only key (no-op on iOS).
- **Bitrate vs quality**: `kVTCompressionPropertyKey_Quality` (0–1) is
  constant-quality only and is **ignored by rate-controlled HEVC hardware
  encoders** — use `AverageBitRate` for size/quality targeting [Apple docs,
  verified]. B-frames via `AllowFrameReordering` (default on).
- **Burn-in**: GPU-resident. Either `AVVideoComposition(asset:applyingCIFilters
  Handler:)` + `CISourceOverCompositing` [WWDC15-510] or a custom
  `AVVideoCompositing` + Metal. iOS 9+ Core Image takes/returns Metal textures →
  use a **Metal-backed `CIContext`** to avoid CPU↔GPU copies.
- **Soft subtitles**: add one `AVAssetWriterInput` of `sbtl` / `tx3g`; the writer
  auto-interleaves [WWDC13-608]. (WebVTT `wvtt` is AVFoundation's HLS path, not
  single-file muxing.)
- **Throughput/heat**: reuse the adaptor's provided `pixelBufferPool`
  (IOSurface-backed); offline = single-pass VBR + `RealTime=false` [WWDC14-513];
  observe `ProcessInfo.thermalState` and throttle at `.serious`/`.critical`.
  Orientation via `AVAssetWriterInput.transform` (display matrix), not pixel
  rotation [QA1744].

## Taption code audit (two DISTINCT renderers — do not conflate)

### A. `BurnedSubtitleVideoExportRenderer` — the owner-goal path (video + burned subtitles)
- HEVC via `AVAssetExportSession` presets `AVAssetExportPresetHEVC3840x2160 /
  HEVC1920x1080 / HEVCHighestQuality` (`BurnedSubtitleVideoEncodingPolicy.swift:163-168`);
  burn-in via `applyingCIFiltersWithHandler` (`:669-671`); overlay bitmap
  signature-LRU cache (`:466`). **Aligned with the recommended pragmatic path.** ✅
- Gaps vs the recipe:
  - **No bitrate/hvc1/color control** — `AVAssetExportSession` presets emit
    Apple's defaults; you cannot set `AverageBitRate`, force `hvc1`, or tag
    color/HDR through a preset. Controlling those requires the `AVAssetWriter`
    path.
  - **No thermal throttle** — `thermalState` appears nowhere in the export path,
    yet this is the app's heaviest sustained GPU/encoder work (conflicts with the
    ★always-120Hz/thermal-first invariant).

### B. `SubtitleVideoExportRenderer` — subtitle OVERLAY export (separate feature)
- `AVAssetWriter` + adaptor with the adaptor's `pixelBufferPool` (`:441-468`) ✅.
- MOV = `hevcWithAlpha`, MP4 = `h264`, fallback proRes4444 (`:1559-1585`,
  `preferredWriterOutputSettings`). The alpha HEVC indicates this exports a
  **transparent subtitle-only overlay** for external compositing — NOT the
  flattened H.265 video the owner asked about. Its settings dict has **no
  `AVVideoCompressionPropertiesKey`/`AverageBitRate`, no `AVVideoColorPropertiesKey`,
  no `AVVideoProfileLevelKey`**.

## Action items (ranked; Dex device-gated where noted)

1. **[P1] Thermal-aware export throttle** — observe `thermalStateDidChange
   Notification` (or poll `ProcessInfo.thermalState`) in both export paths; pause
   / reduce concurrency at `.serious`, hard-pause at `.critical`. Reuse the
   existing `AdaptiveResourceGovernor` seam. Highest-value, matches the thermal
   invariant. KPD can draft the policy device-free; Dex device-measures.
2. **[P1] HEVC settings audit + control** — for the burned path, evaluate
   migrating from `AVAssetExportSession` preset → `AVAssetWriter` + `AVAssetReader`
   so you can set `AVVideoCompressionPropertiesKey`:`AverageBitRate`
   (size/quality target — do NOT rely on `Quality`), force **`hvc1`** sample-entry
   for Apple/QuickTime compatibility, and pass `AVVideoColorPropertiesKey`. Bigger
   change (loses preset simplicity) — scope vs benefit is an owner call.
3. **[P2] Color/HDR correctness** — if HDR/10-bit sources are supported, tag
   `AVVideoColorPropertiesKey` (primaries/transfer/matrix) + Main10; else SDR
   output from an HDR source will look wrong. **Research could not verify the
   hvc1/hev1 and HDR/colr specifics (open questions) — Dex confirms on device
   against Apple's HDR-metadata PDF.**
4. **[P2] Metal-backed CIContext** — verify the burn-in `CIContext` is
   Metal-backed (GPU-resident); a default context can force CPU↔GPU copies.
5. **[P3] Optional** — if a flattened H.265 MP4 overlay (vs current H.264) or a
   soft `tx3g` subtitle track is wanted, both are additive via the AVAssetWriter
   path.

## Honest coverage gaps (from the research itself)
The verified claims did NOT cover: (a) how to force `hvc1` vs `hev1` when writing
HEVC; (b) 10-bit/HDR Main10 + `colr` tagging pipeline; (c) CEA-608/708 caption
muxing. Treat those as unverified — Dex device-confirms. The `Quality`-is-ignored
nuance and everything else above are verified.

Source of research: deep-research run `wf_31eac835-628` (24 sources, 112 claims,
25 verified, 0 refuted).
