"""Pinned local model catalog for the Mac companion trainer.

The trainer never resolves a model from the network. The model directory is
supplied by the operator and must contain a matching ``model_provenance.json``
receipt before an adapter can be trained or imported.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class ModelSpec:
    id: str
    display_name: str
    repository: str
    upstream_repository: str
    revision: str
    model_license: str
    code_license: str
    runtime: str
    mlx_swift_version: str
    mlx_swift_lm_version: str
    minimum_physical_memory_gib: int


MODEL_CATALOG = {
    "qwen3-1.7b-4bit": ModelSpec(
        id="qwen3-1.7b-4bit",
        display_name="Qwen3 1.7B 4-bit",
        repository="mlx-community/Qwen3-1.7B-4bit",
        upstream_repository="Qwen/Qwen3-1.7B",
        revision="3b1b1768f8f8cf8351c712464f906e86c2b8269e",
        model_license="Apache-2.0",
        code_license="MIT",
        runtime="MLX LM LoRA/PEFT",
        mlx_swift_version="0.31.6",
        mlx_swift_lm_version="3.31.4",
        minimum_physical_memory_gib=4,
    ),
    "qwen3-4b-4bit": ModelSpec(
        id="qwen3-4b-4bit",
        display_name="Qwen3 4B 4-bit",
        repository="mlx-community/Qwen3-4B-4bit",
        upstream_repository="Qwen/Qwen3-4B",
        revision="4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25",
        model_license="Apache-2.0",
        code_license="MIT",
        runtime="MLX LM LoRA/PEFT",
        mlx_swift_version="0.31.6",
        mlx_swift_lm_version="3.31.4",
        minimum_physical_memory_gib=8,
    ),
}

DEFAULT_MODEL_ID = "qwen3-1.7b-4bit"


def model_spec(model_id: str) -> ModelSpec:
    try:
        return MODEL_CATALOG[model_id.strip().lower()]
    except KeyError as exc:
        choices = ", ".join(sorted(MODEL_CATALOG))
        raise ValueError(f"unknown model {model_id!r}; choose one of {choices}") from exc
