"""Bounded, file-based exchange for local subtitle-learning jobs.

The exchange is deliberately boring: one request, one state, one checkpoint,
and one terminal receipt in a job directory.  All publications use the
pipeline's atomic JSON writer.  Paths and hashes are exchanged, never media
or secret material.
"""

from __future__ import annotations

import shutil
import time
import uuid
from pathlib import Path
from typing import Any

from .catalog import DEFAULT_MODEL_ID, model_spec
from .pipeline import (
    DATASET_SCHEMA,
    IOS_DATASET_SCHEMA,
    IOS_DATASET_SCHEMA_V2,
    MANIFEST_SCHEMA,
    TrainerCancelled,
    TrainerError,
    _canonical_json,
    _load_model_provenance,
    _read_json,
    _sha256_bytes,
    _sha256_file,
    _write_json,
    _adapter_files,
    prepare_dataset,
    train_pipeline,
)


JOB_PROTOCOL_VERSION = 1
JOB_REQUEST_SCHEMA = "taption.subtitle_learning_trainer.job_request.v1"
JOB_STATE_SCHEMA = "taption.subtitle_learning_trainer.job_state.v1"
JOB_CHECKPOINT_SCHEMA = "taption.subtitle_learning_trainer.job_checkpoint.v1"
JOB_RECEIPT_SCHEMA = "taption.subtitle_learning_trainer.job_receipt.v1"
JOB_REQUEST_FILE = "job_request.json"
JOB_STATE_FILE = "job_state.json"
JOB_CHECKPOINT_FILE = "job_checkpoint.json"
JOB_RECEIPT_FILE = "job_receipt.json"
CANCEL_MARKER_FILE = "cancel.marker"
_DATASET_NAMESPACE = uuid.NAMESPACE_URL
_MAX_ITERATIONS = 1_000_000
_MAX_BATCH_SIZE = 1024
_MAX_SAMPLE_COUNT = 50_000
# PERS1201A01 7.1: the one field that says which worker a job is meant for.
# Everything else in the request is the same for every worker. This tool runs
# a job only as the worker it was started as; it never reaches a remote one.
JOB_WORKERS = ("mac_mlx", "kakao_gpu", "aws_gpu", "ipad_local")
DEFAULT_JOB_WORKER = "mac_mlx"


def _path(value: Path | str) -> Path:
    return Path(value).expanduser().resolve()


def _uuid_string(value: Any, field: str) -> str:
    text = str(value or "").strip()
    try:
        parsed = uuid.UUID(text)
    except (ValueError, AttributeError) as exc:
        raise TrainerError(f"{field} must be a UUID") from exc
    return str(parsed)


def _directory_sha256(path: Path) -> str:
    if not path.is_dir() or path.is_symlink():
        raise TrainerError(f"directory is not a regular local directory: {path}")
    entries: list[dict[str, Any]] = []
    for child in sorted(path.rglob("*")):
        if child.is_symlink():
            raise TrainerError(f"symbolic links are not allowed in job inputs: {child}")
        if child.is_file():
            entries.append(
                {
                    "path": child.relative_to(path).as_posix(),
                    "size": child.stat().st_size,
                    "sha256": _sha256_file(child),
                }
            )
    return _sha256_bytes(_canonical_json(entries))


def _dataset_identity(input_path: Path, language: str) -> dict[str, Any]:
    if input_path.suffix.lower() == ".json":
        manifest = _read_json(input_path)
        if manifest.get("schemaVersion") not in {IOS_DATASET_SCHEMA, IOS_DATASET_SCHEMA_V2}:
            raise TrainerError(f"unsupported JSON dataset schema: {input_path}")
        manifest_language = str(manifest.get("language") or "").strip().lower()
        if manifest_language != language:
            raise TrainerError(
                f"language mismatch: expected {language}, got {manifest_language or 'missing'}"
            )
        return {
            "dataset_id": _uuid_string(manifest.get("datasetID"), "datasetID"),
            "source_revision": manifest.get("sourceRevision"),
            "input_schema": manifest["schemaVersion"],
        }
    digest = _sha256_file(input_path)
    return {
        "dataset_id": str(uuid.uuid5(_DATASET_NAMESPACE, f"{DATASET_SCHEMA}:{digest}")),
        "source_revision": 0,
        "input_schema": DATASET_SCHEMA,
    }


