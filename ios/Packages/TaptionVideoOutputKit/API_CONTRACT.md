# TaptionVideoOutputKit public API contract

`TaptionVideoOutputKit` owns Taption Studio's UI-free subtitle and burned-video
output policy plus the required-hardware VideoToolbox compression runtime. It is
integrated as a source Swift Package and is not distributed as an XCFramework.
The current source contract is `01.01.00`.

## Dependency boundary

- Allowed direction: `Taption app -> TaptionVideoOutputKit -> TaptionSubtitlePolicy`.
- The package may use AVFoundation, Core Graphics, Core Media, Core Video,
  Foundation and VideoToolbox.
- The package must not import SwiftUI, UIKit, the app target, project/store
  models, localized copy, Photos or security-scoped URL coordination.
- The app owns export menus, model-to-DTO conversion, rasterized text/style
  adapters, progress/status, output destinations, sharing and cleanup.

## Supported public surfaces

- `ExportOverlayLayerDescriptor` and `ExportOverlayCompositionPlan`: ordered,
  half-open frame layers and indexed active-layer lookup.
- `SubtitleVideoExportFrameAppendPlan`: deterministic VFR content-change and
  final-duration-lock append planning.
- `SubtitleVideoExportRenderBuffers`: bounded Core Video/Core Graphics buffer
  creation and clearing.
- `HEVCExportBitratePolicy`, `HEVCEncodeParameters` and
  `HEVCExportSettingsBuilder`: codec/profile/bit-depth/color/rate-control
  settings without app model dependencies.
- `ExportThermalThrottlePolicy`: mid-export pacing and pause decisions.
- `HardwareVideoCompositor`: Metal-preferred Core Image output-buffer rendering
  and canonical SDR/HDR color attachments.
- `HardwareVideoPipelinePolicy` and `HardwareVideoEncoder`: bounded
  VideoToolbox submission, hardware-required session creation, positive
  hardware readback, encoder identity and compressed-sample delivery.
- `StreamingLoudnessAnalyzer`, `StreamingLoudnessMeasurement`,
  `StreamingLoudnessNormalizationPlan`, `StreamingPCMUniformGain` and
  `StreamingLoudnessError`: bounded BS.1770 loudness/true-peak measurement and
  fail-closed uniform S16LE gain.
- `ServerSubtitleOutputRequest` and `ServerSubtitleVideoOutputAdapter`: web-
  server output requests with a concrete CoreText transparent HEVC-alpha MOV
  adapter. Burned video remains a host-injected source-reader/compositor path.

The runtime never falls back to a software encoder or export session. The app
must reject unsupported configurations and surface the package error before
publishing an output URL.
