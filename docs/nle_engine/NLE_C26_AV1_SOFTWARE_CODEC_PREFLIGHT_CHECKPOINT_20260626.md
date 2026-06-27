# NLE C26 AV1 / Software-Codec Non-Device Preflight Checkpoint

Date: 2026-06-26

## Purpose

Rehearse the AV1/software-codec evidence gates that can run without a connected
iPad. This checkpoint keeps product wording honest and prevents software-codec
release readiness from being claimed early.

## Current Product Truth

Taption's active AV1 editor path is:

```text
AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing
```

It is not direct original-AV1 editor playback.

## Validation

### Taption Current-Path Guard

- Log: `ios/Reports/Logs/nle-c26-av1-current-path-tests.log`
- Commands:
  - `python3 Scripts/test_audit_av1_current_path.py`
  - `python3 Scripts/audit_av1_current_path.py --repo-root ..`
- Result: passed
- Audit facts:
  - status: `pass`
  - banned direct-path hits: none
  - current-path notes preserved

### Software-Codec Release Gate

- Log: `ios/Reports/Logs/nle-c26-software-codec-release-gate-tests.log`
- Commands:
  - `python3 Scripts/test_audit_software_codec_release_gate.py`
  - `python3 Scripts/audit_software_codec_release_gate.py --repo-root ..`
- Result: passed as a preflight
- Audit facts:
  - status: `open`
  - runtime dependency present: `true`
  - SwiftVLC pin: `0.10.0`
  - detected CLibVLC/libVLC use:
    `ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift`
  - missing gates:
    - `license_notice_approved`
    - `binary_size_review_approved`
    - `app_store_review_approved`
    - `real_device_proof_pass`
    - `app_help_notice_present`

### Taption AV1 -> HEVC Artifact Test

- Log: `ios/Reports/Logs/nle-c26-av1-hevc-artifact-tests.log`
- Command:
  - `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/AV1HEVCTranscodingServiceArtifactTests -quiet`
- Result: passed

### TaptionEncoder Route Truth Cross-Check

- Log: `ios/Reports/Logs/nle-c26-taptionencoder-codec-truth-checks.log`
- Commands from `/Users/u_mo_c/Documents/taption_encoder`:
  - `Scripts/run_core_codec_truth_checks.sh`
  - `Scripts/simulate_codec_route_planner.sh Samples/CodecFixtures/transcode_reports/route_matrix_latest`
  - `Scripts/verify_codec_fixture_evidence.sh Samples/CodecFixtures/generated_smoke/fixtures.tsv Samples/CodecFixtures/transcode_reports/smoke_latest/transcode_results.tsv`
- Result: passed
- Reported facts:
  - planned video route pairs: `63`
  - Apple device models: `93`
  - video output selections: `2`
  - audio output selections: `56`
  - fixtures: `90`
  - required modes per fixture: `2`
  - verified transcodes: `180`

## Still Open

The following remain blocked until connected-iPad or current iCloud-log proof
exists:

- `audit_software_codec_release_gate.py --require-release-ready`
- real-device AV1 route logs with `codec_route_*`
- representative long-media AV1 thermal/performance/cancellation/retry proof
- output artifact inspection from the real device route
- any direct original-AV1 editor playback claim

## Verdict

C26 closes the non-device AV1/software-codec preflight. It intentionally keeps
software-codec release readiness and real-device AV1 proof open.