def _worker(value: Any) -> str:
    """A request written before the field existed is a Mac job."""
    if value is None:
        return DEFAULT_JOB_WORKER
    if not isinstance(value, str) or value not in JOB_WORKERS:
        raise TrainerError("job request worker is invalid")
    return value


def _config_digest(config: dict[str, Any]) -> str:
    return _sha256_bytes(_canonical_json(config))


def _validate_config(config: dict[str, Any]) -> None:
    if not isinstance(config, dict):
        raise TrainerError("job request config is missing")
    iterations = config.get("iterations", 100)
    batch_size = config.get("batch_size", 1)
    for field, value, upper in (
        ("iterations", iterations, _MAX_ITERATIONS),
        ("batch_size", batch_size, _MAX_BATCH_SIZE),
    ):
        if isinstance(value, bool) or not isinstance(value, int) or not 1 <= value <= upper:
            raise TrainerError(f"job config {field} is outside its bounded range")
    for field in ("minimum_style_samples", "minimum_boundary_samples"):
        value = config.get(field)
        if (
            isinstance(value, bool)
            or not isinstance(value, int)
            or not 1 <= value <= _MAX_SAMPLE_COUNT
        ):
            raise TrainerError(f"job config {field} is invalid")
    if config.get("adapter_mode") not in {"directory", "mlx"}:
        raise TrainerError("job config adapter_mode is invalid")
    if config.get("signing_mode") not in {"key", "required", "unsigned"}:
        raise TrainerError("job config signing_mode is invalid")
    if not isinstance(config.get("allow_unsigned"), bool):
        raise TrainerError("job config allow_unsigned is invalid")


def _request_from_path(request_path: Path) -> dict[str, Any]:
    request = _read_json(request_path)
    if not isinstance(request, dict):
        raise TrainerError("job request is not an object")
    if request.get("schema") != JOB_REQUEST_SCHEMA:
        raise TrainerError("unsupported job request schema")
    if request.get("version") != JOB_PROTOCOL_VERSION:
        raise TrainerError("unsupported job request version")
    _uuid_string(request.get("job_id"), "job_id")
    _uuid_string(request.get("dataset_id"), "dataset_id")
    source_revision = request.get("source_revision")
    if isinstance(source_revision, bool) or not isinstance(source_revision, int) or source_revision < 0:
        raise TrainerError("job request source_revision is invalid")
    model = request.get("model")
    if not isinstance(model, dict):
        raise TrainerError("job request model is missing")
    try:
        spec = model_spec(str(model.get("id") or ""))
    except ValueError as exc:
        raise TrainerError(str(exc)) from exc
    if model.get("revision") != spec.revision:
        raise TrainerError("job request model revision is not pinned")
    _worker(request.get("worker"))
    _validate_config(request.get("config"))
    if request.get("config_sha256") != _config_digest(request["config"]):
        raise TrainerError("job request config digest mismatch")
    paths = request.get("paths")
    immutable = request.get("immutable")
    if not isinstance(paths, dict) or not isinstance(immutable, dict):
        raise TrainerError("job request paths or immutable inputs are missing")
    for field in ("job_dir", "input", "model_dir", "prepared_dir", "output_dir", "cancel_marker"):
        if not str(paths.get(field) or "").strip():
            raise TrainerError(f"job request path is missing: {field}")
    request_root = request_path.parent.resolve()
    for field in ("job_dir", "prepared_dir", "output_dir", "cancel_marker"):
        candidate = _path(paths[field])
        try:
            candidate.relative_to(request_root)
        except ValueError as exc:
            raise TrainerError(f"job request path escapes its job directory: {field}") from exc
    for field in ("input_sha256", "model_provenance_sha256", "model_tree_sha256"):
        digest = str(immutable.get(field) or "")
        if len(digest) != 64 or any(character not in "0123456789abcdef" for character in digest):
            raise TrainerError(f"job request immutable digest is invalid: {field}")
    if request["config"].get("adapter_mode") == "directory":
        digest = str(immutable.get("adapter_tree_sha256") or "")
        if len(digest) != 64 or any(character not in "0123456789abcdef" for character in digest):
            raise TrainerError("job request adapter digest is invalid")
        if not str(paths.get("adapter_dir") or "").strip():
            raise TrainerError("job request adapter_dir is missing")
    return request


