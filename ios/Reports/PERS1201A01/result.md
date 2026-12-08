# PERS1201A01: personalization pipeline, stages 0-1

Directive: `pickle-bridge/inbox/2026-12-01-pers1201a01-personalization-pipeline.md`.
Owner approval 2026-12-08: "0~1단계 착수". Plan: `plan.md`.

## U1. Model table gate (stage 0, G1)

- Cause: the base-model rows are written in three files of this repository
  and nothing compared them. The app accepts an adapter only on an exact
  match of base model id, revision and MLX versions.
- Solution: `ios/Scripts/audit_subtitle_learning_model_table.py` treats the
  admission matrix as the reference and fails when the trainer catalog, the
  app descriptors, the app artifact manifests or the pinned MLX package
  versions differ. Wired into `testflight_preflight.sh` (gate
  `learning_model_table`). No app code changed.
- Evidence: `python3 ios/Scripts/test_audit_subtitle_learning_model_table.py`
  ran 10 tests, all passed; each failing case edits one copied source and
  expects the named gate. The audit passes on current sources.
- Not closed here: the Mac studio default base model lives in
  `Ai-Subtitle-Studio`; the needed change is written in the directive reply.

## Remaining gates

- Units U2-U6 in `plan.md`.
- No device, relay, GPU or real-data step is part of this approval.
