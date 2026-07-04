# Taption Live Action Item Runbook

- Source evidence: `/Users/u_mo_c/Documents/taption/docs/validation_evidence/live_action_item_gates_20260704.json`
- Gate status: `blocked_external_gates`
- All local gates accounted: `true`
- Accepted count: `0` / `8`
- Safely blocked count: `7` / `8`
- Ready-for-device-proof count: `1`

This runbook does not prove completion. It only lists the next evidence needed to move each remaining item.

## 1. `touch-latency-procreate-class-input-pipeline`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - physical_two_finger_slice_manual_uitouch_proof_missing
- Next unblock actions:
  - Capture real physical two-finger slice UITouch evidence with current-session mode, visual, request, drag-summary, and model-commit logs; keep internal replay evidence separate.
- Proof boundary:
  - Connected-iPad comprehensive XCUITest executable rows passed for touch, drag, multitouch, boundary handle, playback split, keyboard, screenshots/frame proof, and source/log analyzer gates.
  - The physical two-finger slice row remains manual_required and is not counted from internal replay evidence.
  - Two-finger slice runner is internal replay-only; physical two-finger slice remains manual-required and is not counted as physical UITouch evidence.
- Local command aids:
```bash
/usr/bin/automationmodetool status
xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
ios/Scripts/run_comprehensive_xcui_device_validation.sh
ios/Scripts/run_multitouch_xcui_device_test.sh
ios/Scripts/run_two_finger_slice_xcui_device_test.sh
```

## 2. `recognition-model-lifecycle-hardening`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - medium_manifest_accepted_download_proof_missing
  - post_relaunch_small_medium_large_connected_ipad_proof_missing
  - whisper_vad_accuracy_benchmark_not_accepted
- Next unblock actions:
  - Run connected-iPad Medium manifest-accepted download proof.
  - Relaunch the app and prove Small/Medium/Large hydrate with no redownload.
  - Attach accepted reference transcript/timed transcript proof, rerun the same-media VAD benchmark, and pass audit_whisper_vad_benchmark.py.
- Proof boundary:
  - none
- Local command aids:
```bash
python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked
python3 ios/Scripts/audit_whisper_vad_benchmark.py --repo-root . --require-no-vad-accuracy-regression
ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh
ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh
```

## 3. `ui-polish-file-info-exit-auto-caption-progress`

- Status: `ready_for_device_proof`
- Accepted: `false`
- Safely blocked: `false`
- Blocked reasons:
  - none
- Next unblock actions:
  - Run the XCUITest proof now; xcodebuild should enable host Automation Mode on demand because authentication bypass is configured.
  - Run the required device proof: connected-iPad STT bottom-menu frontmost progress proof.
- Proof boundary:
  - This is preflight evidence only.
  - It does not prove touch latency, L-handle behavior, playback, or edit-mode UI correctness.
- Local command aids:
```bash
/usr/bin/automationmodetool status
xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh
```

## 4. `app-store-closeout`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - App Store Text for version 01.00.56 has not been created in App Store Connect
  - metadata/privacy/screenshots/review notes/pricing remain unverified account-side fields
- Next unblock actions:
  - Create App Store Text for version 01.00.56 in App Store Connect.
  - Paste the generated local account-entry packet values into App Store Connect.
  - Verify account-side metadata, privacy answers, screenshots, review notes, and paid pricing tier.
- Proof boundary:
  - none
- Local command aids:
```bash
python3 ios/Scripts/write_app_store_text_submission_packet.py --repo-root . --require-ready
python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked
```

## 5. `nle-project-compatibility-and-multiclip-editing`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - taption_native_package_round_trip_gate_missing
  - fcpxml_compatibility_report_missing
  - connected_device_multiclip_touch_proof_missing
- Next unblock actions:
  - Implement Taption native package round-trip fixture/reporting.
  - Implement FCPXML compatibility reporting for media relinking, clip order, clip boundaries, timebase, caption text/timing, and round-trip loss.
  - Capture connected-device touch proof for visible multiclip controls and the top/right X clip-delete route.
- Proof boundary:
  - External NLE compatibility design is local documentation only.
  - It does not prove package round-trip behavior, FCPXML compatibility reporting, or connected-device multiclip touch interaction.
- Local command aids:
```bash
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet
```

## 6. `ipad-portrait-refinement-and-iphone-support`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - low-end phone connected-device performance proof is missing
  - release target remains iPad-only by design
- Next unblock actions:
  - Capture representative low-end phone connected-device performance proof with memory, thermal, battery, playback, and Recognition metrics.
  - Keep Release target device family iPad-only until the low-end phone proof passes.
- Proof boundary:
  - none
- Local command aids:
```bash
python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked
python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass
```

## 7. `high-tier-stt1-stt2-vad-ensemble`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - owner enablement decision is not present
- Next unblock actions:
  - Record owner enablement decision before exposing high-tier STT2 as public/default UI.
- Proof boundary:
  - none
- Local command aids:
```bash
python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked
ios/Scripts/run_whisper_progressive_device_proof.sh
```

## 8. `rnnoise-audio-noise-reduction`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - model artifact license is not accepted
  - connected-device performance proof is missing
  - App Review and privacy wording are documented but not approved
- Next unblock actions:
  - Attach reviewed RNNoise model artifact license and acceptance evidence.
  - Approve App Review/privacy wording for RNNoise.
  - Run connected-device and low-end-device performance proof without playback/edit regression.
- Proof boundary:
  - none
- Local command aids:
```bash
python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass
python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked
```
