#!/usr/bin/env python3
"""Audit that docs/quality_validation/test_result.md current snapshot names the latest NLE checkpoint."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


CHECKPOINT_RE = re.compile(r"NLE_C(?P<number>\d+)")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""


def latest_checkpoint_number(repo_root: Path) -> int | None:
    numbers: list[int] = []
    for path in (repo_root / "docs/nle_engine").glob("NLE_C*.md"):
        match = CHECKPOINT_RE.search(path.name)
        if match:
            numbers.append(int(match.group("number")))
    return max(numbers) if numbers else None


def current_snapshot_block(test_result_text: str) -> str:
    marker = "## Current Verification Snapshot"
    start = test_result_text.find(marker)
    if start < 0:
        return ""
    next_heading = test_result_text.find("\n## ", start + len(marker))
    if next_heading < 0:
        return test_result_text[start:]
    return test_result_text[start:next_heading]


def audit(repo_root: Path, expected_checkpoint: int | None) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    latest = expected_checkpoint if expected_checkpoint is not None else latest_checkpoint_number(repo_root)
    test_result_path = repo_root / "docs/quality_validation/test_result.md"
    snapshot = current_snapshot_block(read_text(test_result_path))
    expected_token = f"NLE C{latest}" if latest is not None else None
    failures: list[str] = []

    if latest is None:
        failures.append("missing NLE_C*.md checkpoint docs")
    if not snapshot:
        failures.append("missing Current Verification Snapshot block")
    if expected_token and expected_token not in snapshot:
        failures.append(
            f"current snapshot does not mention latest checkpoint expected={expected_token}"
        )

    return {
        "status": "pass" if not failures else "fail",
        "latest_checkpoint": latest,
        "expected_token": expected_token,
        "snapshot_preview": snapshot[:500],
        "failures": failures,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--expected-checkpoint",
        type=int,
        help="Override latest checkpoint number for fixture tests.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root), args.expected_checkpoint)
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
