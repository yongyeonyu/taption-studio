#!/usr/bin/env python3
"""Turn the pulled in-app console run store into a uniform lane summary (KPD-219).

`run_all_taption_tests.sh` pulls the on-device console `=all` autorun into
`ios/Reports/TaptionTests/<run_id>/` (each with a `run.json`). This reduces
those runs to the same `*-lane-summary.json` contract that
`aggregate_all_taption_tests.py` consumes for every lane:

    {"lane": "console-autorun",
     "counts": {"passed", "failed", "skipped", "unknown"},
     "per_test": [{"name": "<plan-or-run_id>", "outcome": "passed|failed"}]}

Each run's verdict comes from `taption_tests_run_store.verify_run`, NOT the
index's self-reported `outcome` — a run.json claiming `outcome=completed` cannot
make a run pass if its proof-log terminal row failed (fail-closed, matching the
pull-time zero-execution gate).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Callable

import taption_tests_run_store as store

# A verifier maps a run directory to (name, verdict). Injectable for tests;
# legacy bool verdicts remain accepted by `summarize`.
Verifier = Callable[[Path], "tuple[str, bool | str]"]


def _default_verifier(run_dir: Path) -> "tuple[str, str]":
    result = store.verify_run(run_dir, min_executed=1)
    name = (getattr(result, "plan", "") or getattr(result, "run_id", "") or run_dir.name)
    outcome = {
        "PASS": "passed",
        "SKIP": "skipped",
    }.get(result.verdict_label, "failed")
    return str(name), outcome


def find_run_dirs(reports_dir: Path) -> list[Path]:
    """Run dirs are immediate subdirectories that carry a run.json manifest."""
    if not reports_dir.is_dir():
        return []
    return sorted(p for p in reports_dir.iterdir() if p.is_dir() and (p / "run.json").is_file())


def summarize(
    reports_dir: Path,
    verifier: "Verifier | None" = None,
    run_ids: "list[str] | None" = None,
) -> dict[str, Any]:
    if verifier is None:
        verifier = _default_verifier
    counts = {"passed": 0, "failed": 0, "skipped": 0, "unknown": 0}
    per_test: list[dict[str, str]] = []
    run_dirs = (
        find_run_dirs(reports_dir)
        if run_ids is None
        else [reports_dir / run_id for run_id in run_ids]
    )
    for run_dir in run_dirs:
        if not (run_dir / "run.json").is_file():
            counts["unknown"] += 1
            per_test.append({"name": run_dir.name, "outcome": "unknown"})
            continue
        try:
            name, verdict = verifier(run_dir)
        except Exception:  # a run we cannot verify is fail-closed, never silently dropped
            name, verdict = run_dir.name, False
        if isinstance(verdict, bool):
            outcome = "passed" if verdict else "failed"
        else:
            outcome = verdict if verdict in counts else "unknown"
        counts[outcome] += 1
        per_test.append({"name": name, "outcome": outcome})
    return {"lane": "console-autorun", "counts": counts, "per_test": per_test}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reports-dir", type=Path, required=True,
                        help="ios/Reports/TaptionTests (where pull_taption_tests_runs.sh landed runs)")
    parser.add_argument("--out", type=Path, required=True,
                        help="destination *-lane-summary.json path")
    parser.add_argument("--index", type=Path,
                        help="index.jsonl used to select only the current batch")
    parser.add_argument("--last-run-count", type=int,
                        help="summarize only the last N run IDs from --index")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    run_ids = None
    if args.last_run_count is not None:
        if args.last_run_count <= 0 or args.index is None:
            raise SystemExit("--last-run-count requires a positive value and --index")
        all_run_ids = store.parse_index_file(args.index.resolve()).run_ids()
        if len(all_run_ids) < args.last_run_count:
            raise SystemExit(
                f"index has {len(all_run_ids)} runs; cannot select last {args.last_run_count}"
            )
        run_ids = all_run_ids[-args.last_run_count:]
    summary = summarize(args.reports_dir.resolve(), run_ids=run_ids)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    c = summary["counts"]
    print(f"console-lane passed={c['passed']} failed={c['failed']} runs={len(summary['per_test'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
