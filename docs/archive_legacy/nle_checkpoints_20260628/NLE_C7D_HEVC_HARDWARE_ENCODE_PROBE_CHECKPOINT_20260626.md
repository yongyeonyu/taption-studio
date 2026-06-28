# NLE C7d HEVC Hardware Encode Probe Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C7d`
- phase: `Media Codec Route Owner / AV1 First`
- lane: codec capability probe
- branch: `main`
- base_commit: `74972f03`
- changed_files:
  - `ios/Taption/Core/Codecs/MediaCodecCapabilityProbe.swift`
  - `ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift`
  - `docs/nle_engine/NLE_C7D_HEVC_HARDWARE_ENCODE_PROBE_CHECKPOINT_20260626.md`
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
- simulation: focused capability model test only
- device_logs: none
- known_risks:
  - This proves the hardware-required HEVC session probe compiles and is safe
    to call in simulator tests.
  - It still does not prove a real AV1 source was exported through the selected
    route on device.
- commit: pending at document creation time
- push: pending at document creation time
- next_checkpoint: executable AV1 playback/export artifact proof on connected
  iPad, with route fields correlated to output file evidence.

## Scope

C7d upgrades `MediaCodecCapabilityProbe` so HEVC hardware encode support is
not permanently hardcoded to `false`. The probe now attempts to create a tiny
HEVC `VTCompressionSession` with
`kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder`.

If the platform cannot create that session, the route model keeps using the
software HEVC fallback. This preserves the C7 rule: never claim a hardware
encode route without a concrete capability signal.

## Verification

- Focused HEVC encode capability tests passed:
  `ios/Reports/Logs/nle-c7d-media-codec-hevc-encode-probe-tests.log`
- Version validation passed:
  `cd ios && Scripts/validate_version.sh`
- Generic iOS build passed:
  `ios/Reports/Logs/nle-c7d-generic-ios-build.log`
