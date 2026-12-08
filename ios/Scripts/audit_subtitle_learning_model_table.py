#!/usr/bin/env python3
"""Audit that the subtitle-learning base-model table is one table.

PERS1201A01 G1: an adapter is accepted on the iPad only when its base model
id, revision and MLX runtime versions match the app's catalog exactly. The
same rows are written in three files of this repository. This gate fails as
soon as one of them is changed without the others:

- the admission matrix (reference): subtitle-learning-model-matrix.json
- the Mac trainer:                  tools/subtitle_learning_trainer/catalog.py
- the app:                          AIModelCatalogStore.swift

It also checks the app catalog's MLX versions against the pinned packages.
"""

from __future__ import annotations

import argparse
import ast
import json
from pathlib import Path
import re
import sys
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MATRIX = Path(
    ".agents/skills/taption-speech-ai/references/subtitle-learning-model-matrix.json"
)
DEFAULT_TRAINER = Path("tools/subtitle_learning_trainer/catalog.py")
DEFAULT_APP = Path(
    "ios/Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/"
    "LocalLLM/AIModelCatalogStore.swift"
)
DEFAULT_VERSIONS = Path("ios/Taption/Resources/DependencyVersions.json")

FORBIDDEN_LICENSE = re.compile(r"\bA?GPL\b", re.IGNORECASE)


def canonical_id(raw: str) -> str:
    """`qwen3_1.7b_4bit` (app) and `qwen3-1.7b-4bit` (trainer) are one id."""
    return raw.strip().lower().replace("_", "-")


def load_matrix(path: Path) -> dict[str, dict[str, Any]]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    rows: dict[str, dict[str, Any]] = {}
    for model in payload.get("models", []):
        memory = re.search(r"(\d+)\s*GiB", str(model.get("memoryClass", "")))
        rows[canonical_id(str(model.get("id", "")))] = {
            "repository": model.get("mlxRepository"),
            "upstream_repository": model.get("upstream"),
            "revision": model.get("revision"),
            "model_license": model.get("weightsLicense"),
            "code_license": model.get("runtimeLicense"),
            "minimum_physical_memory_gib": int(memory.group(1)) if memory else None,
        }
    return rows


def _literal_keywords(call: ast.Call) -> dict[str, Any]:
    values: dict[str, Any] = {}
    for keyword in call.keywords:
        if keyword.arg and isinstance(keyword.value, ast.Constant):
            values[keyword.arg] = keyword.value.value
    return values


def load_trainer(path: Path) -> tuple[dict[str, dict[str, Any]], str | None]:
    """Reads the literals without importing or running the trainer."""
    tree = ast.parse(path.read_text(encoding="utf-8"))
    rows: dict[str, dict[str, Any]] = {}
    default_id: str | None = None
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and getattr(node.func, "id", None) == "ModelSpec":
            values = _literal_keywords(node)
            if "id" in values:
                rows[canonical_id(str(values["id"]))] = values
        if isinstance(node, ast.Assign) and isinstance(node.value, ast.Constant):
            for target in node.targets:
                if getattr(target, "id", None) == "DEFAULT_MODEL_ID":
                    default_id = canonical_id(str(node.value.value))
    return rows, default_id


def _swift_string(block: str, label: str) -> str | None:
    match = re.search(rf"\b{label}:\s*\"([^\"]*)\"", block)
    return match.group(1) if match else None


def load_app(path: Path) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    text = path.read_text(encoding="utf-8")
    raw_ids = dict(re.findall(r"case\s+(\w+)\s*=\s*\"([^\"]+)\"", text))

    def resolved(case_name: str) -> str:
        return canonical_id(raw_ids.get(case_name, case_name))

    descriptors: dict[str, dict[str, Any]] = {}
    for block in re.findall(r"AIModelDescriptor\((.*?)\n        \)", text, flags=re.DOTALL):
        case = re.search(r"\bid:\s*\.(\w+)", block)
        if not case:
            continue
        upstream = _swift_string(block, "upstreamModelURL") or ""
        descriptors[resolved(case.group(1))] = {
            "repository": _swift_string(block, "modelRepository"),
            "upstream_repository": upstream.removeprefix("https://huggingface.co/"),
            "revision": _swift_string(block, "revision"),
            "model_license": _swift_string(block, "modelLicense"),
            "code_license": _swift_string(block, "codeLicense"),
            "mlx_swift_version": _swift_string(block, "mlxSwiftVersion"),
            "mlx_swift_lm_version": _swift_string(block, "mlxSwiftLMVersion"),
        }

    manifests: dict[str, dict[str, Any]] = {}
    for case_name, block in re.findall(
        r"case \.(\w+):\s*return AIModelArtifactManifest\((.*?)entries:", text, flags=re.DOTALL
    ):
        manifests[resolved(case_name)] = {
            "repository": _swift_string(block, "repository"),
            "revision": _swift_string(block, "revision"),
        }
    return descriptors, manifests


