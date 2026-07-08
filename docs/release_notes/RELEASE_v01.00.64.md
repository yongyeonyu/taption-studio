# RELEASE v01.00.64

Release date: 2026-07-07
Phase: IOS_EDITOR_RELEASE_V01_00_64
Base branch: `main`
Immediately previous release: `v01.00.63`
Release app version: `01.00.64`
Document version: `01.00.64-ios`
App build number: `121`

## Summary

v01.00.64 carries the current editor/NLE integration checkpoint on `main` into a
new internal build. It includes the landed commercial-NLE UX source slices,
marker persistence, context-menu split-frame policy, manual VAD cut-boundary
source work, staged trim source/proof slices, Photos reopen closeout hygiene, and
retained-spine health/proof-wrapper hardening.

## Changes

- Records the owner-escalated retained render-engine / `ContentViewModel`
  structural overhaul as the top-priority two-lane program, with KPD executor
  scoping and Dex/KPD non-overlap rules.
- Keeps commercial-NLE UX candidate source slices reflected on `main`, including
  edge auto-scroll, standing snap indicator, markers/bookmarks, delete-only
  ripple, shortcut help, editor-row context actions, and page-jump follow policy.
- Preserves the F7 split-frame policy for segment context menus and the staged
  NLE clip trim source path while leaving the remaining physical drag/commit
  proof separate.
- Hardens retained-spine clock/host health diagnostics and the retained-engine
  proof-wrapper log collection path.

## Validation

- KPD full current-HEAD code review completed with 수정채택 and no
  release-blocking findings:
  `docs/archive_legacy/handoff_packets_20260708/20260707T070506Z-cpd-current-main-head-full-review-before-release.md`.
- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.64`.
- `git diff --check` passed.
- Focused retained/version/source script tests passed:
  `python3 -m unittest ios/Scripts/test_run_nle_retained_engine_playhead_probe.py
  ios/Scripts/test_analyze_nle_perceived_delay.py`.
- Focused release/account/live-gate/matrix script tests passed:
  `python3 -m unittest ios/Scripts/test_audit_app_store_connect_account_probe.py
  ios/Scripts/test_write_app_store_text_submission_packet.py
  ios/Scripts/test_audit_live_action_item_gates.py
  ios/Scripts/test_audit_nle_validation_matrix.py`.
- Full script discovery passed: `python3 -m unittest discover ios/Scripts -p
  'test_*.py'` (`690 tests`).
- Focused simulator tests passed:
  `TaptionTests/TimelineRenderSpineTests` and
  `TaptionTests/NLEClipTrimStagedInteractionPolicyTests`.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption
  -destination 'generic/platform=iOS' COMPILER_INDEX_STORE_ENABLE=NO build
  -quiet`.
- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.64-121.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.64-121/Taption.ipa`.
- Software codec release gate passed:
  `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .
  --require-release-ready`.
- App Store Connect account probe for build `121` is safely blocked for
  account-side metadata, not stale:
  `python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root .
  --require-blocked`.

## Release Delivery

- TestFlight upload passed. App Store Connect processing returned `VALID` /
  `INTERNAL_ONLY` for build `121`; delivery UUID
  `18992a06-fe29-4f75-8ad4-b54335018996`.
- App Store Text download for `01.00.64` returned the expected account-side
  missing-version-text blocker; metadata/privacy/screenshots/review
  notes/pricing remain account-side closeout work.
- IPA size: `27.4MB`; app bundle `43.8MB`; archive `101.8MB`; executable
  `42.8MB`; IPA sha256
  `ef378f6b4d1ee3c4f5cade5d1d99b432e74eae6991d6556bcfe15993ef1016e3`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.64_121.json`.

## Next Owner

Connected-iPad behavior proof for retained-engine slice-1, full staged trim
drag/commit, and project-open perceived speed remains separate from this release
delivery proof.
