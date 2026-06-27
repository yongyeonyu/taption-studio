# NLE C7c Codec Capability Probe Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C7c`
- phase: `Media Codec Route Owner / AV1 First`
- lane: codec capability probe
- branch: `main`
- base_commit: `d0d41b6d`
- changed_files:
  - `ios/Taption/Core/Codecs/MediaCodecCapabilityProbe.swift`
  - `ios/Taption/Core/Codecs/CodecModels.swift`
  - `ios/Taption/Core/Codecs/CodecRoutePlanner.swift`
  - `ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift`
  - `ios/Taption/UI/Release/ContentViewModel+CodecRouteDiagnostics.swift`
  - `ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift`
  - `docs/nle_engine/NLE_C7C_CODEC_CAPABILITY_PROBE_CHECKPOINT_20260626.md`
  - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`
  - `implementation_plan.md`
  - `docs/nle_engine/optimize.md`
  - `docs/quality_validation/test_result.md`
- jammini_handoffs: none
- codex_subagents: none
- validation:
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MediaCodecRouteOwnerTests -quiet`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- simulation: focused route/capability model tests only
- device_logs: none
- known_risks:
  - AV1 hardware decode uses `VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)`.
  - HEVC hardware encode remains conservatively `false` because the available
    VideoToolbox public path requires encoder-session creation/inspection
    rather than a cheap static support predicate.
  - Route diagnostics still represent selected route model inputs, not actual
    measured runtime backend execution.
- commit: pending at document creation time
- push: pending at document creation time
- next_checkpoint: HEVC hardware encode proof through an explicit
  `VTCompressionSession` probe or real export artifact, then AV1 runtime
  playback/export proof on device.

## Scope

This checkpoint connects route diagnostics to a real capability source for AV1
hardware decode while preserving conservative behavior for HEVC hardware
encode.

Added:

- `MediaCodecCapabilityProbe.currentHardwareSupport`
- capability snapshot stored in `MediaCodecRouteSelection`
- diagnostic fields for:
  - `supports_av1_hardware_decode`
  - `supports_hevc_hardware_encode`
  - `supports_software_av1_decode`
  - `supports_software_hevc_encode`
- mixed route modeling for hardware AV1 decode plus software HEVC encode

Not added:

- no executable codec strategy change
- no SwiftVLC/libVLC or FFmpeg-family dependency change
- no HEVC hardware encode claim without encoder-session proof
- no AV1 playback/export artifact proof

## Verification

- Focused route/capability tests passed:
  `ios/Reports/Logs/nle-c7c-media-codec-capability-probe-tests.log`
- Version validation passed:
  `cd ios && Scripts/validate_version.sh`
- Generic iOS build passed:
  `ios/Reports/Logs/nle-c7c-generic-ios-build.log`
