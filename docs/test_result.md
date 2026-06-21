# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은
`Reports/Logs/`, `Reports/Snapshots/`, `docs/releases/`, git history에 맡긴다.

## Current Verification Snapshot

- date: `2026-06-22`
- branch: `codex/rollback-build46-20260621`
- release target: `01.00.13 build 48 edit-mode stabilization`
- release commit: `735c5198d Release 01.00.13 edit mode stabilization`
- release tag: `v01.00.13`
- TestFlight result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 48`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`
- TestFlight delivery UUID: `034eef49-6841-438d-812a-4cd3992e41b0`
- device proof: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` install / launch succeeded

## Focused Proof Already Collected

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
- focused simulator unit slice passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- connected iPad install / launch passed:
  `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
- TestFlight archive / export / upload passed:
  `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.13-48.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.13-48.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.13-48" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.13-48/Taption.ipa" Scripts/upload_testflight.sh`

## Behavior Coverage

- edit-mode keyboard/focus retention:
  - preserves timeline text-editing ownership while playhead-driven subtitle selection changes
  - suppresses playback-driven inline text focus acquisition while video is playing
  - restores edit focus after playback stops through the deferred restoration path
- playhead and editor sync:
  - playhead navigation reconciles selected subtitle, active subtitle, and editing target
  - highlighted subtitle and editing cursor are expected to follow the playhead target together
- overwrite / merge popup:
  - popup placement stays in the root editor overlay and clamps above the software keyboard
  - popup action paths preserve edit-mode session ownership instead of forcing `.normal`
- app icon:
  - live app-icon catalog uses the selected flat 2D capsule stack with dark blue-black background and solid capsule outlines

## Device / Runtime Notes

- Build/install/launch proof is not behavior proof. Any new user repro for keyboard hide, overwrite popup, playback hitch, or playhead/editor sync must be checked against the latest direct iPad automation/input logs.
- Source of truth for new iPad interaction bugs:
  1. newest `ios/Reports/Automation/*-input.jsonl`
  2. newest `ios/Reports/Automation/*-latest.jsonl`
  3. attached screenshot or screen recording timestamp
  4. only then simulator or unit-test reproduction

## Historical Pointers

- Detailed `01.00.13` release note: `docs/releases/RELEASE_v01.00.13.md`
- Previous stable reference: `01.00.11 (46)` / TestFlight build 46, archived in `docs/releases/RELEASE_v01.00.11.md` and git history.
- Older focused proof is intentionally not repeated here to keep this file useful as a current verification snapshot.