class _JobStore:
    def __init__(self, request_path: Path):
        self.request_path = _path(request_path)
        self.request = _request_from_path(self.request_path)
        self.root = self.request_path.parent
        request_root = _path(self.request["paths"]["job_dir"])
        if request_root != self.root:
            raise TrainerError("job request directory does not match its file location")
        self.state_path = self.root / JOB_STATE_FILE
        self.checkpoint_path = self.root / JOB_CHECKPOINT_FILE
        self.receipt_path = self.root / JOB_RECEIPT_FILE
        self.cancel_path = _path(self.request["paths"]["cancel_marker"])
        if self.state_path.is_file() and not self.state_path.is_symlink():
            try:
                existing_state = _read_json(self.state_path)
            except TrainerError:
                existing_state = None
            if (
                isinstance(existing_state, dict)
                and existing_state.get("request_sha256")
                and existing_state["request_sha256"] != self.request_sha256
            ):
                raise TrainerError("job request changed after publication")

    @property
    def request_sha256(self) -> str:
        return _sha256_file(self.request_path)

    def state(self) -> dict[str, Any] | None:
        if not self.state_path.is_file() or self.state_path.is_symlink():
            return None
        try:
            value = _read_json(self.state_path)
        except TrainerError:
            return None
        if (
            not isinstance(value, dict)
            or value.get("schema") != JOB_STATE_SCHEMA
            or value.get("version") != JOB_PROTOCOL_VERSION
            or value.get("job_id") != self.request["job_id"]
            or value.get("request_sha256") != self.request_sha256
        ):
            return None
        return value

    def publish(
        self,
        status: str,
        phase: str,
        completed_stages: list[str],
        failure_code: str | None = None,
    ) -> dict[str, Any]:
        previous = self.state() or {}
        generation = int(previous.get("generation", 0)) + 1
        checkpoint = {
            "schema": JOB_CHECKPOINT_SCHEMA,
            "version": JOB_PROTOCOL_VERSION,
            "generation": generation,
            "job_id": self.request["job_id"],
            "dataset_id": self.request["dataset_id"],
            "source_revision": self.request["source_revision"],
            "model": self.request["model"],
            "worker": _worker(self.request.get("worker")),
            "config_sha256": self.request["config_sha256"],
            "completed_stages": sorted(set(completed_stages)),
            "processed_count": len(set(completed_stages)),
            "total_count": 2,
            "phase": phase,
            "status": status,
            "failure_code": failure_code,
            "request_sha256": self.request_sha256,
            "network_access": False,
            "external_transfer": False,
        }
        outputs: dict[str, dict[str, str]] = {}
        for name, raw_path in (
            ("prepared_manifest", Path(self.request["paths"]["prepared_dir"]) / "dataset_manifest.json"),
            ("prepared_dataset", Path(self.request["paths"]["prepared_dir"]) / "dataset.jsonl"),
            ("prepared_rejected", Path(self.request["paths"]["prepared_dir"]) / "rejected.jsonl"),
            ("prepared_llm_train", Path(self.request["paths"]["prepared_dir"]) / "llm" / "train.jsonl"),
            ("prepared_llm_valid", Path(self.request["paths"]["prepared_dir"]) / "llm" / "valid.jsonl"),
            ("prepared_llm_test", Path(self.request["paths"]["prepared_dir"]) / "llm" / "test.jsonl"),
            ("artifact_manifest", Path(self.request["paths"]["output_dir"]) / "manifest.json"),
        ):
            if raw_path.is_file() and not raw_path.is_symlink():
                outputs[name] = {"path": str(raw_path), "sha256": _sha256_file(raw_path)}
        checkpoint["outputs"] = outputs
        _write_json(self.checkpoint_path, checkpoint)
        state = {
            "schema": JOB_STATE_SCHEMA,
            "version": JOB_PROTOCOL_VERSION,
            "generation": generation,
            "job_id": self.request["job_id"],
            "dataset_id": self.request["dataset_id"],
            "source_revision": self.request["source_revision"],
            "model": self.request["model"],
            "worker": _worker(self.request.get("worker")),
            "config_sha256": self.request["config_sha256"],
            "status": status,
            "phase": phase,
            "completed_stages": sorted(set(completed_stages)),
            "processed_count": len(set(completed_stages)),
            "total_count": 2,
            "failure_code": failure_code,
            "cancel_requested": self.cancel_path.exists(),
            "request_sha256": self.request_sha256,
            "checkpoint": checkpoint,
            "network_access": False,
            "external_transfer": False,
        }
        _write_json(self.state_path, state)
        return state


