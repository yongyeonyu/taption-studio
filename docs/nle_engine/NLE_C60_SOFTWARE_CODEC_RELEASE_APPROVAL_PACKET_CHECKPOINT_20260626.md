# NLE C60 Software Codec Release Approval Packet Checkpoint

## Scope

- Complete NLE Transition lane.
- Add a machine-readable approval packet for the software-codec release gate.
- Preserve the active rule that SwiftVLC/libVLC/AV1 support is not release-ready
  until owner/legal, release-size, App Store review-risk, and current real-device
  proof are explicitly closed.

## Change

- Added `ios/Scripts/write_software_codec_release_approval_packet.py`.
  - Writes `docs/validation_evidence/software_codec_release_approval_packet.json`.
  - The packet output is intentionally ignored by git because it contains
    `generated_at`, `current_git_sha`, and latest real-device manifest facts;
    regenerate it for the current `HEAD` before using it for approval review.
  - Embeds the canonical `audit_software_codec_release_gate.py` output.
  - Records `packet_status=generated`, `release_gate_status=open`,
    `release_ready=false`, and `release_approval=not_granted`.
  - Lists decision-needed fields from failed audit gates, not raw status strings.
  - Records evidence-file size, SHA-256, JSON load status, and proof-boundary
    facts for the release gate, software-codec observations, binary-size
    observations, and latest real-device manifest.
- Added `ios/Scripts/test_write_software_codec_release_approval_packet.py`.
  - Proves packet generation does not mutate
    `docs/validation_evidence/software_codec_release_gate.json`.
  - Proves approved-looking statuses with invalid evidence refs still remain
    decision-needed.
  - Proves unavailable or missing real-device manifests remain non-proof.
  - Proves stale/malformed binary-size evidence is surfaced instead of silently
    becoming approval.
- Classified Beauvoir's C60 read-only review as `수정채택` and added Beauvoir to
  the structured agent-output classification audit.

## Current Packet Summary

- Locally generated `docs/validation_evidence/software_codec_release_approval_packet.json`
  - `packet_status=generated`
  - `release_gate_status=open`
  - `release_ready=false`
  - `release_approval=not_granted`
  - `decision_needed_fields`:
    - `license_notice`
    - `binary_size_review`
    - `app_store_review`
    - `real_device_proof`
    - `release_ready_intent`
- Latest real-device manifest recorded in the packet is current to `HEAD`, but:
  - `status=unavailable`
  - `is_real_device_proof=false`
  - `latest_log=null`
  - therefore it is absence/currentness evidence only, not iPad behavior proof.

## Validation

- `python3 -m py_compile ios/Scripts/write_software_codec_release_approval_packet.py ios/Scripts/test_write_software_codec_release_approval_packet.py`
- `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
- `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
- `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`

## Proof Boundary

- C60 is approval-prep evidence, not approval.
- C60 does not close legal/license review.
- C60 does not close binary-size release review.
- C60 does not close App Store review-risk approval.
- C60 does not close current connected-iPad AV1 playback/export proof.
- C60 does not change `release_ready_intent`; the software-codec release gate
  remains `open`.
