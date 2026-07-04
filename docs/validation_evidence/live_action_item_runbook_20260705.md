# Taption Live Action Item Runbook

- Source evidence: `/Users/u_mo_c/Documents/taption/docs/validation_evidence/live_action_item_gates_20260705.json`
- Gate status: `blocked_external_gates`
- All local gates accounted: `true`
- Accepted count: `0` / `14`
- Safely blocked count: `14` / `14`
- Ready-for-device-proof count: `0`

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
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_physical_two_finger_slice_manual_gate.sh
```

## 2. `ipad-keyboard-spurious-popup-stuck-dismissal`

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

## 3. `video-player-canvas-resolution-aspect-fit-controls`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - video_player_canvas_resolution_aspect_fit_controls_not_implemented
- Next unblock actions:
  - Implement the video-player top-left project-wide resolution/aspect/fit menu and top-right current-video information widget.
  - Persist project-wide canvas/display settings through save, autosave, and reopen.
  - Add focused UI/model coverage for defaults and project setting persistence.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "VideoPresentationState|VideoPlayerPanelView|LightweightVideoPlayerView" ios/Taption ios/TaptionTests
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet
```

## 4. `video-player-top-right-clip-delete-and-subtitle-cleanup`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - video_player_top_right_clip_delete_not_implemented
  - clip_delete_gap_close_export_parity_proof_missing
- Next unblock actions:
  - Add the top-right current-video info widget plus adjacent destructive clip-delete X.
  - Delete the selected/current NLE clip, close the gap, shift subtitles/VAD ranges mechanically, and preserve undo/autosave safety.
  - Verify export output matches the edited timeline after deletion and gap close.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "delete.*clip|NLEMulticlip|Subtitle.*ripple|VAD" ios/Taption ios/TaptionTests
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet
```

## 5. `playhead-subtitle-preview-fluorescent-yellow-text`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - playhead_subtitle_preview_fluorescent_yellow_text_not_implemented
- Next unblock actions:
  - Render non-empty active subtitle preview text in fluorescent yellow while preserving muted empty state and widget placement guards.
  - Add focused coverage for the active subtitle preview color contract.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "subtitle preview|TimelinePlayhead" ios/Taption ios/TaptionTests
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet
```

## 6. `timeline-zoom-window-duration-setting`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - timeline_zoom_window_duration_setting_not_implemented
- Next unblock actions:
  - Add a Settings slider named Zoom Window Duration with a 5-20 second range.
  - Wire the triangle zoom widget viewport width to the persisted duration setting.
  - Add focused settings persistence and zoom-window behavior coverage.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "Zoom Window|zoom.*duration|TimelineViewport" ios/Taption ios/TaptionTests
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet
```

## 7. `nle-selected-clip-gap-snap-and-subtitle-time-ripple`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - selected_clip_gap_snap_not_implemented
  - subtitle_time_ripple_without_stt_vad_rerun_proof_missing
- Next unblock actions:
  - Implement selected left-edge double tap/drag gap-close snap through the NLE model path.
  - Shift only affected subtitle/VAD timing mechanically without rerunning STT, VAD, or Whisper.
  - Add undo/save/reopen/export parity proof for the gap-close timeline.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "gap|snap|ripple|NLEMulticlip" ios/Taption ios/TaptionTests
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet
```

## 8. `manual-vad-menu-and-explicit-speech-region-detection`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - automatic_vad_stop_policy_not_proved_current
  - manual_vad_confirmed_detection_flow_not_proved
- Next unblock actions:
  - Prove file load and clip edit paths do not automatically run VAD.
  - Run speech-region detection only after the owner opens the VAD popup and confirms.
  - Verify Whisper starts VAD first only when Recognition needs speech regions and no VAD exists.
- Proof boundary:
  - none
- Local command aids:
```bash
rg -n "VAD|speech region|Auto Caption|Whisper" ios/Taption ios/TaptionTests
python3 ios/Scripts/audit_whisper_vad_benchmark.py --repo-root . --require-no-vad-accuracy-regression
```

## 9. `recognition-model-lifecycle-hardening`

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

## 10. `app-store-closeout`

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

## 11. `nle-project-compatibility-and-multiclip-editing`

- Status: `blocked`
- Accepted: `false`
- Safely blocked: `true`
- Blocked reasons:
  - connected_device_multiclip_touch_proof_missing
- Next unblock actions:
  - Capture connected-device touch proof for visible multiclip controls and the top/right X clip-delete route.
- Proof boundary:
  - Local Taption package/FCPXML compatibility reports are local fixture gates.
  - They do not prove real Final Cut Pro import or connected-device multiclip touch interaction.
- Local command aids:
```bash
python3 ios/Scripts/write_nle_project_compatibility_report.py --repo-root . --output docs/validation_evidence/nle_project_compatibility_report_20260704.json
python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet
```

## 12. `ipad-portrait-refinement-and-iphone-support`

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

## 13. `high-tier-stt1-stt2-vad-ensemble`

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

## 14. `rnnoise-audio-noise-reduction`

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
