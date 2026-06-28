# NLE C87 Software Codec Owner Decision Packet

Date: 2026-06-27

## Purpose

This packet is the tracked owner-review surface for the remaining
software-codec / AV1 release gate. It does not grant approval.

## Current Gate Result

- Gate audit status: `open`
- Release ready: `false`
- Runtime dependency present: `true`
- Passed gates:
  - `real_device_proof_pass=true`
  - `app_help_notice_present=true`
- Open gates:
  - `license_notice_approved=false`
  - `binary_size_review_approved=false`
  - `app_store_review_approved=false`
  - `release_ready_intent_true=false`

## Evidence To Review

- License / notice evidence:
  - `docs/validation_evidence/software_codec_release_observations.json`
  - `ios/Taption/Core/Common/Help/HelpContent.swift`
  - Observed app Help notice mentions AV1 compatibility conversion,
    SwiftVLC, and libVLC.
  - Observed SwiftVLC pin: `SwiftVLC 0.10.0`,
    revision `9065ad6338ddd2d689bf6220b45e90ab4695b3a8`.
  - This is dependency observation evidence only; it is not legal approval.
- Binary-size evidence:
  - `docs/validation_evidence/release_binary_size_observations.json`
  - Current artifact: `01.00.18 (74)`
  - IPA: `24.7MB`
  - Archive: `83.0MB`
  - App bundle: `42.7MB`
  - `selected_artifact_matches_current_project_version=true`
- Real-device proof:
  - `docs/validation_evidence/software_codec_av1_real_device_route_proof.json`
  - `docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json`
  - `docs/validation_evidence/software_codec_av1_90s_soak_proof.json`
  - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`

## Owner Decisions Needed

1. License notice:
   - Decide whether the observed Help notice and dependency/license evidence
     are acceptable for the release candidate.
   - Approval field:
     `docs/validation_evidence/software_codec_release_gate.json`
     `license_notice.status=approved`
2. Binary-size review:
   - Decide whether the `01.00.18 (74)` IPA/archive/app bundle sizes are
     acceptable for the release candidate.
   - Approval field:
     `docs/validation_evidence/software_codec_release_gate.json`
     `binary_size_review.status=approved`
3. App Store review-risk:
   - Decide whether bundled software-codec runtime dependency risk is
     acceptable for App Store review.
   - Approval field:
     `docs/validation_evidence/software_codec_release_gate.json`
     `app_store_review.status=approved`
4. Release-ready intent:
   - Set only after the three approvals above are accepted.
   - Approval field:
     `docs/validation_evidence/software_codec_release_gate.json`
     `release_ready_intent=true`

## Validation Commands

- `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
- `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`
- `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
- `python3 ios/Scripts/test_audit_software_codec_release_gate.py`

## Boundary

This packet is approval preparation only. It must not be treated as legal
approval, binary-size approval, App Store review-risk approval, or release-ready
intent.
