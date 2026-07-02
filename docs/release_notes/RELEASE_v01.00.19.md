# RELEASE v01.00.19

Release date: 2026-06-28
Phase: IOS_EDITOR_RELEASE_V01_00_19
Base branch: `main`
Immediately previous release: `v01.00.18`
Release app version: `01.00.19`
Document version: `01.00.19-ios`
TestFlight build number: `75`

## Summary

v01.00.19 packages the documentation reorganization, live action queue
consolidation, and Debug/Beta-only real-device validation harness. It keeps the
public release surface unchanged while improving the way Dex/Jammini handoff
assets, NLE checkpoints, STT references, validation evidence, and release notes
are grouped under `docs/`.

## Highlights

- Reorganized development documents into focused folders:
  - `docs/planning_queue/`
  - `docs/nle_engine/`
  - `docs/speech_stt/`
  - `docs/real_device_testing/`
  - `docs/agent_communication/`
  - `docs/quality_validation/`
  - `docs/validation_evidence/`
  - `docs/release_notes/`
- Consolidated completed NLE/Whisper/STT/AV1 proof into
  `docs/planning_queue/complete_action_item.md`.
- Kept `docs/planning_queue/ACTION_ITEMS.md` as the live execution queue only.
- Archived root-level `implementation_plan.md`, `ORIGINAL_REQUEST.md`, and
  `ios/ORIGINAL_REQUEST.md` under `docs/archive_legacy/root_docs_20260628/`.
- Added Debug/Beta real-device validation entry points for basic and full
  validation flows.
- Added internal-only idle-timer protection so Debug/Beta validation can keep
  the device awake while public release builds follow device settings.
- Updated beta validation probes for video info and edit-mode focus so logs can
  distinguish subtitle-editor focus from timeline-segment editing.

## Validation

- `git diff --check`
- `docs/agent_communication/scripts/jammini_watchdog.sh --status`
- `ios/Scripts/check_agent_harness.sh`
- `python3 ios/Scripts/test_audit_av1_current_path.py`
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`
- `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.19-75.xcarchive" Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.19-75.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.19-75" Scripts/export_testflight_ipa.sh`
- `python3 ios/Scripts/write_release_binary_size_observations.py --repo-root . --ipa ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa --archive ios/Reports/Archives/Taption-01.00.19-75.xcarchive`

## TestFlight

- Archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `7919fed2-fa94-433b-8ee8-44d4b6384376`

## Notes

- The new real-device validation runner is Debug/Beta-only. It must not be
  treated as App Store release behavior.
- TestFlight upload proof is package/delivery proof only. It is not a substitute
  for current connected-iPad behavior proof.
- At v01.00.19 release time, the generic build still emitted one StoreKit
  migration warning for receipt-based internal-channel detection. This was a
  post-release cleanup item and was resolved in the 2026-07-02
  `AppEnvironment` channel resolver cleanup.
