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
The final manifest signs one canonical SHA-256 payload covering
`style_policy`, `boundary_timing`, and the `llm_adapter` descriptor. Use
`--allow-unsigned` only for local fixtures; an unsigned manifest is rejected
by default during verification. `package` verifies that manifest first and then
emits the app's `SubtitleLearningArtifactExportEnvelope`; adapter files are
stored in a deterministic ZIP payload and policy files remain canonical JSON.
The app still verifies the payload byte count and SHA-256 before activation.
