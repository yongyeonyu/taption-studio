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

## U5. Key hierarchy and encryption (section 6)

- `ios/Taption/Core/Release/Security/`: `PersonalizationKeyVault` (PIN to
  KEK by PBKDF2-HMAC-SHA256 at 600,000 iterations, AES-256-GCM wrap of a
  random master key, second wrap under the recovery key by HKDF with its own
  salt, PIN change and reset as re-wraps, wrong-PIN counter with delay from
  the fifth and lock at the tenth), `PersonalizationRecoveryKey` (32 bytes,
  Crockford Base32), `PersonalizationEnvelopeCrypto` (AES-256-GCM per file,
  fresh nonce, user/kind/id as authenticated data),
  `PersonalizationKeyVaultStore` (the one record file).
- System APIs only: CryptoKit, CommonCrypto, Security. Argon2id is not in
  them, so the directive's stated alternative is used and the KDF is written
  into the record.
- Differences from the directive, on purpose: the recovery key shows as 52
  Base32 characters, not 26 (26 characters hold 16 bytes, not 32).
- Not built: a Secure Enclave wrap on top of the PIN wrap (design record
  risk 7), biometric gate, any screen, any caller. The delay uses the wall
  clock, so setting the device clock forward skips a delay; the lock at ten
  does not depend on the clock.
- Evidence: `unit-01` on the `claude-ipad` simulator, 35 tests in 5 suites
  passed, the 13 `PersonalizationKeyVaultTests` among them. `probe-01` with
  the PIN lock and the file-identity binding disabled failed 4 of them;
  restored. Test PINs and keys are random per run; none is in a file.

## U6. Delegation envelope (6.3)

- `PersonalizationDelegationSeal`: one-time job key, payload under AES-256-GCM
  bound to the job id, job key sealed to the worker public key with HPKE
  (X25519, HKDF-SHA256, ChaCha20-Poly1305; the suite is named in the
  envelope), one-time reply key authenticated with the job key so a relay
  cannot swap it, reply opened only for its job. Payload limit 4 MiB (4.2).
- Format only: no transport, no caller, no worker key in the repository.
- Choice made here: HPKE (RFC 9180) from CryptoKit rather than a hand-built
  ECDH composition. The worker side must use the same suite; the tests play
  the worker with the same system primitives.
- Evidence: `unit-03`, 41 tests in 6 suites passed, 6 of them
  `PersonalizationDelegationSealTests`. `unit-02` had crashed in one of them:
  the test flipped index 0 of a ciphertext whose storage did not start at 0;
  the test now uses `startIndex` and the envelope stores rebased copies.
  `probe-02` with the reply's job binding disabled failed that test; restored.

## Remaining gates

- Stages 0-1 of the directive are in source. All of it is off: no screen, no
  automatic collection, no transfer.
- Outside this repository: the Mac studio default base model
  (`Ai-Subtitle-Studio`), written in the directive reply.
- The owner's word, not part of this approval: relay deployment and secrets,
  GPU or credit use, sending real pairs, review submission, turning automatic
  collection on, physical-device proof.
- Open for a later stage: Secure Enclave wrap over the PIN wrap, the proper
  noun tagger that writes `rejectReason`, 4.4 promotion in the correction
  accumulator, pinning a worker public key.
