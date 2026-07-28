#!/usr/bin/env python3
"""Write local evidence for the pinned dav1d/WebM codec stack.

This observes files and hashes only. It does not grant legal, App Store,
binary-size or connected-device approval.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
from typing import Any


DEFAULT_OUTPUT = Path("ios/Reports/ValidationEvidence/software_codec_release_observations.json")


def directory_size(path: Path | None) -> int | None:
    if path is None or not path.exists():
        return None
    total = 0
    for root, _, files in os.walk(path):
        for filename in files:
            try:
                total += (Path(root) / filename).stat().st_size
            except OSError:
                continue
    return total


def human_size(byte_count: int | None) -> str | None:
    if byte_count is None:
        return None
    value = float(byte_count)
    for suffix in ["B", "KB", "MB", "GB", "TB"]:
        if value < 1024 or suffix == "TB":
            return f"{value:.1f}{suffix}" if suffix != "B" else f"{int(value)}B"
        value /= 1024
    return f"{byte_count}B"


def run_codec_audit(repo_root: Path, artifact_root: Path | None) -> dict[str, Any]:
    script = Path(__file__).with_name("audit_software_codec_release_gate.py")
    command = [sys.executable, str(script), "--repo-root", str(repo_root)]
    if artifact_root is not None:
        command += ["--artifact-root", str(artifact_root)]
    completed = subprocess.run(
        command,
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {}
    if not isinstance(payload, dict):
        payload = {}
    payload["audit_exit_code"] = completed.returncode
    payload["audit_stderr"] = completed.stderr
    return payload


def write_observations(repo_root: Path, artifact_root: Path | None, output: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    resolved_artifact_root = artifact_root.expanduser().resolve() if artifact_root else None
    artifact_size = directory_size(resolved_artifact_root)
    audit = run_codec_audit(repo_root, resolved_artifact_root)
    facts = audit.get("facts", {}) if isinstance(audit.get("facts"), dict) else {}
    gates = audit.get("gates", {}) if isinstance(audit.get("gates"), dict) else {}
    payload: dict[str, Any] = {
        "schema_version": 2,
        "generated_by": "ios/Scripts/write_software_codec_release_observations.py",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "release_approval": "not_granted",
        "proof_boundary": [
            "observed local source, binary, notice and package-graph evidence only",
            "not legal approval",
            "not App Store review approval",
            "not connected-device thermal/performance proof",
        ],
        "codec_runtime_id": facts.get("codec_runtime_id"),
        "runtime_dependency_present": audit.get("runtime_dependency_present"),
        "source_archives": facts.get("source_archives", {}),
        "framework_binaries": facts.get("framework_binaries", {}),
        "notice_files": facts.get("notice_files", {}),
        "notice_manifest_covers_source_directory": gates.get(
            "notice_manifest_covers_source_directory"
        ),
        "notice_index_complete": gates.get("notice_index_complete"),
        "artifact_notice_files": facts.get("artifact_notice_files"),
        "artifact_notice_files_present": gates.get("artifact_notice_files_present"),
        "forbidden_graph_tokens": facts.get("forbidden_graph_tokens", []),
        "forbidden_source_refs": facts.get("forbidden_source_refs", {}),
        "artifact_root": str(resolved_artifact_root) if resolved_artifact_root else None,
        "artifact_size_bytes": artifact_size,
        "artifact_size_human": human_size(artifact_size),
        "release_gate_status": audit.get("status"),
        "release_gate_missing": audit.get("missing_gates", []),
    }
    if not output.is_absolute():
        output = repo_root / output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return payload


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--artifact-root", default=None)
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    payload = write_observations(
        repo_root=Path(args.repo_root),
        artifact_root=Path(args.artifact_root) if args.artifact_root else None,
        output=Path(args.output),
    )
    print(json.dumps(payload, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