def _validate_immutable_inputs(store: _JobStore) -> None:
    request = store.request
    paths = request["paths"]
    immutable = request["immutable"]
    input_path = _path(paths["input"])
    if not input_path.is_file() or input_path.is_symlink():
        raise TrainerError("immutable dataset input is unavailable")
    if _sha256_file(input_path) != immutable["input_sha256"]:
        raise TrainerError("immutable dataset input changed")
    identity = _dataset_identity(input_path, str(request["language"]).lower())
    if identity["dataset_id"] != request["dataset_id"]:
        raise TrainerError("immutable dataset ID changed")
    if identity["source_revision"] != request["source_revision"]:
        raise TrainerError("immutable source revision changed")
    model_dir = _path(paths["model_dir"])
    spec = model_spec(request["model"]["id"])
    provenance_path = model_dir / "model_provenance.json"
    if not provenance_path.is_file() or provenance_path.is_symlink():
        raise TrainerError("immutable model provenance is unavailable")
    _load_model_provenance(model_dir, spec)
    if _sha256_file(provenance_path) != immutable["model_provenance_sha256"]:
        raise TrainerError("immutable model provenance changed")
    if _directory_sha256(model_dir) != immutable["model_tree_sha256"]:
        raise TrainerError("immutable model input changed")
    if request["config"]["adapter_mode"] == "directory":
        adapter_dir = _path(paths["adapter_dir"])
        _adapter_files(adapter_dir)
        if _directory_sha256(adapter_dir) != immutable["adapter_tree_sha256"]:
            raise TrainerError("immutable adapter input changed")
    if _config_digest(request["config"]) != request["config_sha256"]:
        raise TrainerError("immutable job config changed")


def _prepared_metadata(store: _JobStore) -> dict[str, Any] | None:
    prepared = _path(store.request["paths"]["prepared_dir"])
    metadata_path = prepared / "dataset_manifest.json"
    required = (
        metadata_path,
        prepared / "dataset.jsonl",
        prepared / "rejected.jsonl",
        prepared / "llm" / "train.jsonl",
        prepared / "llm" / "valid.jsonl",
        prepared / "llm" / "test.jsonl",
    )
    if any(not path.is_file() or path.is_symlink() for path in required):
        return None
    state = store.state() or {}
    if "prepare" not in state.get("completed_stages", []):
        return None
    checkpoint = state.get("checkpoint")
    checkpoint_outputs = checkpoint.get("outputs") if isinstance(checkpoint, dict) else None
    if not isinstance(checkpoint_outputs, dict):
        return None
    for name, path in (
        ("prepared_manifest", metadata_path),
        ("prepared_dataset", prepared / "dataset.jsonl"),
        ("prepared_rejected", prepared / "rejected.jsonl"),
        ("prepared_llm_train", prepared / "llm" / "train.jsonl"),
        ("prepared_llm_valid", prepared / "llm" / "valid.jsonl"),
        ("prepared_llm_test", prepared / "llm" / "test.jsonl"),
    ):
        expected = checkpoint_outputs.get(name)
        if (
            not isinstance(expected, dict)
            or expected.get("path") != str(path)
            or expected.get("sha256") != _sha256_file(path)
        ):
            return None
    try:
        metadata = _read_json(metadata_path)
    except TrainerError:
        # A torn or hand-edited checkpoint is an incomplete prepare stage. It
        # is safe to replace only this job-owned prepared directory.
        return None
    metadata_model = metadata.get("model") if isinstance(metadata, dict) else None
    if (
        not isinstance(metadata, dict)
        or not isinstance(metadata_model, dict)
        or metadata.get("schema") != DATASET_SCHEMA
        or metadata.get("dataset_id") != store.request["dataset_id"]
        or metadata.get("source_revision") != store.request["source_revision"]
        or metadata.get("language") != store.request["language"]
        or metadata_model.get("revision") != store.request["model"]["revision"]
    ):
        return None
    return metadata


