#!/usr/bin/env python3
"""Reactive-body re-eval CPU benchmark gate (LumaFusion perf overhaul).

Operationalizes docs/nle_engine/NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707.md
into a runnable, fail-closed acceptance contract. The audit's confirmed learning:
the timeline CPU bottleneck is NOT final rasterization but the per-tick / per-scroll
reactive SwiftUI body re-evaluation — specifically (A) heavy cache key/signature
structs built on EVERY body eval regardless of cache hit, and (B) a per-tick
``Task { @MainActor }`` heap allocation on the playback time-observer path.

This gate compares a flag-off (legacy baseline) device run against a flag-on
(overhaul candidate) run and fails closed unless the candidate strictly reduces
the wasted work:

  1. cache builds per body eval  (flag-on <= flag-off, for each audited cache)
  2. per-tick main-hop Task allocations per playback tick  (flag-on <= threshold, default 0)

REQUIRED INSTRUMENTATION (Dex render-core adds these automation-log rows; until
they are emitted the gate fails closed with a clear message):

  event ``nle_reactive_body_eval``       fields: {flag_state: "on"|"off"}
  event ``nle_cache_build``              fields: {flag_state, cache: <name>, hit: bool}
  event ``nle_playback_tick``            fields: {flag_state}
  event ``nle_playback_tick_mainhop``    fields: {flag_state, allocated: bool}

``cache`` names are the seven audited caches, e.g. ``visibleLayoutCache``,
``blockCollectionCache``, ``textLayoutPassCache``, ``staticTextRasterCache``,
``staticTextSurfaceCache``, ``staticFillSurfaceCache``, ``staticRenderSignature``.

Exit codes: 0 = candidate improves (or ties) on every metric; 5 = regression,
missing instrumentation, or ambiguous input. Always prints a JSON summary.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


AUDITED_CACHES = [
    "visibleLayoutCache",
    "blockCollectionCache",
    "textLayoutPassCache",
    "staticTextRasterCache",
    "staticTextSurfaceCache",
    "staticFillSurfaceCache",
    "staticRenderSignature",
]


def _iter_rows(text: str, allow_invalid: bool):
    for line_number, line in enumerate(text.splitlines(), start=1):
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except json.JSONDecodeError:
            if allow_invalid:
                continue
            raise ValueError(f"invalid JSON at line {line_number}")
        if isinstance(obj, dict):
            yield obj


def _event(row: dict) -> str:
    # Tolerate both a flat {"event": ...} shape and a [name, fields] pair shape.
    if "event" in row:
        return str(row.get("event", ""))
    return str(row.get("name", ""))


def _fields(row: dict) -> dict:
    fields = row.get("fields")
    return fields if isinstance(fields, dict) else row


def summarize(text: str, allow_invalid: bool = False) -> dict:
    """Reduce one run's JSONL log into per-flag-state counters."""
    states: dict[str, dict] = {}

    def state_bucket(flag_state: str) -> dict:
        return states.setdefault(
            flag_state,
            {
                "body_evals": 0,
                "cache_builds": {name: 0 for name in AUDITED_CACHES},
                "cache_builds_other": 0,
                "playback_ticks": 0,
                "mainhop_allocations": 0,
            },
        )

    for row in _iter_rows(text, allow_invalid):
        event = _event(row)
        fields = _fields(row)
        flag_state = str(fields.get("flag_state", "")).lower()
        if flag_state not in ("on", "off"):
            continue
        bucket = state_bucket(flag_state)
        if event == "nle_reactive_body_eval":
            bucket["body_evals"] += 1
        elif event == "nle_cache_build":
            cache = str(fields.get("cache", ""))
            if cache in bucket["cache_builds"]:
                bucket["cache_builds"][cache] += 1
            else:
                bucket["cache_builds_other"] += 1
        elif event == "nle_playback_tick":
            bucket["playback_ticks"] += 1
        elif event == "nle_playback_tick_mainhop":
            if bool(fields.get("allocated", False)):
                bucket["mainhop_allocations"] += 1
    return states


def _per_eval(bucket: dict, cache: str) -> float:
    evals = bucket["body_evals"]
    if evals <= 0:
        return float("inf")
    return bucket["cache_builds"][cache] / evals


def _alloc_per_tick(bucket: dict) -> float:
    ticks = bucket["playback_ticks"]
    if ticks <= 0:
        return float("inf")
    return bucket["mainhop_allocations"] / ticks


def evaluate(baseline: dict, candidate: dict, max_alloc_per_tick: float) -> dict:
    """Compare two summaries. Fail closed on missing state or any regression."""
    findings: list[str] = []

    base_off = baseline.get("off")
    cand_on = candidate.get("on")
    if base_off is None or base_off["body_evals"] <= 0:
        findings.append("baseline_missing_flag_off_body_evals")
    if cand_on is None or cand_on["body_evals"] <= 0:
        findings.append("candidate_missing_flag_on_body_evals")

    cache_deltas: dict[str, dict] = {}
    if base_off and cand_on and base_off["body_evals"] > 0 and cand_on["body_evals"] > 0:
        for cache in AUDITED_CACHES:
            off_rate = _per_eval(base_off, cache)
            on_rate = _per_eval(cand_on, cache)
            improved = on_rate <= off_rate + 1e-9
            cache_deltas[cache] = {
                "flag_off_builds_per_eval": off_rate,
                "flag_on_builds_per_eval": on_rate,
                "improved": improved,
            }
            if not improved:
                findings.append(f"cache_regressed:{cache}")

    alloc = None
    if cand_on and cand_on["playback_ticks"] > 0:
        on_alloc = _alloc_per_tick(cand_on)
        alloc = {
            "flag_on_alloc_per_tick": on_alloc,
            "max_alloc_per_tick": max_alloc_per_tick,
            "within_budget": on_alloc <= max_alloc_per_tick + 1e-9,
        }
        if not alloc["within_budget"]:
            findings.append("mainhop_alloc_per_tick_over_budget")
    else:
        findings.append("candidate_missing_flag_on_playback_ticks")

    return {
        "cache_builds_per_eval": cache_deltas,
        "mainhop_alloc": alloc,
        "findings": findings,
        "reactive_body_reeval_improved": not findings,
    }


def parse_args(argv=None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", required=True, help="flag-off (legacy) run JSONL log")
    parser.add_argument("--candidate", required=True, help="flag-on (overhaul) run JSONL log")
    parser.add_argument(
        "--max-alloc-per-tick",
        type=float,
        default=0.0,
        help="max per-tick main-hop Task allocations allowed on flag-on (default 0)",
    )
    parser.add_argument("--allow-invalid-json", action="store_true")
    return parser.parse_args(argv)


def main(argv=None) -> int:
    args = parse_args(argv)
    baseline = summarize(Path(args.baseline).read_text(), args.allow_invalid_json)
    candidate = summarize(Path(args.candidate).read_text(), args.allow_invalid_json)
    result = evaluate(baseline, candidate, args.max_alloc_per_tick)
    print(json.dumps(result, indent=2, sort_keys=True))
    # Fail closed by default: any missing instrumentation or regression exits 5.
    return 0 if result["reactive_body_reeval_improved"] else 5


if __name__ == "__main__":
    sys.exit(main())
