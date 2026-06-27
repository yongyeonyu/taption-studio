# NLE C83 Software Codec Approval Packet Refresh Checkpoint

Date: 2026-06-27

## Scope

- Keep the AV1/software-codec release gate open until owner/legal/release/App
  Store approvals are explicitly granted.
- Refresh the local approval packet after C79-C82 so it no longer asks for
  already-passed real-device AV1 proof.
- Preserve `release_ready=false` and `release_approval=not_granted`.

## Implementation

- `write_software_codec_release_approval_packet.py` now derives
  `owner_actions` from approval items that still need a decision.
- When `real_device_proof.status=pass` and its evidence refs validate, the
  packet keeps the proof item as passed but does not request collecting it
  again.
- Added a focused script test covering the passed-real-device-proof path.

## Local Packet

- Regenerated ignored local packet:
  `docs/validation_evidence/software_codec_release_approval_packet.json`
- Current decision-needed fields:
  - `license_notice`
  - `binary_size_review`
  - `app_store_review`
  - `release_ready_intent`
- Current real-device proof item:
  - `decision_needed=false`
  - `gate_passed=true`

## Validation

- `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
- `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
- `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`

## Still Open

- Owner/legal license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.
- Owner release-ready intent.