def _manifest_files_intact(manifest_path: Path, manifest: dict[str, Any]) -> None:
    root = manifest_path.parent.resolve()
    for artifact in manifest.get("artifacts", []):
        files = artifact.get("files") if isinstance(artifact, dict) else None
        if not isinstance(files, list):
            files = [artifact]
        for entry in files:
            if not isinstance(entry, dict):
                raise TrainerError("artifact manifest file entry is invalid")
            relative = Path(str(entry.get("path") or ""))
            if relative.is_absolute() or not str(relative) or ".." in relative.parts:
                raise TrainerError("artifact manifest path is unsafe")
            path = (root / relative).resolve()
            try:
                path.relative_to(root)
            except ValueError as exc:
                raise TrainerError("artifact manifest path escapes its root") from exc
            if not path.is_file() or path.is_symlink():
                raise TrainerError("artifact manifest file is unavailable")
            if path.stat().st_size != entry.get("size") or _sha256_file(path) != entry.get("sha256"):
                raise TrainerError("artifact manifest file changed")


def _safe_train_manifest(store: _JobStore, public_key: Path | None = None) -> dict[str, Any] | None:
    manifest_path = _path(store.request["paths"]["output_dir"]) / "manifest.json"
    if not manifest_path.is_file() or manifest_path.is_symlink():
        return None
    try:
        manifest = _read_json(manifest_path)
    except TrainerError:
        # Treat malformed output as an incomplete train stage. The caller
        # removes only the job-owned artifact paths before retraining.
        return None
    if not isinstance(manifest, dict) or manifest.get("schema") != MANIFEST_SCHEMA:
        return None
    manifest_model = manifest.get("model")
    if not isinstance(manifest_model, dict):
        return None
    if manifest_model.get("id") != store.request["model"]["id"]:
        return None
    if manifest_model.get("revision") != store.request["model"]["revision"]:
        return None
    metadata = manifest.get("metadata")
    if (
        not isinstance(metadata, dict)
        or metadata.get("dataset_id") != store.request["dataset_id"]
        or metadata.get("source_revision") != store.request["source_revision"]
    ):
        return None
    try:
        payload = {key: value for key, value in manifest.items() if key not in {"manifest_sha256", "signature"}}
        digest = _sha256_bytes(_canonical_json(payload))
        signature = manifest.get("signature")
        if manifest.get("manifest_sha256") != digest or not isinstance(signature, dict):
            return None
        if signature.get("manifest_sha256") != digest:
            return None
        if signature.get("algorithm") == "none-dev-only" and not store.request["config"].get("allow_unsigned"):
            return None
        _manifest_files_intact(manifest_path, manifest)
        if public_key is not None:
            from .pipeline import verify_manifest

            verify_manifest(manifest_path, public_key=_path(public_key), allow_unsigned=True)
    except TrainerError:
        return None
    return manifest


def _remove_incomplete_train_outputs(store: _JobStore) -> None:
    output = _path(store.request["paths"]["output_dir"])
    if output.is_symlink():
        raise TrainerError("job output directory must not be a symbolic link")
    output.mkdir(parents=True, exist_ok=True)
    for name in ("style_policy.json", "boundary_timing.json", "llm_adapter_descriptor.json", "manifest.json"):
        target = output / name
        if target.is_symlink() or target.is_file():
            target.unlink()
    adapter = output / "llm_adapter"
    if adapter.is_symlink() or adapter.is_file():
        adapter.unlink()
    elif adapter.is_dir():
        shutil.rmtree(adapter)


def _failure_code(error: Exception) -> str:
    if isinstance(error, TrainerCancelled):
        return "cancelled"
    message = str(error).lower()
    if "immutable" in message or "changed" in message:
        return "immutable_input_changed"
    if "signing key" in message or "signature" in message:
        return "signing_configuration_invalid"
    if "boundary" in message or "timing" in message:
        return "boundary_timing_training_invalid"
    if "mlx" in message:
        return "mlx_training_failed"
    return "trainer_error"


