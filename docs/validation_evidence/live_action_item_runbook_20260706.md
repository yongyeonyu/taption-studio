# Taption Live Action Item Runbook

- Source evidence: `/Users/u_mo_c/Documents/taption/docs/validation_evidence/live_action_item_gates_20260706.json`
- Gate status: `blocked_external_gates`
- All local gates accounted: `true`
- Accepted count: `0` / `11`
- Safely blocked count: `11` / `11`
- Ready-for-device-proof count: `0`

This runbook does not prove completion. It only lists the next evidence needed to move each remaining item.

## 1. `nle-render-engine-restructure-retained-surfaces`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - slice0_remaining_flag_diagnostic_and_cache_freeze_missing
  - slice1_connected_ipad_go_no_go_proof_missing
  - retained_surface_migration_not_implemented
- Next unblock actions:
  - Finish remaining slice-0 gates: launch-resolved flag freeze, timeline_drag_preview_updated payload/sink guard, C1xx cache-lane freeze.
  - Run the slice-1 connected-iPad go/no-go proof for single render clock plus retained playhead layer at zoom > 1.
  - Keep legacy SwiftUI/cached surfaces until each retained-surface slice has two consecutive connected-device passes.
- Proof boundary:
  - This item is an owner-approved render-architecture program, not a completed performance proof.
  - Blocked is expected until the remaining slice-0 gates and the slice-1 device go/no-go proof exist.
  - Simulator screenshot parity is visual fixture proof only and does not replace connected-iPad behavior proof.
- Local command aids:
```bash
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
python3 ios/Scripts/write_live_action_item_runbook.py --repo-root . --input docs/validation_evidence/live_action_item_gates_20260706.json --output docs/validation_evidence/live_action_item_runbook_20260706.md --require-accounted
python3 ios/Scripts/screenshot_diff_harness.py --help
python3 -m unittest ios/Scripts/test_audit_live_action_item_gates.py ios/Scripts/test_write_live_action_item_runbook.py ios/Scripts/test_screenshot_diff_harness.py
rg -n "retained|render engine|surface|TimelineViewportCanvas|WaveformPanelView" ios/Taption ios/TaptionTests docs/planning_queue/ACTION_ITEMS.md
```

## 2. `touch-latency-procreate-class-input-pipeline`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - host_automation_mode_on_demand_timeout
  - physical_two_finger_slice_manual_uitouch_proof_missing
- Next unblock actions:
  - Enable host Automation Mode explicitly with administrator authentication or restart macOS, then verify `/usr/bin/automationmodetool status` reports enabled before rerunning XCUITest.
  - Capture real physical two-finger slice UITouch evidence with current-session mode, visual, request, drag-summary, and model-commit logs; keep internal replay evidence separate.
- Proof boundary:
  - This is preflight evidence only.
  - It does not prove touch latency, L-handle behavior, playback, or edit-mode UI correctness.
  - This also includes an explicitly labeled internal replay proof for two-finger slice; it is not counted as physical UITouch evidence.
  - Two-finger slice runner is internal replay-only; physical two-finger slice remains manual-required and is not counted as physical UITouch evidence.
  - Physical two-finger proof must include `touch_event_source=ui_touch` and `touch_surface_event_path=physical_uikit_callback`; absence of a replay label alone is not accepted as physical proof.
- Local command aids:
```bash
/usr/bin/automationmodetool status
xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
ios/Scripts/run_comprehensive_xcui_device_validation.sh
ios/Scripts/run_multitouch_xcui_device_test.sh
ios/Scripts/run_two_finger_slice_xcui_device_test.sh
INSTALL_AND_LAUNCH_FIRST=1 PREPARE_TOUCH_FIXTURE_FIRST=1 FIXTURE_READY_TIMEOUT_SECONDS=30 MANUAL_PROOF_WAIT_SECONDS=90 POST_MANUAL_GESTURE_SETTLE_SECONDS=2 DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_physical_two_finger_slice_manual_gate.sh
```

