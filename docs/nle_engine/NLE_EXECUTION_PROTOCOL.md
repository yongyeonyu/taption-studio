# NLE Execution Protocol

Compact execution protocol. Full historical text is archived at
`docs/archive_legacy/live_doc_full_snapshots_20260628/NLE_EXECUTION_PROTOCOL_full.md`.

## Long-Running Operation Guard

- For long NLE runs, start a sleep guard such as `caffeinate` before broad
  validation.
- Keep checkpoints small enough to validate and commit independently.
- Stop and reassess after repeated failures instead of continuing a blind loop.

## C0 Required Agent Set

- Architecture / state ownership review.
- QA / false-confidence review.
- Playback/render hot-path review.
- Device/log proof review.
- Dex remains final implementer, verifier, and reporter.

## Required Rehearsal Commands

- `run_nle_timeline_playback_rehearsal.sh`
- `run_av1_hevc_rehearsal.sh`

## Playback Rules

- AVPlayer observer cadence follows source FPS; do not overdrive AVPlayer to
  fake 120Hz.
- Timeline visual cadence can target 120Hz through render/overlay ownership.
- Keep `AVPlayer observer cadence` and display cadence separated in proof logs.

## Software Codec Rule

- The software-codec release gate must remain explicit. AV1 release path is
  compatibility transcode to HEVC, then native AVPlayer editing.
- Do not describe that path as direct original-AV1 editor playback.

## Live Queue

- All executable NLE work lives in `docs/planning_queue/ACTION_ITEMS.md`.
- This protocol is only the execution guardrail.