def _summary(store: _JobStore, state: dict[str, Any]) -> dict[str, Any]:
    result = {
        "status": state.get("status"),
        "job_id": store.request["job_id"],
        "dataset_id": store.request["dataset_id"],
        "source_revision": store.request["source_revision"],
        "worker": _worker(store.request.get("worker")),
        "phase": state.get("phase"),
        "completed_stages": state.get("completed_stages", []),
        "request": str(store.request_path),
        "state": str(store.state_path),
    }
    if store.receipt_path.is_file() and not store.receipt_path.is_symlink():
        result["receipt"] = str(store.receipt_path)
    if state.get("failure_code"):
        result["failure_code"] = state["failure_code"]
    return result


def create_job_request(
    input_path: Path,
    job_dir: Path,
    language: str,
    model_id: str = DEFAULT_MODEL_ID,
    model_dir: Path | None = None,
    adapter_dir: Path | None = None,
    run_mlx: bool = False,
    iterations: int = 100,
    batch_size: int = 1,
    minimum_style_samples: int = 20,
    minimum_boundary_samples: int = 3,
    signing_key: Path | None = None,
    allow_unsigned: bool = False,
    dataset_id: str | None = None,
    source_revision: int | None = None,
    worker: str = DEFAULT_JOB_WORKER,
) -> dict[str, Any]:
    worker = _worker(worker)
    input_path = _path(input_path)
    if not input_path.is_file() or input_path.is_symlink():
        raise TrainerError("dataset input must be a regular local file")
    language = str(language).strip().lower()
    if not language:
        raise TrainerError("language is required")
    try:
        spec = model_spec(model_id)
    except ValueError as exc:
        raise TrainerError(str(exc)) from exc
    if model_dir is None:
        raise TrainerError("--model-dir is required for a job")
    model_dir = _path(model_dir)
    provenance = _load_model_provenance(model_dir, spec)
    identity = _dataset_identity(input_path, language)
    expected_dataset_id = _uuid_string(dataset_id, "dataset_id") if dataset_id else identity["dataset_id"]
    expected_revision = identity["source_revision"] if source_revision is None else source_revision
    if not isinstance(expected_revision, int) or isinstance(expected_revision, bool) or expected_revision < 0:
        raise TrainerError("source_revision must be a non-negative integer")
    if expected_dataset_id != identity["dataset_id"] or expected_revision != identity["source_revision"]:
        raise TrainerError("job dataset ID/source revision does not match the immutable input")
    if adapter_dir is not None and run_mlx:
        raise TrainerError("choose one of adapter_dir or run_mlx")
    if adapter_dir is None and not run_mlx:
        raise TrainerError("a real adapter is required: provide adapter_dir or run_mlx")
    config = {
        "adapter_mode": "mlx" if run_mlx else "directory",
        "iterations": iterations,
        "batch_size": batch_size,
        "minimum_style_samples": minimum_style_samples,
        "minimum_boundary_samples": minimum_boundary_samples,
        "signing_mode": "key" if signing_key is not None else ("unsigned" if allow_unsigned else "required"),
        "allow_unsigned": bool(allow_unsigned),
    }
    _validate_config(config)
    raw_job_dir = Path(job_dir).expanduser()
    if raw_job_dir.is_symlink():
        raise TrainerError("job directory must not be a symbolic link")
    job_dir = _path(raw_job_dir)
    if job_dir.exists() and (job_dir / JOB_REQUEST_FILE).exists():
        raise TrainerError(f"job request already exists: {job_dir / JOB_REQUEST_FILE}")
    job_dir.mkdir(parents=True, exist_ok=True)
    prepared_dir = job_dir / "prepared"
    output_dir = job_dir / "artifacts"
    paths: dict[str, str] = {
        "job_dir": str(job_dir),
        "input": str(input_path),
        "model_dir": str(model_dir),
        "prepared_dir": str(prepared_dir),
        "output_dir": str(output_dir),
        "cancel_marker": str(job_dir / CANCEL_MARKER_FILE),
    }
    immutable: dict[str, str] = {
        "input_sha256": _sha256_file(input_path),
        "model_provenance_sha256": _sha256_file(model_dir / "model_provenance.json"),
        "model_tree_sha256": _directory_sha256(model_dir),
    }
    if adapter_dir is not None:
        adapter_dir = _path(adapter_dir)
        if adapter_dir == output_dir / "llm_adapter":
            raise TrainerError("adapter input must not be the job output directory")
        _adapter_files(adapter_dir)
        paths["adapter_dir"] = str(adapter_dir)
        immutable["adapter_tree_sha256"] = _directory_sha256(adapter_dir)
    request = {
        "schema": JOB_REQUEST_SCHEMA,
        "version": JOB_PROTOCOL_VERSION,
        "job_id": str(uuid.uuid4()),
        "created_at": int(time.time()),
        "language": language,
        "worker": worker,
        "dataset_id": expected_dataset_id,
        "source_revision": expected_revision,
        "input_schema": identity["input_schema"],
        "model": {
            "id": spec.id,
            "repository": spec.repository,
            "revision": spec.revision,
            "model_license": spec.model_license,
            "code_license": spec.code_license,
        },
        "config": config,
        "config_sha256": _config_digest(config),
        "paths": paths,
        "immutable": immutable,
        "network_access": False,
        "external_transfer": False,
        "raw_media_copied": False,
        "secrets_persisted": False,
    }
    request_path = job_dir / JOB_REQUEST_FILE
    _write_json(request_path, request)
    store = _JobStore(request_path)
    store.publish(status="queued", phase="idle", completed_stages=[])
    return {
        "status": "created",
        "job_id": request["job_id"],
        "dataset_id": expected_dataset_id,
        "source_revision": expected_revision,
        "worker": worker,
        "request": str(request_path),
        "state": str(store.state_path),
    }


