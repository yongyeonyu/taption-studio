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

## U2. Worker field (7.1)

- `tools/subtitle_learning_trainer/jobs.py`: `worker` in the job request
  (`mac_mlx` default, `kakao_gpu`, `aws_gpu`, `ipad_local`), published in the
  state, checkpoint and summaries. A request without the field is a Mac job.
  `run_job`/`resume_job` refuse a job assigned to another worker before any
  state is written. CLI `--worker` on `job create`, `run`, `resume`.
- No remote worker is contacted by this tool.

## U3. Noise filter, Mac trainer (4.3)

- `tools/subtitle_learning_trainer/noise_filter.py`: the hard exclusions as
  pure functions; `prepare_dataset` applies them to rows with edit history and
  records reasons. Rows without edit history produce the same output as before.
- Field added beyond the directive's 4.2 table: `editSessionSeconds`
  (optional), because 4.3 excludes sessions over 30 minutes and no listed
  field carries the duration.
- Not decided in the trainer: "proper noun only" (needs a tagger; the app
  records `rejectReason` and the trainer honours it) and 4.4 promotion (the
  app's correction accumulator owns it).
- Shared verdict fixture for the app package (U4):
  `ios/Packages/TaptionSubtitleLearningKit/Tests/TaptionSubtitleLearningKitTests/Fixtures/noise_filter_parity_v1.json`
  (synthetic sentences).
- Evidence: `python3 -m unittest tools.subtitle_learning_trainer.tests.test_jobs
  tools.subtitle_learning_trainer.tests.test_pipeline
  tools.subtitle_learning_trainer.tests.test_noise_filter` ran 28 tests, all
  passed. With the worker check and the filter call disabled, 4 of the new
  tests failed; restored, the diff hash was unchanged.

## U4. Pair schema v2 and noise filter, app package (4.2, 4.3)

- `TaptionSubtitleLearningKit`: `SubtitleLearningNoiseFilter` (pure, same
  rules, thresholds and reason strings as the trainer),
  `SubtitleLearningEditPair` (v1 fields plus the 4.2 fields, edit distance
  and ratio always derived from the text), `SubtitleLearningDatasetManifestV2`
  (runs the filter when built, keeps excluded pairs as `rejected` with a
  reason, re-runs the filter in `validate()`), `hashedProjectID` (SHA-256 of
  the project id and a per-user salt).
- Trainer: `prepare` and jobs read the v2 manifest; the digest writes floats
  as six-decimal strings on both sides.
- Unchanged: the v1 manifest, the Export Dataset button, the app target. No
  code collects pairs or calls these types from the app.
- Evidence: `swift test --package-path ios/Packages/TaptionSubtitleLearningKit`
  ran 67 tests in 9 suites, all passed (`kit-03.log`); the trainer suite ran
  33 tests, all passed. The app package validates a manifest whose digest the
  trainer computed, and both sides give the fixture's verdict for all 23 rows.
  With the filter disabled in the manifest, 2 of the new package tests failed
  (`kit-probe.log`); restored.
- Not verified: an Xcode build of the app target with the new package files
  (no app source uses them; the package builds for macOS under `swift test`).

## Remaining gates

- Units U5-U6 in `plan.md`.
- No device, relay, GPU or real-data step is part of this approval.