## 3. `ipad-keyboard-spurious-popup-stuck-dismissal`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - affected_owner_session_taption_log_missing
  - connected_ipad_stuck_keyboard_regression_proof_missing
- Next unblock actions:
  - Collect the affected iPad TaptionLogs payload or app-container automation log from the owner session.
  - Extract the keyboard focus incident around keyboard_visible, keyboard_height, keyboard_retention_active, pending explicit hide, first responder, and text_focus phases.
  - Run connected-iPad proof that outside tap, explicit keyboard hide, timeline/clip selection, popup presentation, and playback/navigation do not reopen or pin the software keyboard.
- Proof boundary:
  - Focused keyboard cleanup tests and install proof do not replace the missing owner-session stuck-keyboard log.
- Local command aids:
```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh
python3 ios/Scripts/extract_keyboard_focus_incident.py --latest <latest.jsonl> --input <input.jsonl>
```

## 4. `manual-vad-menu-and-explicit-speech-region-detection`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - connected_ipad_manual_vad_visual_proof_missing
  - connected_ipad_vad_overlay_edit_sync_proof_missing
- Next unblock actions:
  - Capture connected-iPad visual proof that media open does not automatically run VAD and the bottom VAD popup starts detection only after confirmation.
  - Capture connected-iPad trim/move/delete proof that VAD overlay bands stay aligned after physical multiclip edits.
- Proof boundary:
  - Local source/tests now cover manual VAD entry points, runtime-only subtitle/export preservation, and NLE runtime speech-range remapping.
  - They do not replace current connected-iPad visual proof for the actual VAD popup and physical multiclip edit routes.
- Local command aids:
```bash
rg -n "VAD|speech region|Auto Caption|Whisper|vad_reused|waveform_only_preserving_speech_region" ios/Taption ios/TaptionTests
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
```

## 5. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - manual_vad_precise_cut_detection_not_implemented
  - cut_boundaries_not_persisted_as_editable_project_state
  - ruler_cut_boundary_handle_and_snap_proof_missing
  - stt_cut_alignment_connected_ipad_proof_missing
- Next unblock actions:
  - Run precise cut-boundary detection when manual VAD is confirmed, without overwriting saved exact/user cut boundaries.
  - Persist detected/exact cut boundaries through project save, autosave, and reopen.
  - Add ruler triangle handles, drag/delete interactions, magnetic snapping, and STT boundary alignment proof.
- Proof boundary:
  - Existing background cut candidate sources and snap candidate names do not complete manual-VAD-triggered precise cut detection.
  - Completion requires project persistence, ruler UI, snapping, STT alignment, and connected-iPad proof.
- Local command aids:
```bash
rg -n "VideoCutBoundary|cut_boundary|cut_exact|cut_detected|SubtitleBoundarySnapping" ios/Taption ios/TaptionTests
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet
```

## 6. `recognition-model-lifecycle-hardening`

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

## 7. `app-store-closeout`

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

## 8. `nle-project-compatibility-and-multiclip-editing`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - connected_device_multiclip_touch_proof_missing
- Next unblock actions:
  - Capture connected-device touch proof for visible multiclip controls and the top/right X clip-delete route.
- Proof boundary:
  - Local Taption package/FCPXML compatibility reports are local fixture gates.
  - LumaFusion .lfpackage and VLLO native project compatibility remain blocked undocumented formats.
  - They do not prove real Final Cut Pro import or connected-device multiclip touch interaction.
- Local command aids:
```bash
python3 ios/Scripts/write_nle_project_compatibility_report.py --repo-root . --output docs/validation_evidence/nle_project_compatibility_report_20260704.json
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet
```

## 9. `ipad-portrait-refinement-and-iphone-support`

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

## 10. `high-tier-stt1-stt2-vad-ensemble`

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

## 11. `rnnoise-audio-noise-reduction`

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
