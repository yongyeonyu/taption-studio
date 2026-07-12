#!/usr/bin/env python3
"""Validate a seeded public-XCUI randomized smoke trace."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def evaluate(
    payload: dict[str, Any],
    *,
    minimum_steps: int = 12,
    minimum_action_kinds: int = 3,
) -> dict[str, Any]:
    actions = payload.get("actions") if isinstance(payload.get("actions"), list) else []
    failures = payload.get("failures") if isinstance(payload.get("failures"), list) else []
    action_kinds = sorted({
        str(action.get("kind") or "")
        for action in actions
        if isinstance(action, dict) and action.get("kind")
    })
    completed_steps = int(payload.get("completed_steps") or 0)
    requested_steps = int(payload.get("requested_steps") or 0)
    checks = [
        {
            "check": "schema",
            "passed": payload.get("schema") == "taption.randomized_ui_smoke.v1",
        },
        {
            "check": "minimum_steps",
            "passed": completed_steps >= minimum_steps,
            "actual": completed_steps,
            "minimum": minimum_steps,
        },
        {
            "check": "all_requested_steps_completed",
            "passed": requested_steps > 0 and completed_steps == requested_steps,
            "requested": requested_steps,
            "completed": completed_steps,
        },
        {
            "check": "action_diversity",
            "passed": len(action_kinds) >= minimum_action_kinds,
            "actual": len(action_kinds),
            "minimum": minimum_action_kinds,
        },
        {
            "check": "no_failures",
            "passed": not failures,
            "failures": failures,
        },
        {
            "check": "app_remained_foreground",
            "passed": payload.get("final_state") == "running_foreground",
            "actual": payload.get("final_state"),
        },
        {
            "check": "seed_recorded",
            "passed": isinstance(payload.get("seed"), int),
            "actual": payload.get("seed"),
        },
    ]
    return {
        "schema": "taption.randomized_ui_smoke_analysis.v1",
        "passed": all(check["passed"] for check in checks),
        "checks": checks,
        "action_kinds": action_kinds,
        "completed_steps": completed_steps,
        "requested_steps": requested_steps,
        "seed": payload.get("seed"),
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--trace", required=True)
    parser.add_argument("--minimum-steps", type=int, default=12)
    parser.add_argument("--minimum-action-kinds", type=int, default=3)
    parser.add_argument("--output")
    parser.add_argument("--require-pass", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        payload = json.loads(Path(args.trace).read_text(encoding="utf-8"))
        result = evaluate(
            payload,
            minimum_steps=args.minimum_steps,
            minimum_action_kinds=args.minimum_action_kinds,
        )
    except (OSError, ValueError, json.JSONDecodeError) as error:
        result = {
            "schema": "taption.randomized_ui_smoke_analysis.v1",
            "passed": False,
            "error": str(error),
        }
    output = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.output:
        Path(args.output).write_text(output, encoding="utf-8")
    print(output, end="")
    if args.require_pass and not result.get("passed"):
        return 5
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
