#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path
from typing import Any


EXPECTED_SCHEMA = "aiss_taption.subtitle_learning_policy.v1"
EXPECTED_PROFILE_ID = "korean_lora_deep_v1"
EXPECTED_LIBRARY_VERSION = "1.0.0"


def load_policy(path: Path) -> tuple[dict[str, Any], str]:
    raw = path.read_bytes()
    payload = json.loads(raw)
    if payload.get("schema") != EXPECTED_SCHEMA:
        raise ValueError("unsupported shared subtitle policy schema")
    if payload.get("profile_id") != EXPECTED_PROFILE_ID:
        raise ValueError("unsupported shared subtitle policy profile")
    return payload, hashlib.sha256(raw).hexdigest()


def snapshot_values(payload: dict[str, Any], source_hash: str) -> dict[str, Any]:
    packaging = payload["packaging"]
    selection = payload["selection"]
    line_break = payload["line_break"]
    split = payload["split"]
    merge = payload["merge"]
    gap_bridge = payload["gap_bridge"]
    benchmark = payload["benchmark"]
    timing_priority = payload["timing_priority"]
    target_min = int(packaging["target_compact_chars_min"])
    target_max = int(packaging["target_compact_chars_max"])
    return {
        "libraryVersion": payload["policy_version"],
        "schema": payload["schema"],
        "profileID": payload["profile_id"],
        "sourceSHA256": source_hash,
        "learningBatchReady": bool(payload["learning_batch_ready"]),
        "targetCompactCharsMin": target_min,
        "targetCompactCharsMax": target_max,
        "learnedTargetCompactChars": round((target_min + target_max) / 2),
        "hardMaxCompactChars": int(packaging["hard_max_compact_chars"]),
        "hardMaxDurationMinSec": float(packaging["hard_max_duration_min_sec"]),
        "hardMaxDurationSec": float(packaging["hard_max_duration_sec"]),
        "minDurationSec": float(packaging["min_duration_sec"]),
        "maxCPS": float(packaging["max_cps"]),
        "maxDisplayLines": int(packaging["max_display_lines"]),
        "orphanLineMaxChars": int(packaging["orphan_line_max_chars"]),
        "wordGapBreakSec": float(packaging["word_gap_break_sec"]),
        "minimumCoverageRatio": float(selection["minimum_coverage_ratio"]),
        "maximumGapP95Sec": float(selection["maximum_gap_p95_sec"]),
        "naturalBreakMinCompactChars": int(line_break["natural_break_min_compact_chars"]),
        "preferredLineBreakSuffixes": line_break["preferred_suffixes"],
        "lineBreakFallback": line_break["fallback"],
        "lineBreakPreservesSourceOrder": bool(line_break["preserve_source_order"]),
        "splitPrefersNaturalBoundary": bool(split["prefer_natural_boundary"]),
        "splitFallback": split["fallback"],
        "splitPreservesSourceText": bool(split["preserve_source_text"]),
        "splitPreservesSourceOrder": bool(split["preserve_source_order"]),
        "mergeEnabledForShortPackets": bool(merge["enabled_for_short_packets"]),
        "mergeRequiresSameScope": bool(merge["require_same_scope"]),
        "mergeRequiresSameSpeaker": bool(merge["require_same_speaker"]),
        "mergeMaximumGapSec": float(merge["maximum_gap_sec"]),
        "mergeStrongTerminalSuffixes": merge["strong_terminal_suffixes"],
        "mergeRespectsHardMaxChars": bool(merge["respect_hard_max_chars"]),
        "mergeRespectsHardMaxDuration": bool(merge["respect_hard_max_duration"]),
        "maximumGapBridgeSec": float(gap_bridge["maximum_gap_sec"]),
        "gapBridgeDirection": gap_bridge["direction"],
        "gapBridgeRequiresSameScope": bool(gap_bridge["require_same_scope"]),
        "highestTimingPriority": timing_priority["order"][0],
        "timingPriorityOrder": timing_priority["order"],
        "immutableCutAlignedEdges": bool(timing_priority["immutable_cut_aligned_edges"]),
        "forbidsGapBridgeAcrossExactCut": bool(timing_priority["gap_bridge_must_not_cross_cut"]),
        "parentheticalTextScore": benchmark["parenthetical_text_score"],
        "benchmarkPrimaryMetrics": benchmark["primary_metrics"],
    }


