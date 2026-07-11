#!/usr/bin/env python3
"""Aggregate every Taption test lane into ONE unified report.

Owner ask (KPD-219): "모든 테스트를 진행 할 수 있게" — a single run that exercises
BOTH test lanes and collects all logs into one place so KPD/Dex (not the owner)
can run exactly what they want and read one verdict:

  * LANE A — real-touch XCUITest (finger/drag), driven by
    run_connected_ipad_taption_ui_tests.py, which writes `real-touch-lane-summary.json`.
  * LANE B — in-app console autorun (`=all`, the BetaDeviceTest catalog), pulled
    from the on-device run store; run_all_taption_tests.sh writes
    `console-lane-summary.json` from `taption_tests_run_store.py`.

Both lane summaries share ONE contract so this aggregator stays lane-agnostic:

    {
      "lane": "<name>",
      "counts": {"passed": int, "failed": int, "skipped": int, "unknown": int},
      "per_test": [{"name": str, "outcome": "passed|failed|skipped|unknown"}, ...]
    }

The real-touch summary uses `per_test[].method`/`.filter`; this reader accepts
either `name`, `method`, or `filter` so it consumes that file unchanged.

Honest by construction: `unknown` (a selected test that never produced an
outcome — skipped by preflight, no device, crash) is NEVER counted as passed,
and the overall verdict is fail-closed — `pass` only when there were executed
tests, zero failures, and zero unknowns. A lane that legitimately ran nothing
is reported as `empty`, distinct from `pass`.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

LANE_SUMMARY_GLOB = "*-lane-summary.json"
COUNT_KEYS = ("passed", "failed", "skipped", "unknown")


def _test_name(entry: dict[str, Any]) -> str:
    for key in ("name", "method", "filter"):
        value = entry.get(key)
        if isinstance(value, str) and value:
            return value
    return "<unnamed>"


def normalize_lane(raw: dict[str, Any], fallback_name: str) -> dict[str, Any]:
    """Coerce one lane summary into the uniform aggregator shape."""
    lane = str(raw.get("lane") or fallback_name)
    counts = {key: 0 for key in COUNT_KEYS}
    per_test: list[dict[str, str]] = []
    for entry in raw.get("per_test") or []:
        if not isinstance(entry, dict):
            continue
        outcome = str(entry.get("outcome", "unknown"))
        if outcome not in COUNT_KEYS:
            outcome = "unknown"
        per_test.append({"name": _test_name(entry), "outcome": outcome})

    raw_counts = raw.get("counts")
    if isinstance(raw_counts, dict) and any(k in raw_counts for k in COUNT_KEYS):
        # Trust the producer's counts when present (real-touch lane provides them).
        for key in COUNT_KEYS:
            try:
                counts[key] = int(raw_counts.get(key, 0))
            except (TypeError, ValueError):
                counts[key] = 0
    else:
        for entry in per_test:
            counts[entry["outcome"]] += 1

    return {"lane": lane, "status": str(raw.get("status", "")), "counts": counts, "per_test": per_test}


def lane_verdict(counts: dict[str, int], status: str = "") -> str:
    # A preflight-blocked lane (missing fixture/permission prerequisite) is
    # reported as blocked, never as product failures (DEX-198/200).
    if status == "blocked":
        return "blocked"
    executed = counts["passed"] + counts["failed"]
    if counts["failed"] > 0:
        return "fail"
    if counts["unknown"] > 0:
        return "fail"  # a selected test that never ran cannot make the lane pass
    if executed == 0:
        return "empty"
    return "pass"


def load_lane_summaries(report_root: Path) -> list[dict[str, Any]]:
    lanes: list[dict[str, Any]] = []
    for path in sorted(report_root.glob(LANE_SUMMARY_GLOB)):
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if not isinstance(raw, dict):
            continue
        fallback = path.name[: -len("-lane-summary.json")] or path.stem
        lanes.append(normalize_lane(raw, fallback))
    return lanes


def aggregate(lanes: list[dict[str, Any]]) -> dict[str, Any]:
    totals = {key: 0 for key in COUNT_KEYS}
    lane_reports = []
    verdicts = []
    for lane in lanes:
        for key in COUNT_KEYS:
            totals[key] += lane["counts"][key]
        verdict = lane_verdict(lane["counts"], lane.get("status", ""))
        verdicts.append(verdict)
        lane_reports.append({
            "lane": lane["lane"],
            "verdict": verdict,
            "counts": lane["counts"],
            "per_test": lane["per_test"],
        })

    # Overall precedence: a real failure dominates; then a blocked prerequisite
    # (distinct from failure); then empty; else pass.
    if not lanes:
        overall = "no_lanes"
    elif "fail" in verdicts:
        overall = "fail"
    elif "blocked" in verdicts:
        overall = "blocked"
    elif all(v == "empty" for v in verdicts):
        overall = "empty"
    else:
        overall = "pass"

    return {"overall": overall, "totals": totals, "lanes": lane_reports}


def render_markdown(summary: dict[str, Any], run_id: str) -> str:
    badge = {
        "pass": "✅ PASS",
        "fail": "❌ FAIL",
        "blocked": "🚧 BLOCKED (missing prerequisite, not a product failure)",
        "empty": "⚪ EMPTY (nothing executed)",
        "no_lanes": "⚪ NO LANES (no *-lane-summary.json found)",
    }.get(summary["overall"], summary["overall"].upper())
    t = summary["totals"]
    lines = [
        "# All Taption Tests — unified report",
        "",
        f"- run_id: `{run_id}`",
        f"- overall: **{badge}**",
        f"- totals: passed={t['passed']} failed={t['failed']} "
        f"skipped={t['skipped']} unknown={t['unknown']}",
        "",
        "## Lanes",
        "",
        "| Lane | Verdict | passed | failed | skipped | unknown |",
        "| --- | --- | ---: | ---: | ---: | ---: |",
    ]
    for lane in summary["lanes"]:
        c = lane["counts"]
        lines.append(
            f"| {lane['lane']} | {lane['verdict']} | "
            f"{c['passed']} | {c['failed']} | {c['skipped']} | {c['unknown']} |"
        )
    for lane in summary["lanes"]:
        lines += ["", f"### {lane['lane']} ({lane['verdict']})", ""]
        if not lane["per_test"]:
            lines.append("_no per-test detail_")
            continue
        for entry in lane["per_test"]:
            mark = {"passed": "✅", "failed": "❌", "skipped": "⏭️", "unknown": "❓"}.get(
                entry["outcome"], "?"
            )
            lines.append(f"- {mark} `{entry['name']}` — {entry['outcome']}")
    lines.append("")
    return "\n".join(lines)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report-root", type=Path, required=True)
    parser.add_argument("--run-id", default="")
    parser.add_argument(
        "--require-executed",
        action="store_true",
        help="exit non-zero when overall is 'empty'/'no_lanes' (nothing ran).",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    report_root = args.report_root.resolve()
    lanes = load_lane_summaries(report_root)
    summary = aggregate(lanes)
    run_id = args.run_id or report_root.name

    report_root.mkdir(parents=True, exist_ok=True)
    (report_root / "all-taption-tests-summary.json").write_text(
        json.dumps({"run_id": run_id, **summary}, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    markdown = render_markdown(summary, run_id)
    (report_root / "ALL_TAPTION_TESTS_REPORT.md").write_text(markdown, encoding="utf-8")
    print(markdown)

    if summary["overall"] == "fail":
        return 1
    if args.require_executed and summary["overall"] in ("empty", "no_lanes", "blocked"):
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