def load_pinned_versions(path: Path) -> dict[str, str]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    found: dict[str, str] = {}

    def walk(node: Any) -> None:
        if isinstance(node, dict):
            if node.get("name") in {"mlx-swift", "mlx-swift-lm"} and "version" in node:
                found[str(node["name"])] = str(node["version"])
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(payload)
    return found


def analyze(matrix: Path, trainer: Path, app: Path, versions: Path) -> dict[str, Any]:
    failures: list[dict[str, Any]] = []

    def fail(gate: str, expected: Any, actual: Any) -> None:
        failures.append({"gate": gate, "expected": expected, "actual": actual})

    reference = load_matrix(matrix)
    trainer_rows, trainer_default = load_trainer(trainer)
    app_rows, app_manifests = load_app(app)
    pinned = load_pinned_versions(versions)

    if not reference:
        fail("matrix.models", "at least one model", [])
    for name, rows in (("trainer", trainer_rows), ("app", app_rows), ("app.manifest", app_manifests)):
        if set(rows) != set(reference):
            fail(f"{name}.ids", sorted(reference), sorted(rows))
    if trainer_default is None or trainer_default not in reference:
        fail("trainer.default_model", sorted(reference), trainer_default)

    shared = ["repository", "upstream_repository", "revision", "model_license", "code_license"]
    for model_id, expected in sorted(reference.items()):
        for license_field in ("model_license", "code_license"):
            if FORBIDDEN_LICENSE.search(str(expected.get(license_field))):
                fail(f"matrix.{model_id}.{license_field}", "no GPL/AGPL", expected.get(license_field))
        trainer_row = trainer_rows.get(model_id, {})
        app_row = app_rows.get(model_id, {})
        for field in shared:
            if trainer_row.get(field) != expected.get(field):
                fail(f"trainer.{model_id}.{field}", expected.get(field), trainer_row.get(field))
            if app_row.get(field) != expected.get(field):
                fail(f"app.{model_id}.{field}", expected.get(field), app_row.get(field))
        if trainer_row.get("minimum_physical_memory_gib") != expected.get("minimum_physical_memory_gib"):
            fail(
                f"trainer.{model_id}.minimum_physical_memory_gib",
                expected.get("minimum_physical_memory_gib"),
                trainer_row.get("minimum_physical_memory_gib"),
            )
        for field, package in (("mlx_swift_version", "mlx-swift"), ("mlx_swift_lm_version", "mlx-swift-lm")):
            if trainer_row.get(field) != app_row.get(field):
                fail(f"trainer.{model_id}.{field}", app_row.get(field), trainer_row.get(field))
            if app_row.get(field) != pinned.get(package):
                fail(f"app.{model_id}.{field}", pinned.get(package), app_row.get(field))
        manifest = app_manifests.get(model_id, {})
        for field in ("repository", "revision"):
            if manifest.get(field) != expected.get(field):
                fail(f"app.manifest.{model_id}.{field}", expected.get(field), manifest.get(field))

    return {
        "schema": "taption.subtitle_learning_model_table_audit.v1",
        "status": "pass" if not failures else "fail",
        "model_ids": sorted(reference),
        "failures": failures,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--matrix", type=Path, default=REPO_ROOT / DEFAULT_MATRIX)
    parser.add_argument("--trainer", type=Path, default=REPO_ROOT / DEFAULT_TRAINER)
    parser.add_argument("--app", type=Path, default=REPO_ROOT / DEFAULT_APP)
    parser.add_argument("--versions", type=Path, default=REPO_ROOT / DEFAULT_VERSIONS)
    args = parser.parse_args()
    try:
        report = analyze(args.matrix, args.trainer, args.app, args.versions)
    except (OSError, ValueError, SyntaxError) as error:
        report = {
            "schema": "taption.subtitle_learning_model_table_audit.v1",
            "status": "fail",
            "failures": [{"gate": "read", "expected": "readable sources", "actual": str(error)}],
        }
    print(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True))
    return 0 if report["status"] == "pass" else 1


if __name__ == "__main__":
    sys.exit(main())