def run_job(
    request_path: Path,
    *,
    resume: bool = False,
    signing_key: Path | None = None,
    public_key: Path | None = None,
    worker: str = DEFAULT_JOB_WORKER,
) -> dict[str, Any]:
    store = _JobStore(_path(request_path))
    # Another worker's job is left exactly as it is: no state is published.
    if _worker(store.request.get("worker")) != _worker(worker):
        raise TrainerError("job is assigned to another worker")
    try:
        _validate_immutable_inputs(store)
        if resume and store.cancel_path.exists():
            store.cancel_path.unlink()
        if store.cancel_path.exists():
            state = store.publish(
                status="cancel_requested",
                phase=str((store.state() or {}).get("phase") or "idle"),
                completed_stages=list((store.state() or {}).get("completed_stages", [])),
            )
            return _summary(store, state)
        existing_manifest = _safe_train_manifest(store, public_key=public_key)
        existing_receipt = store.receipt_path if store.receipt_path.is_file() else None
        if existing_manifest is not None and existing_receipt is not None:
            state = store.publish(status="completed", phase="completed", completed_stages=["prepare", "train"])
            return _summary(store, state)
        completed: list[str] = []
        prepared_metadata = _prepared_metadata(store)
        if prepared_metadata is None:
            store.publish(status="running", phase="preparing", completed_stages=[])
            if store.cancel_path.exists():
                raise TrainerCancelled("job cancellation requested")
            prepared_metadata = prepare_dataset(
                _path(store.request["paths"]["input"]),
                _path(store.request["paths"]["prepared_dir"]),
                store.request["language"],
                store.request["model"]["id"],
            )
            if (
                prepared_metadata.get("dataset_id") != store.request["dataset_id"]
                or prepared_metadata.get("source_revision") != store.request["source_revision"]
            ):
                raise TrainerError("prepared dataset identity does not match the job request")
        completed.append("prepare")
        store.publish(status="running", phase="preparing", completed_stages=completed)
        if store.cancel_path.exists():
            raise TrainerCancelled("job cancellation requested")
        manifest = _safe_train_manifest(store, public_key=public_key)
        if manifest is None:
            _remove_incomplete_train_outputs(store)
            store.publish(status="running", phase="training", completed_stages=completed)
            config = store.request["config"]
            train_pipeline(
                prepared_dir=_path(store.request["paths"]["prepared_dir"]),
                output_dir=_path(store.request["paths"]["output_dir"]),
                model_id=store.request["model"]["id"],
                model_dir=_path(store.request["paths"]["model_dir"]),
                adapter_dir=(
                    _path(store.request["paths"]["adapter_dir"])
                    if config["adapter_mode"] == "directory"
                    else None
                ),
                run_mlx=config["adapter_mode"] == "mlx",
                iterations=config["iterations"],
                batch_size=config["batch_size"],
                minimum_style_samples=config["minimum_style_samples"],
                minimum_boundary_samples=config["minimum_boundary_samples"],
                signing_key=_path(signing_key) if signing_key is not None else None,
                allow_unsigned=bool(config["allow_unsigned"]),
                cancel_marker=store.cancel_path,
            )
            manifest = _safe_train_manifest(store, public_key=public_key)
            if manifest is None:
                raise TrainerError("trained manifest failed local integrity validation")
        completed.append("train")
        manifest_path = _path(store.request["paths"]["output_dir"]) / "manifest.json"
        receipt = {
            "schema": JOB_RECEIPT_SCHEMA,
            "version": JOB_PROTOCOL_VERSION,
            "job_id": store.request["job_id"],
            "dataset_id": store.request["dataset_id"],
            "source_revision": store.request["source_revision"],
            "model": store.request["model"],
            "config_sha256": store.request["config_sha256"],
            "request_sha256": store.request_sha256,
            "status": "completed",
            "completed_stages": completed,
            "outputs": {
                "prepared_manifest": {
                    "path": str(_path(store.request["paths"]["prepared_dir"]) / "dataset_manifest.json"),
                    "sha256": _sha256_file(_path(store.request["paths"]["prepared_dir"]) / "dataset_manifest.json"),
                },
                "artifact_manifest": {
                    "path": str(manifest_path),
                    "sha256": _sha256_file(manifest_path),
                    "manifest_sha256": manifest["manifest_sha256"],
                },
            },
            "promotion_eligibility": {
                "style_policy": bool(manifest.get("metadata", {}).get("style_promotion_eligible", False)),
                "boundary_timing": bool(manifest.get("metadata", {}).get("boundary_promotion_eligible", False)),
                "llm_adapter": bool(manifest.get("metadata", {}).get("llm_adapter_promotion_eligible", False)),
            },
            "network_access": False,
            "external_transfer": False,
            "raw_media_copied": False,
            "secrets_persisted": False,
        }
        _write_json(store.receipt_path, receipt)
        state = store.publish(status="completed", phase="completed", completed_stages=completed)
        return _summary(store, state)
    except TrainerCancelled:
        state = store.publish(
            status="cancelled",
            phase="cancelled",
            completed_stages=list((store.state() or {}).get("completed_stages", [])),
            failure_code="cancelled",
        )
        return _summary(store, state)
    except TrainerError as exc:
        state = store.publish(
            status="failed",
            phase="failed",
            completed_stages=list((store.state() or {}).get("completed_stages", [])),
            failure_code=_failure_code(exc),
        )
        return _summary(store, state)


