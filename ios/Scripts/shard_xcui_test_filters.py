#!/usr/bin/env python3
"""Balance XCUITest filters across shards using retained test durations."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def load_entries(path: Path) -> list[tuple[str, float]]:
    payload: Any = json.loads(path.read_text(encoding="utf-8"))
    rows = payload.get("tests") if isinstance(payload, dict) else payload
    if not isinstance(rows, list) or not rows:
        raise ValueError("timing manifest must contain a non-empty tests list")

    entries: list[tuple[str, float]] = []
    seen: set[str] = set()
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError("each timing entry must be an object")
        identifier = row.get("identifier")
        duration = row.get("duration_seconds")
        if not isinstance(identifier, str) or not identifier.strip():
            raise ValueError("each timing entry requires a non-empty identifier")
        if identifier in seen:
            raise ValueError(f"duplicate test identifier: {identifier}")
        if not isinstance(duration, (int, float)) or isinstance(duration, bool) or duration < 0:
            raise ValueError(f"invalid duration_seconds for {identifier}")
        seen.add(identifier)
        entries.append((identifier, float(duration)))
    return entries


def balanced_shards(
    entries: list[tuple[str, float]], shard_count: int
) -> list[list[str]]:
    if shard_count < 1:
        raise ValueError("shard_count must be at least 1")
    totals = [0.0] * shard_count
    shards: list[list[str]] = [[] for _ in range(shard_count)]
    for identifier, duration in sorted(entries, key=lambda item: (-item[1], item[0])):
        shard_index = min(range(shard_count), key=lambda index: (totals[index], index))
        shards[shard_index].append(identifier)
        totals[shard_index] += duration
    return shards


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--shard-count", required=True, type=int)
    parser.add_argument("--shard-index", required=True, type=int)
    args = parser.parse_args()

    if not 0 <= args.shard_index < args.shard_count:
        parser.error("shard-index must be within [0, shard-count)")
    try:
        shards = balanced_shards(load_entries(args.manifest), args.shard_count)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        parser.error(str(error))
    for identifier in shards[args.shard_index]:
        print(identifier)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
