# Taption subtitle-learning trainer

This is a Mac-local, no-network companion pipeline. It does not download a
model, run a server, or receive iPad project data. The operator supplies local
JSONL or an iPad-exported dataset manifest, plus an already-verified model
directory.

The pinned model choices are:

* `qwen3-1.7b-4bit` (default), revision
  `3b1b1768f8f8cf8351c712464f906e86c2b8269e`;
* `qwen3-4b-4bit` (high-memory), revision
  `4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25`.

Both model entries record Apache-2.0 weights and the MIT MLX runtime/code
license. The local model directory must contain a matching
`model_provenance.json`; the trainer does not infer provenance from a folder
name.

## Dataset JSONL or iPad export

Each eligible row needs `source_id`, `language`, `text` (or `target_text`),
`start`, `end`, and `human_reviewed: true`. Optional `fps`, `raw_text`,
`boundary_features`, and `target_ratio` fields feed the corresponding
artifact. Rows marked not reviewed are retained in `rejected.jsonl` as
`weak_ground_truth` and never train an artifact. The splitter assigns whole
source IDs to train/validation/test; it never splits cue rows randomly.

A row that carries edit history (dataset schema v2: `pairID`, `editCount`,
`undoCount`, `reverted`, `reviewState`, and optionally `avgLogprob`,
`sttEngine`, `editSessionSeconds`, `rejectReason`) needs `raw_text` and passes
the hard exclusions in `noise_filter.py` first: a reverted edit, no edit, a
rewrite (edit ratio above 0.6), a mixed session (more than 20 edits or 30
minutes), low Whisper confidence, text in another script, a repeated pair, and
a digits-or-symbols-only change seen once (kept as a dictionary candidate).
The reason is written to `rejected.jsonl` and counted in
`dataset_manifest.json` under `noise_filter`. The app package applies the same
rules; `noise_filter_parity_v1.json` pins both. Rows without edit history are
prepared exactly as before.

The app's edit-pair manifest (`taption.subtitle_learning_dataset.v2`) is
accepted by `prepare` and by jobs like the v1 export. Its digest covers every
field, with floating-point values written as six-decimal strings so both
sides hash the same bytes (`dataset_v2_parity_v1.json`). Pairs the app marked
rejected stay rejected, and the exclusions run again here.

The iPad Settings screen's `Export Dataset` JSON is accepted directly by
`prepare`; it is converted to the same bounded JSONL rows using the exported
frame rate and never copies or reads the source media. A missing or unknown
iPad schema fails closed.

## Commands

```bash
python3 -m tools.subtitle_learning_trainer.cli prepare \
  --input examples.jsonl --output prepared \
  --language kor --model qwen3-1.7b-4bit

python3 -m tools.subtitle_learning_trainer.cli train \
  --prepared prepared --output artifacts \
  --model qwen3-1.7b-4bit --model-dir /Models/Qwen3-1.7B-4bit \
  --adapter-dir /Exports/qwen3-kor-adapter \
  --signing-key ~/.config/taption/trainer-signing.pem

python3 -m tools.subtitle_learning_trainer.cli verify \
  --manifest artifacts/manifest.json \
  --public-key ~/.config/taption/trainer-signing-public.pem

python3 -m tools.subtitle_learning_trainer.cli package \
  --manifest artifacts/manifest.json \
  --role llm_adapter \
  --output artifacts/llm-adapter-for-ipad.json \
  --public-key ~/.config/taption/trainer-signing-public.pem
```

To train an adapter locally instead of importing one, replace `--adapter-dir`
with `--run-mlx`. The command invokes `mlx_lm.lora` with
`HF_HUB_OFFLINE=1`, `TRANSFORMERS_OFFLINE=1`, and `HF_DATASETS_OFFLINE=1`.
Before a release-signed manifest is emitted, the trainer runs MLX LM's test
mode twice over the same source-disjoint `test.jsonl`: once with the pinned
base model and once with the adapter. It records both loss/perplexity pairs and
admits the adapter only when its finite test loss is no worse than the base
model. Missing test rows, missing metrics, an evaluation error, or inconsistent
promotion metadata fails closed. Unsigned development fixtures skip this
expensive evaluation and are always marked ineligible for promotion.
The final manifest signs one canonical SHA-256 payload covering
`style_policy`, `boundary_timing`, and the `llm_adapter` descriptor. Use
`--allow-unsigned` only for local fixtures; an unsigned manifest is rejected
by default during verification. `package` verifies that manifest first and then
emits the app's `SubtitleLearningArtifactExportEnvelope`; adapter files are
stored in a deterministic ZIP payload and policy files remain canonical JSON.
The envelope also carries a `trustReceipt` (`taption.subtitle_learning_manifest_trust_receipt.v1`)
stating the Mac-side manifest verification result, model/revision, role payload
digest/size and promotion eligibility. `signature_status` is
`verified_signed` only after Mac-side OpenSSL verification; HMAC and unsigned
manifests are labeled `development_hmac` and `development_unsigned`. The iPad
still verifies the payload byte count and SHA-256 before activation; it does not
treat this receipt as a second cryptographic signature.

## Local job exchange

For a long-running Mac fit, create a job directory. It contains only the
versioned request, atomic state/checkpoint files, generated prepared data and
artifacts; the input media is referenced by path and is never copied.

```bash
python3 -m tools.subtitle_learning_trainer.cli job create \
  --input dataset.json --job-dir ./jobs/example --language kor \
  --model qwen3-1.7b-4bit --model-dir /Models/Qwen3-1.7B-4bit \
  --adapter-dir /Exports/qwen3-kor-adapter --allow-unsigned

python3 -m tools.subtitle_learning_trainer.cli job run \
  --request ./jobs/example/job_request.json
python3 -m tools.subtitle_learning_trainer.cli job cancel \
  --request ./jobs/example/job_request.json
python3 -m tools.subtitle_learning_trainer.cli job resume \
  --request ./jobs/example/job_request.json
```

`job_request.json`, `job_state.json`, `job_checkpoint.json` and the terminal
`job_receipt.json` are schema/versioned and bind the dataset ID, source
revision, pinned model, immutable input hashes and bounded training config.
`job resume` re-checks those inputs and reruns only an incomplete safe stage.
Cancellation is checked between prepare and train, before/after adapter work,
and while a local MLX subprocess is running. Signing-key paths and values are
not written to the exchange; pass the key again to `job run` or `job resume`.

The request names the worker it is meant for in `worker`: `mac_mlx` (the
default, and what a request without the field means), `kakao_gpu`, `aws_gpu`
or `ipad_local`. Nothing else in the contract differs between workers. A
process runs only its own jobs: `job run --worker <name>` refuses a request
assigned to another worker and leaves its state untouched. This tool does not
contact a remote worker; a remote runner wraps the same command.

An iPad export can train Boundary/Timing only when adjacent reviewed cues carry
both original/source timing and reviewed target timing. The fitter derives
frame/FPS features and the reviewed boundary ratio; it never substitutes a
midpoint label. Missing timing supervision fails closed with an explicit error.
