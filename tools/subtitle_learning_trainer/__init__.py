"""Offline Taption subtitle-learning preparation and training tools."""

from .catalog import DEFAULT_MODEL_ID, MODEL_CATALOG, ModelSpec, model_spec
from .pipeline import (
    TrainerError,
    build_manifest,
    fit_boundary_timing,
    fit_style_policy,
    prepare_dataset,
    train_pipeline,
    verify_manifest,
)

__all__ = [
    "DEFAULT_MODEL_ID",
    "MODEL_CATALOG",
    "ModelSpec",
    "TrainerError",
    "build_manifest",
    "fit_boundary_timing",
    "fit_style_policy",
    "model_spec",
    "prepare_dataset",
    "train_pipeline",
    "verify_manifest",
]
