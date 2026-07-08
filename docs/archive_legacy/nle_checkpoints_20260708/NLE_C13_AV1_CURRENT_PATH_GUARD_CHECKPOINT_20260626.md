# NLE C13 AV1 Current Path Guard Checkpoint - 2026-06-26

## Summary

This checkpoint removes stale direct-original-AV1 wording from the active lesson
surface and adds an audit guard for the current AV1 editor path:

AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing.

Direct original-AV1 editor playback remains a separate future gate.

## Change

- Renamed the stale burned-subtitle export-policy test from direct playback
  wording to export compatibility wording.
- Updated `docs/planning_queue/lesson_n_learned.md` so old SwiftVLC/direct-original-AV1 notes
  are clearly retired or future-gated.
- Added `ios/Scripts/audit_av1_current_path.py`.
- Added `ios/Scripts/test_audit_av1_current_path.py`.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/audit_av1_current_path.py ios/Scripts/test_audit_av1_current_path.py`
- Focused audit tests:
  `python3 ios/Scripts/test_audit_av1_current_path.py`
- Live audit:
  `python3 ios/Scripts/audit_av1_current_path.py --repo-root .`

## Proof Boundary

This checkpoint is wording and non-device owner-flow proof. It does not prove
long-media AV1 performance, thermal behavior, real-device conversion behavior,
or software-codec release readiness.
