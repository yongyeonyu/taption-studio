# NLE C61 Real-Device Final Gate Hardening Checkpoint

## Scope

- Complete NLE Transition lane.
- Strengthen the final real-device proof gate so device logs cannot pass while
  omitting core NLE hot-path evidence.
- This checkpoint does not claim connected-iPad behavior proof; it only tightens
  what a future real-device proof must contain.

## Change

- Updated `ios/Scripts/analyze_device_timeline_log.py`.
  - Added `--require-static-dynamic-render-evidence`.
  - Requires at least one static subtitle render diagnostic with
    `event == subtitle_static_render_surface_rebuilt`, `status == ok`, and
    `dynamic_selection_excluded_from_static_signature == true` when requested.
  - Reports `static_dynamic_render_record_count` and
    `static_dynamic_render_failure_count`.
  - Counts `subtitle_static_render_surface_rebuilt` and `rebuilt` diagnostics as
    cache rebuild evidence, closing a false-negative gap in the previous token
    matcher.
  - Counts AVPlayer `dropped_video_frames` diagnostics toward the frame-drop
    budget and can require frame-drop counter evidence.
  - Can require cache rebuild counter evidence and SwiftUI publish counter
    evidence so missing instrumentation cannot pass as a zero count.
- Updated `ios/Scripts/run_nle_real_device_proof_gate.py`.
  - `--final-gate` now forwards stricter default analyzer args:
    - `--min-playback-samples 5`
    - `--min-render-packet-samples 5`
    - `--require-static-dynamic-render-evidence`
    - `--max-cpu-p95 65`
    - `--require-frame-drop-evidence`
    - `--max-frame-drop-count 0`
    - `--require-cache-rebuild-counter-evidence`
    - `--max-cache-rebuild-events 1`
    - `--max-playback-cache-rebuild-events 0`
    - `--require-swiftui-publish-counter-evidence`
    - `--max-swiftui-publish-events 0`
- Updated `ios/Taption/UI/Release/ContentViewModel+Playback.swift` and
  `ContentViewModel.swift`.
  - Playback performance samples now emit a lightweight
    `swiftui_playback_publish_budget` counter.
  - The counter tracks high-frequency playback-driven SwiftUI publish churn
    separately from allowed semantic active-subtitle changes.
- Updated focused tests:
  - `ios/Scripts/test_analyze_device_timeline_log.py`
  - `ios/Scripts/test_run_nle_real_device_proof_gate.py`
- Classified Noether's C61 read-only review as `수정채택`; the must-fix
  false-pass gaps were addressed before commit.

## Validation

- `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/run_nle_real_device_proof_gate.py ios/Scripts/test_run_nle_real_device_proof_gate.py`
- `python3 ios/Scripts/test_analyze_device_timeline_log.py`
- `python3 ios/Scripts/test_run_nle_real_device_proof_gate.py`
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/audit_nle_current_snapshot.py --repo-root .`
- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## Proof Boundary

- C61 is proof-gate hardening only.
- It does not provide a current connected-iPad log.
- It does not prove 120Hz cadence, CPU p95, frame drops, blur/jitter, keyboard
  focus stability, or AV1 thermal/performance on device.
- The overall NLE goal remains partial until a current analyzer-passing
  connected-device log and manual visual artifacts exist.
