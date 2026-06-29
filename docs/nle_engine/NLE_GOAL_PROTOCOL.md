# NLE Goal Protocol

Compact goal protocol. Full historical text is archived at
`docs/archive_legacy/live_doc_full_snapshots_20260628/NLE_GOAL_PROTOCOL_full.md`.

## NLE_TARGET_RUN

Complete Taption's NLE-class internal structure while keeping owner-requested
UI/UX changes separate from internal owner rewrites.

## GOAL_PACKET

Every large NLE run must state:

- lane owner and allowed files.
- forbidden files.
- expected proof.
- rollback path.
- connected-device proof requirement when the symptom is iPad-only.

## Agent Creation Protocol

- Use bounded review/research lanes only.
- Jammini and subagents provide support artifacts, not final source truth.
- Dex classifies every artifact as `채택`, `수정채택`, `보류`, or `폐기`.

## Non-Negotiables

- Preserve 120Hz visual cadence on supported iPads.
- Preserve unrelated interaction behavior outside owner-requested UI/UX changes.
- Keep AVPlayer observer cadence tied to source FPS.
- Keep `MediaCodecRouteOwner` as the codec route seam.

## Completion Rule

- Completion requires code proof, focused tests, and current device/log proof
  where applicable.
- TestFlight upload or install/launch proof is not behavior proof.
- All remaining live work is tracked in `docs/planning_queue/ACTION_ITEMS.md`.
