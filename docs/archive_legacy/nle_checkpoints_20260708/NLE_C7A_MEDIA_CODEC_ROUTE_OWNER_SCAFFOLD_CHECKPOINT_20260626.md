# NLE C7a Media Codec Route Owner Scaffold Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C7a`
- phase: `Media Codec Route Owner / AV1 First`
- lane: codec route scaffold
- branch: `main`
- base_commit: `b1fd2b74`
- changed_files:
  - `ios/Taption/Core/Codecs/CodecModels.swift`
  - `ios/Taption/Core/Codecs/CodecRoutePlanner.swift`
  - `ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift`
  - `ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift`
  - `docs/nle_engine/NLE_C7A_MEDIA_CODEC_ROUTE_OWNER_SCAFFOLD_CHECKPOINT_20260626.md`
  - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`
  - `implementation_plan.md`
  - `docs/nle_engine/optimize.md`
  - `docs/quality_validation/test_result.md`
- jammini_handoffs: none for this checkpoint
- codex_subagents:
  - `019f01c2-7f8c-7ff1-b8b1-3f407b6585ef`: read-only TaptionEncoder
    AV1 -> HEVC route comparison
- validation:
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MediaCodecRouteOwnerTests -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoPlaybackCodecRegistrationTests -only-testing:TaptionTests/BurnedSubtitleVideoEncodingPolicyTests -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- simulation: none; this checkpoint is route-model scaffold only
- device_logs: none; this checkpoint has no runtime playback/export claim
- known_risks:
  - No current-device hardware capability probe is wired yet.
  - AV1 import/transcode/export still uses the existing strategy fallback chain.
  - Route diagnostics are modeled but not yet appended to AV1 runtime/export
    logs.
  - This is not proof that AV1 playback or export executed on simulator or
    real iPad.
- commit: pending at document creation time
- push: pending at document creation time
- next_checkpoint: `C7b`, wire `MediaCodecRouteOwner` diagnostic fields into
  existing AV1 import/transcode/export log events without changing executable
  codec behavior.

## Scope

This checkpoint adds the first route-owned codec seam for the NLE migration. It
does not change visible UI/UX, timeline rendering, playback cadence, text
focus, or existing AV1 executable strategy order.

The first route lane is:

- source codec: AV1
- output codec: H.265 / HEVC
- output containers: MP4 or MOV
- hardware-preferred route when AV1 decode and HEVC encode hardware are
  available
- mixed fallback when software AV1 decode can feed hardware HEVC encode
- software fallback when both AV1 decode and HEVC encode must be software

## TaptionEncoder Comparison Result

The read-only C7 explorer compared this scaffold against TaptionEncoder and
confirmed the shape matches the reference direction:

- TaptionEncoder fixes first-release output video codec to HEVC.
- TaptionEncoder models route selection with source codec, output codec,
  requested/selected mode, decode backend, encode backend, execution kind,
  support, and reason.
- TaptionEncoder has AV1 -> HEVC hardware and software descriptors.
- Taption currently has real AV1 detection/transcode owners, but they are still
  strategy-based rather than route-owned.

Adoption decision: accepted for C7a scaffold only. Executable TaptionEncoder
runtime dependencies such as SwiftVLC/libVLC or FFmpeg-family binaries remain
outside this checkpoint.

## Verification

- Focused route owner tests passed:
  `ios/Reports/Logs/nle-c7a-media-codec-route-owner-tests.log`
- Adjacent codec registration/export policy tests passed:
  `ios/Reports/Logs/nle-c7a-adjacent-codec-export-tests.log`
- Generic iOS build passed:
  `ios/Reports/Logs/nle-c7a-generic-ios-build.log`

## Next Gate

`C7b` should keep the same narrow safety boundary:

1. Add route diagnostic fields to existing AV1 transcode/export log events.
2. Add focused tests for the diagnostic payload where practical.
3. Do not change the actual AV1 strategy fallback chain yet.
4. Do not add software codec executable dependencies until license, binary
   size, App Store review risk, and real-device artifact proof gates exist.
