# Taption Live Action Item Runbook

- Source evidence: `/Users/u_mo_c/Documents/taption/docs/validation_evidence/live_action_item_gates_20260703.json`
- Gate status: `blocked_external_gates`
- All local gates accounted: `true`
- Accepted count: `1` / `7`
- Safely blocked count: `5` / `7`
- Ready-for-device-proof count: `1`

This runbook does not prove completion. It only lists the next evidence needed to move each remaining item.

## 1. `touch-latency-procreate-class-input-pipeline`

- Status: `ready_for_device_proof`
- Accepted: `false`
- Safely blocked: `false`
- Blocked reasons:
  - none
- Next unblock actions:
  - Run the XCUITest proof now; xcodebuild should enable host Automation Mode on demand because authentication bypass is configured.
  - Run the required device proof: connected-iPad touch-drag retained-render XCUITest proof.
- Local command aids:
```bash
/usr/bin/automationmodetool status
xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)-touch-retained-render-xcui"
REPORT_DIR="$PWD/ios/Reports/BetaDeviceTest/$RUN_ID"
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID="$RUN_ID" REPORT_DIR="$REPORT_DIR" ios/Scripts/run_touch_keyboard_xcui_device_test.sh
latest_log="$(find "$REPORT_DIR/automation" -maxdepth 1 -name '*-latest.jsonl' -type f -print | sort | tail -1)"
input_log="$(find "$REPORT_DIR/automation" -maxdepth 1 -name '*-input.jsonl' -type f -print | sort | tail -1)"
python3 ios/Scripts/analyze_device_timeline_log.py --latest "$latest_log" --input "$input_log" --require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --require-timeline-visible-follow-evidence --require-xcui-touch-keyboard-edit-proof --require-touch-drag-retained-render-packet-evidence --max-timeline-visible-follow-dispatch-ms 33.4 > "$REPORT_DIR/touch-retained-render-xcui-analysis.json"
```

## 2. `recognition-model-lifecycle-hardening`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - medium_manifest_accepted_download_proof_missing
  - post_relaunch_small_medium_large_connected_ipad_proof_missing
- Next unblock actions:
  - Run connected-iPad Medium manifest-accepted download proof.
  - Relaunch the app and prove Small/Medium/Large hydrate with no redownload.
- Local command aids:
```bash
python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked
ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh
ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh
```

## 3. `video-player-l-handle-topmost-touch-target`

- Status: `accepted`
- Accepted: `true`
- Safely blocked: `false`
- Blocked reasons:
  - none
- Next unblock actions:
  - none
- Local command aids:
```bash
/usr/bin/automationmodetool status
xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
ios/Scripts/run_touch_keyboard_xcui_device_test.sh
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
- Local command aids:
```bash
python3 ios/Scripts/write_app_store_text_submission_packet.py --repo-root . --require-ready
python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked
```

## 5. `ipad-portrait-refinement-and-iphone-support`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - low-end phone connected-device performance proof is missing
  - release target remains iPad-only by design
- Next unblock actions:
  - Capture representative low-end phone connected-device performance proof with memory, thermal, battery, playback, and Recognition metrics.
  - Keep Release target device family iPad-only until the low-end phone proof passes.
- Local command aids:
```bash
python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked
python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass
```

## 6. `high-tier-stt1-stt2-vad-ensemble`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - owner enablement decision is not present
- Next unblock actions:
  - Record owner enablement decision before exposing high-tier STT2 as public/default UI.
- Local command aids:
```bash
python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked
ios/Scripts/run_whisper_progressive_device_proof.sh
```

## 7. `rnnoise-audio-noise-reduction`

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
- Local command aids:
```bash
python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass
python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked
```
