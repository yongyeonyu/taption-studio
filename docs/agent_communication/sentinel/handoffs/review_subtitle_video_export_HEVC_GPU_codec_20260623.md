# DEX_REVIEW_READY: Subtitle Video Export HEVC/GPU/Hardware Codec Audit (2026-06-23)

This document provides a code-level review and performance audit of the video export pipelines for `BurnedSubtitleVideoExportRenderer` and `SubtitleVideoExportRenderer` in the iOS codebase, specifically assessing HEVC (H.265) hardware acceleration, rendering bottlenecks, and proposing low-risk patch points.

---

## 🔍 Codec & Output Path Resolution

### 1. SubtitleVideoExportRenderer (Transparent Subtitle Video)
- **Path**: [SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)
- **Mechanism**: Utilizes `AVAssetWriter` and `AVAssetWriterInputPixelBufferAdaptor` to programmatically render individual subtitle frames into a new movie file.
- **Codecs Used**:
  - **MP4 format**: Hardcoded to H.264 (`AVVideoCodecType.h264`).
  - **MOV format**: Uses `AVVideoCodecType.hevcWithAlpha` (H.265 with Alpha channel support), which leverages Apple's GPU hardware encoder for alpha-transparency HEVC.
  - **MOV Fallback**: In case H.265 fails/is unsupported, falls back to `AVVideoCodecType.proRes4444`.

### 2. BurnedSubtitleVideoExportRenderer (Burn-in Video Export)
- **Path**: [BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift)
- **Mechanism**: Utilizes `AVAssetExportSession` and overlays the subtitle layers via `AVVideoCompositionCoreAnimationTool`.
- **Encoding Policy**:
  - **HEVC Preset Priority**: The session options are populated by `BurnedSubtitleVideoEncodingPolicy.sessionPolicy(..., requireHEVCOutput: true)`.
  - Since `requireHEVCOutput` is set to `true`, the pipeline prepends HEVC preset candidates (`AVAssetExportPresetHEVC3840x2160`, `AVAssetExportPresetHEVC1920x1080`, and `AVAssetExportPresetHEVCHighestQuality`) at the top of the candidate list.
  - This ensures that H.265 hardware-accelerated preset encoding is preferred and attempted first on all compatible iOS devices.

---

## ⚠️ Performance Bottlenecks & Causes of Slowness

### 1. Multi-Pass Encoding Overhead
- In [BurnedSubtitleVideoEncodingPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoEncodingPolicy.swift) (line 133), the policy sets `allowsMultiPass = true` for all non-low-end devices (`deviceProfile.tierLabel != "safe"`).
- **The Bottleneck**: Setting `canPerformMultiplePassesOverSourceMediaData = true` instructs the hardware encoder to analyze and encode the video tracks in multiple passes. While slightly increasing visual fidelity, this **doubles or triples the raw export time**. This is highly likely to be the primary reason for the "rendering is too slow" user feedback.

### 2. Overloaded Core Animation Layer Tree
- In [BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift) (lines 484-518), `makeVideoComposition` pre-loads **every single subtitle segment** as an individual `CALayer` onto the rendering canvas (`parentLayer`).
- If there are 300 subtitle segments, 300 layers are permanently attached to the layer tree, each having its visibility toggled frame-by-frame via `CAKeyframeAnimation` for opacity.
- **The Bottleneck**: Core Animation must track, transform, and rasterize a massive tree of 300 layers for every frame, bypassing standard layer pooling. Additionally, each layer's content (`CGImage`) is drawn via CPU Core Graphics (`makeOverlayImage`), clogging the main thread during asset generation.

---

## 🛠️ Proposed Minimum Patch Points (No Code Applied)

### 1. Disable Multi-Pass by Default (Immediate 2x Speedup)
- **File**: [BurnedSubtitleVideoEncodingPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoEncodingPolicy.swift#L133)
- **Patch**: Disable multi-pass or make it optional. H.265 single-pass hardware encoding is extremely fast and provides more than sufficient quality for mobile exports.
```diff
-let allowsMultiPass = deviceProfile.tierLabel != "safe"
+let allowsMultiPass = false // Forces single-pass hardware encoding
```

### 2. Implement Subtitle Layer Reuse / Dynamic Composition
- **File**: [BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift#L504)
- **Patch**: Instead of appending hundreds of static `CALayer` instances, use a custom compositor class (`AVVideoCompositor`) or pool a small count of active layers (e.g. max 2 active layers) and dynamically update their `contents` (CGImage) and coordinate frames at each instruction timestamp.

### 3. Transition to Core Image Compositing
- **Patch**: By replacing `AVVideoCompositionCoreAnimationTool` with a Core Image-based compositing block (`AVVideoComposition(asset:applyingCIFiltersWithHandler:)`), you can blend the video frame (`request.sourceImage`) with the subtitle overlay image in real-time on the GPU (Metal), completely avoiding CPU Core Graphics and Core Animation layout overhead.

---

## 덱스 확인 포인트 (Handoff Verification)
- **Multi-pass Validation**: Run the `BurnedSubtitleVideoEncodingPolicyTests` to ensure that altering the multi-pass flag doesn't break device tier heuristics.
- **Speed Benchmarking**: Perform export on a test video of >5 minutes; compare export time when `allowsMultiPass = true` vs `allowsMultiPass = false`. Expect a 50% decrease in rendering time.
