# NLE C7b Codec Route Diagnostic Logs Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C7b`
- phase: `Media Codec Route Owner / AV1 First`
- lane: codec route diagnostics
- branch: `main`
- base_commit: `6cc6bcc0`
- changed_files:
  - `ios/Taption/UI/Release/ContentViewModel+CodecRouteDiagnostics.swift`
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`
  - `ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift`
  - `docs/nle_engine/NLE_C7B_CODEC_ROUTE_DIAGNOSTIC_LOGS_CHECKPOINT_20260626.md`
  - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`
  - `implementation_plan.md`
  - `docs/nle_engine/optimize.md`
  - `docs/quality_validation/test_result.md`
- jammini_handoffs: none for this checkpoint
- codex_subagents:
  - `019f01cb-5297-7220-8def-be286ca400e5`: read-only C7b owner lookup
    requested; result was not required for the patch before validation
- validation:
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MediaCodecRouteOwnerTests -quiet`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- simulation: none; diagnostic payload unit coverage only
- device_logs: none; this checkpoint has no runtime playback/export artifact
  claim
- known_risks:
  - Route diagnostics are prefixed with `codec_route_*` and represent the
    route-owner model, not measured runtime backend proof.
  - Current hardware capability bridge is still `softwareOnly` by default.
  - Existing AV1 execution strategy order is unchanged.
- commit: pending at document creation time
- push: pending at document creation time
- next_checkpoint: add hardware capability probing or executable AV1 artifact
  proof behind a separate gate.

## Scope

This checkpoint attaches route-owner evidence to existing AV1-related
automation logs without changing codec execution.

Updated log events include:

- `av1_transcode_prompt_presented`
- `av1_transcode_started`
- `av1_transcode_session_prepared`
- `av1_transcode_retrying`
- `av1_transcode_completed`
- `video_with_subtitles_export_rendered`

The new fields use the `codec_route_*` prefix so existing keys such as
`source_codec`, `output_format`, and `strategy` keep their previous meaning.

Example fields:

- `codec_route_source_codec`
- `codec_route_output_codec`
- `codec_route_output_container`
- `codec_route_decode_backend`
- `codec_route_encode_backend`
- `codec_route_execution_kind`
- `codec_route_support`
- `codec_route_reason`

## Proof Boundary

This is not AV1 playback or export execution proof. It only proves that
existing automation logs now carry route-owner diagnostics. A later checkpoint
must still prove hardware capability detection, actual backend execution,
software codec dependency review, and real-device artifact output.

## Verification

- Focused route diagnostic tests passed:
  `ios/Reports/Logs/nle-c7b-media-codec-route-diagnostics-tests.log`
- Version validation passed:
  `cd ios && Scripts/validate_version.sh`
- Generic iOS build passed:
  `ios/Reports/Logs/nle-c7b-generic-ios-build.log`