def swift_literal(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return "[" + ", ".join(swift_literal(item) for item in value) + "]"
    return str(value)


def verify_snapshot(snapshot_path: Path, values: dict[str, Any]) -> list[str]:
    source = snapshot_path.read_text(encoding="utf-8")
    failures: list[str] = []
    for key, expected in values.items():
        if isinstance(expected, list):
            for item in expected:
                if swift_literal(item) not in source:
                    failures.append(f"{key} missing item {item!r}")
            continue
        pattern = rf"static let {re.escape(key)}(?:\s*:\s*[^=]+)?\s*=\s*{re.escape(swift_literal(expected))}"
        if re.search(pattern, source) is None:
            failures.append(f"{key} mismatch: expected {expected!r}")
    return failures


def bridge_fixture_case(case: dict[str, Any], policy: dict[str, Any]) -> list[float]:
    rows = [dict(row) for row in case["rows"]]
    grouped: dict[tuple[str, str | None], list[dict[str, Any]]] = {}
    for row in rows:
        grouped.setdefault((row["scope"], row.get("cut")), []).append(row)

    eligible: set[tuple[str, str | None]] = set()
    for scope, scope_rows in grouped.items():
        scope_rows.sort(key=lambda row: (float(row["start"]), float(row["end"])))
        if len(scope_rows) < 2:
            continue
        span = float(scope_rows[-1]["end"]) - float(scope_rows[0]["start"])
        if span <= 0:
            continue
        covered = sum(max(0.0, float(row["end"]) - float(row["start"])) for row in scope_rows)
        gaps = [
            max(0.0, float(right["start"]) - float(left["end"]))
            for left, right in zip(scope_rows, scope_rows[1:])
            if float(right["start"]) > float(left["end"])
        ]
        sorted_gaps = sorted(gaps)
        rank = max(0, int(__import__("math").ceil(len(sorted_gaps) * 0.95)) - 1)
        gap_p95 = sorted_gaps[rank] if sorted_gaps else 0.0
        if (
            covered / span >= float(policy["selection"]["minimum_coverage_ratio"])
            and gap_p95 <= float(policy["selection"]["maximum_gap_p95_sec"])
        ):
            eligible.add(scope)

    maximum_gap = float(policy["gap_bridge"]["maximum_gap_sec"])
    for left, right in zip(rows, rows[1:]):
        scope = (left["scope"], left.get("cut"))
        gap = float(right["start"]) - float(left["end"])
        if scope in eligible and scope == (right["scope"], right.get("cut")) and 0 < gap <= maximum_gap:
            left["end"] = float(right["start"])
    return [float(row["end"]) for row in rows]


def _compact_count(text: str) -> int:
    return sum(1 for character in text if not character.isspace())


def _normalized_text(text: str) -> str:
    return " ".join(text.replace(".", "").split())


def _scope_is_near_contiguous(rows: list[dict[str, Any]], policy: dict[str, Any]) -> bool:
    ordered = sorted(rows, key=lambda row: (float(row["start"]), float(row["end"])))
    if len(ordered) < 2:
        return False
    span = float(ordered[-1]["end"]) - float(ordered[0]["start"])
    if span <= 0:
        return False
    covered = sum(max(0.0, float(row["end"]) - float(row["start"])) for row in ordered)
    gaps = sorted(
        float(right["start"]) - float(left["end"])
        for left, right in zip(ordered, ordered[1:])
        if float(right["start"]) > float(left["end"])
    )
    rank = max(0, int(__import__("math").ceil(len(gaps) * 0.95)) - 1)
    gap_p95 = gaps[rank] if gaps else 0.0
    return (
        covered / span >= float(policy["selection"]["minimum_coverage_ratio"])
        and gap_p95 <= float(policy["selection"]["maximum_gap_p95_sec"])
    )


def _split_packaging_text(text: str, policy: dict[str, Any]) -> list[str]:
    packaging = policy["packaging"]
    line_break = policy["line_break"]
    preferred_min = int(packaging["target_compact_chars_min"])
    preferred_max = int(packaging["target_compact_chars_max"])
    hard_max = int(packaging["hard_max_compact_chars"])
    natural_min = int(line_break["natural_break_min_compact_chars"])
    suffixes = tuple(line_break["preferred_suffixes"])
    words = _normalized_text(text).split()
    chunks: list[str] = []
    current = ""
    for index, word in enumerate(words):
        if _compact_count(word) > hard_max:
            if current:
                chunks.append(current)
                current = ""
            chunks.extend(word[offset : offset + hard_max] for offset in range(0, len(word), hard_max))
            continue
        if not current:
            current = word
            continue
        remaining = sum(_compact_count(value) for value in words[index:])
        if _compact_count(current) >= natural_min and current.endswith(suffixes) and remaining > 4:
            chunks.append(current)
            current = word
            continue
        candidate = f"{current} {word}"
        candidate_count = _compact_count(candidate)
        if candidate_count <= preferred_max or (
            _compact_count(current) < preferred_min and candidate_count <= hard_max
        ):
            current = candidate
        else:
            chunks.append(current)
            current = word
    if current:
        chunks.append(current)
    return chunks


def packaging_fixture_case(case: dict[str, Any], policy: dict[str, Any]) -> list[str]:
    rows = sorted((dict(row) for row in case["rows"]), key=lambda row: (row["start"], row["end"]))
    grouped: dict[tuple[str, str | None], list[dict[str, Any]]] = {}
    for row in rows:
        row["text"] = _normalized_text(str(row["text"]))
        grouped.setdefault((row["scope"], row.get("cut")), []).append(row)
    near_scopes = {scope for scope, values in grouped.items() if _scope_is_near_contiguous(values, policy)}

    merged: list[dict[str, Any]] = []
    packaging = policy["packaging"]
    merge = policy["merge"]
    for row in rows:
        if not merged:
            merged.append(row)
            continue
        left = merged[-1]
        same_scope = (left["scope"], left.get("cut")) == (row["scope"], row.get("cut"))
        same_speaker = left.get("speaker") == row.get("speaker")
        terminal = str(left["text"]).endswith(tuple(merge["strong_terminal_suffixes"]))
        gap = float(row["start"]) - float(left["end"])
        duplicate = left["text"] == row["text"]
        gap_ok = 0 <= gap <= float(merge["maximum_gap_sec"]) or (
            duplicate and float(row["start"]) <= float(left["end"])
        )
        duration_fragment = (
            float(left["end"]) - float(left["start"]) < float(packaging["min_duration_sec"])
            or float(row["end"]) - float(row["start"]) < float(packaging["min_duration_sec"])
        )
        fragments_only = (row["scope"], row.get("cut")) in near_scopes
        combined_text = left["text"] if duplicate else f"{left['text']} {row['text']}"
        char_limit = (
            int(packaging["hard_max_compact_chars"])
            if duration_fragment
            or _compact_count(left["text"]) <= max(2, int(int(packaging["target_compact_chars_max"]) * 0.45))
            or _compact_count(row["text"]) <= max(2, int(int(packaging["target_compact_chars_max"]) * 0.45))
            else int(packaging["target_compact_chars_max"])
        )
        can_merge = (
            same_scope
            and same_speaker
            and not terminal
            and gap_ok
            and (not fragments_only or duplicate or duration_fragment)
            and max(float(left["end"]), float(row["end"])) - float(left["start"])
            <= float(packaging["hard_max_duration_sec"])
            and _compact_count(combined_text) <= char_limit
        )
        if can_merge:
            left["end"] = max(float(left["end"]), float(row["end"]))
            left["text"] = combined_text
        else:
            merged.append(row)

    return [chunk for row in merged for chunk in _split_packaging_text(str(row["text"]), policy)]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--snapshot", type=Path, required=True)
    parser.add_argument("--fixture", type=Path)
    parser.add_argument("--packaging-fixture", type=Path)
    args = parser.parse_args()

    policy, source_hash = load_policy(args.source)
    values = snapshot_values(policy, source_hash)
    failures = verify_snapshot(args.snapshot, values)
    if args.fixture:
        fixture = json.loads(args.fixture.read_text(encoding="utf-8"))
        if fixture.get("profile_id") != policy.get("profile_id"):
            failures.append("fixture profile id mismatch")
        for case in fixture.get("cases", []):
            actual = bridge_fixture_case(case, policy)
            expected = [float(value) for value in case["expected_ends"]]
            if actual != expected:
                failures.append(f"fixture {case['id']} mismatch: {actual!r} != {expected!r}")
    if args.packaging_fixture:
        fixture = json.loads(args.packaging_fixture.read_text(encoding="utf-8"))
        if fixture.get("profile_id") != policy.get("profile_id"):
            failures.append("packaging fixture profile id mismatch")
        for case in fixture.get("cases", []):
            actual = packaging_fixture_case(case, policy)
            expected = [str(value) for value in case["expected_texts"]]
            if actual != expected:
                failures.append(f"packaging fixture {case['id']} mismatch: {actual!r} != {expected!r}")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1
    print(f"Shared subtitle policy snapshot OK: {source_hash}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
