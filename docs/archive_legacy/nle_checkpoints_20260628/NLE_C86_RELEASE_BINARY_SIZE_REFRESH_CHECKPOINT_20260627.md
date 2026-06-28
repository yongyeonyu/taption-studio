# NLE C86 Release Binary Size Refresh Checkpoint

Date: 2026-06-27

## Scope

- Refreshed software-codec release binary-size evidence against the current
  `01.00.18 (74)` archive/export artifacts.
- This checkpoint does not approve release readiness, legal/license status,
  binary-size acceptability, or App Store review risk.

## Evidence

- `docs/validation_evidence/release_binary_size_observations.json`
- Selected archive: `ios/Reports/Archives/Taption-01.00.18-74.xcarchive`
- Selected IPA: `ios/Reports/TestFlightExport/01.00.18-74/Taption.ipa`
- Project/artifact match: `true`
- IPA size: `24.7MB`
- Archive size: `83.0MB`
- App bundle size: `42.7MB`

## Gate Status

- `real_device_proof_pass=true`
- `app_help_notice_present=true`
- `license_notice_approved=false`
- `binary_size_review_approved=false`
- `app_store_review_approved=false`
- `release_ready_intent_true=false`

## Validation

- `python3 ios/Scripts/write_release_binary_size_observations.py --repo-root . --ipa ios/Reports/TestFlightExport/01.00.18-74/Taption.ipa --archive ios/Reports/Archives/Taption-01.00.18-74.xcarchive`
- `python3 -m json.tool docs/validation_evidence/release_binary_size_observations.json >/dev/null`
- `python3 -m json.tool docs/validation_evidence/software_codec_release_gate.json >/dev/null`
- `python3 ios/Scripts/test_write_release_binary_size_observations.py`
- `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
- `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
- `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`

## Next Action

Owner approval is still required for license notice, binary-size review,
App Store review-risk, and final release-ready intent.
