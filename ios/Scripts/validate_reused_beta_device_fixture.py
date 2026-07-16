#!/usr/bin/env python3
"""Fail closed when a reused beta-device fixture is absent or empty."""

from __future__ import annotations

import argparse
import json
from pathlib import Path, PurePosixPath
from typing import Any


def validate_manifest(payload: dict[str, Any], required_files: list[str]) -> dict[str, int]:
    if payload.get("info", {}).get("outcome") != "success":
        raise ValueError("device file manifest outcome is not success")

    entries = payload.get("result", {}).get("files")
    if not isinstance(entries, list):
        raise ValueError("device file manifest has no files list")

    usable_by_basename: dict[str, int] = {}
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        resources = entry.get("resources", {})
        metadata = entry.get("metadata", {})
        if resources.get("isDirectory") or resources.get("isReadable") is not True:
            continue
        size = metadata.get("size")
        if not isinstance(size, int) or size <= 0:
            continue
        relative_path = entry.get("relativePath") or entry.get("name")
        if not isinstance(relative_path, str):
            continue
        usable_by_basename[PurePosixPath(relative_path).name] = size

    matched: dict[str, int] = {}
    for required in required_files:
        if not required or PurePosixPath(required).name != required:
            raise ValueError(f"required filename must be a basename: {required!r}")
        if required not in usable_by_basename:
            raise ValueError(f"required remote fixture file is missing or empty: {required}")
        matched[required] = usable_by_basename[required]
    return matched


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--require-file", action="append", default=[])
    args = parser.parse_args()

    try:
        payload = json.loads(args.manifest.read_text(encoding="utf-8"))
        matched = validate_manifest(payload, args.require_file)
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(json.dumps({
            "reason": str(error),
            "reused_remote_fixture_preflight": "failed",
        }, sort_keys=True))
        return 2

    print(json.dumps({
        "reused_remote_fixture_preflight": "pass",
        "required_files": matched,
    }, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
