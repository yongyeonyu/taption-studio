# Burned HEVC export → AVAssetWriter migration — design draft — 2026-07-15

Branch `kpd/export-thermal-throttle`. Research audit P1 item #2: the burned
subtitle+video HEVC export uses `AVAssetExportSession` presets, which give NO
control over `AverageBitRate`, `hvc1` tagging, or color/HDR, AND no per-frame
thermal-throttle hook. Migrating the burned path to `AVAssetReader` →
(CIFilters burn-in) → `AVAssetWriter` unlocks all four at once.

**Scope of this draft:** the controllable output-settings policy is implemented
and verified device-free (`HEVCExportBitratePolicy` + `HEVCExportSettingsBuilder`).
The pipeline rewrite itself is designed here, not implemented — it replaces a
working shipping path and needs Dex device validation.

## Delivered device-free (this branch)

- `HEVCExportBitratePolicy` (pure, standalone-verified BITRATE PASS): resolution
  × fps × bits-per-pixel tier (high 0.10 / balanced 0.07 / compact 0.045),
  clamped [2, 120] Mbps, rounded to 100 kbps; Main vs Main10 + BT.709 vs
  BT.2020 PQ/HLG from an `isHDR` flag; `AverageBitRate` (NOT `Quality`),
  `AllowFrameReordering`, `usesHVC1`.
- `HEVCExportSettingsBuilder` (thin, AVFoundation/VideoToolbox, typechecks vs
  macOS SDK): maps the policy to the `AVAssetWriter` video output-settings dict
  (`AVVideoCompressionPropertiesKey` bitrate/profile/reorder +
  `AVVideoColorPropertiesKey`).
- Swift Testing for both (bitrate values, HDR selection, dict key presence).

## Pipeline design (Dex implements + device-validates)

Replace `BurnedSubtitleVideoExportRenderer`'s `AVAssetExportSession` with:

1. `AVAssetReader` over the source asset; `AVAssetReaderVideoCompositionOutput`
   fed the SAME `AVMutableVideoComposition.videoComposition(asset:applyingCIFilters
   Handler:)` already built for burn-in (reuse `makeVideoComposition`, so the
   overlay compositing is unchanged — only the sink changes).
2. `AVAssetWriter(outputURL:fileType: .mov/.mp4)` + one video
   `AVAssetWriterInput(outputSettings: HEVCExportSettingsBuilder.videoOutputSettings(...))`
   + `AVAssetWriterInputPixelBufferAdaptor`, plus a passthrough/re-encoded audio
   input.
3. Pull loop via `requestMediaDataWhenReady`: copy composed pixel buffers from
   the reader output to the writer, appending presentation times.
4. **Thermal throttle** (this branch's `ExportThermalThrottlePolicy`): inside the
   pull loop, sample thermal and `.slow`/`.pause` — the per-frame hook the
   preset path could not offer.
5. Orientation via `AVAssetWriterInput.transform` (display matrix), not pixel
   rotation.

## Correctness points (Dex device-verify — research left these unverified)

- **hvc1 vs hev1**: no documented AVVideoSettings key forces it; AVAssetWriter is
  believed to emit `hvc1` for HEVC. Verify the written sample entry per container
  (MOV vs MP4) on device; if `hev1` appears where Apple-player compat matters,
  investigate a fix. `usesHVC1` is advisory today.
- **HDR/10-bit**: for a Main10 export the reader/composition must supply a 10-bit
  pixel format (e.g. `kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange`) and the
  color-properties tag must match the source. Confirm Main10 availability per
  chip and end-to-end color against Apple's HDR-metadata PDF.
- Preserve the existing preset-quality gating idea (device tier picks the tier
  enum here instead of a preset name).

## Migration safety

- Keep `AVAssetExportSession` as a **fallback** behind a flag: if the writer path
  errors (unsupported settings, reader failure), fall back to the current preset
  export — no regression for shipping.
- Bitrate defaults are conservative (`Tuning`); Dex device-tunes bpp against
  measured size/quality and thermal.

## Acceptance

- Output plays in QuickTime/Photos; HEVC (hvc1 confirmed); size tracks the
  chosen tier's `AverageBitRate`; SDR/HDR color correct; burn-in identical to the
  preset path; orientation correct; thermal throttle observably lowers heat on a
  warmed device; cancel works; fallback path intact.