def resume_job(
    request_path: Path,
    *,
    signing_key: Path | None = None,
    public_key: Path | None = None,
    worker: str = DEFAULT_JOB_WORKER,
) -> dict[str, Any]:
    return run_job(
        request_path, resume=True, signing_key=signing_key, public_key=public_key, worker=worker
    )


def cancel_job(request_path: Path) -> dict[str, Any]:
    store = _JobStore(_path(request_path))
    current = store.state() or {}
    if current.get("status") in {"completed", "cancelled"}:
        return _summary(store, current)
    marker = {
        "schema": f"{JOB_REQUEST_SCHEMA}.cancel",
        "version": JOB_PROTOCOL_VERSION,
        "job_id": store.request["job_id"],
        "request_sha256": store.request_sha256,
    }
    _write_json(store.cancel_path, marker)
    state = store.publish(
        status="cancel_requested",
        phase=str(current.get("phase") or "idle"),
        completed_stages=list(current.get("completed_stages", [])),
    )
    return _summary(store, state)


def status_job(request_path: Path) -> dict[str, Any]:
    store = _JobStore(_path(request_path))
    state = store.state()
    if state is None:
        state = store.publish(status="queued", phase="idle", completed_stages=[])
    return _summary(store, state)


# Short aliases keep the exchange convenient for embedding without changing
# the established prepare/train/verify/package functions.
create_job = create_job_request
read_job_status = status_job


__all__ = [
    "CANCEL_MARKER_FILE",
    "DEFAULT_JOB_WORKER",
    "JOB_WORKERS",
    "JOB_CHECKPOINT_SCHEMA",
    "JOB_RECEIPT_SCHEMA",
    "JOB_REQUEST_SCHEMA",
    "JOB_STATE_SCHEMA",
    "cancel_job",
    "create_job",
    "create_job_request",
    "read_job_status",
    "resume_job",
    "run_job",
    "status_job",
]
