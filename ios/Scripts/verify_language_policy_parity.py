#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any


EXPECTED_VERSION = "01.02.00"
EXPECTED_BUNDLE_SHA256 = "7aaf2f4d25d48135e0d5569ac4a4e9f76c74a07ad4ff98de3a01adeea2846c55"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_json(path: Path) -> dict[str, Any]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict):
        raise ValueError(f"expected JSON object: {path}")
    return payload


def strip_sentence_final_ascii_periods(text: str) -> str:
    rows: list[str] = []
    for line in text.split("\n"):
        trailing = line[len(line.rstrip(" \t")) :]
        body = line.rstrip(" \t")
        if body.endswith(".") and not body.endswith(".."):
            body = body[:-1]
        rows.append(body + trailing)
    return "\n".join(rows)


def verify(artifact_root: Path, canonical_root: Path | None = None) -> dict[str, Any]:
    manifest = load_json(artifact_root / "language_policy_manifest.json")
    registry = load_json(artifact_root / "language_policy_registry_v1.json")
    if manifest.get("policy_version") != EXPECTED_VERSION:
        raise ValueError("policy version mismatch")
    if registry.get("policy_version") != EXPECTED_VERSION:
        raise ValueError("registry version mismatch")

    expected_hashes = dict(manifest.get("files") or {})
    actual_hashes = {
        filename: sha256(artifact_root / filename)
        for filename in expected_hashes
    }
    if actual_hashes != expected_hashes:
        raise ValueError("profile file hash mismatch")
    canonical = json.dumps(
        actual_hashes,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    bundle_hash = hashlib.sha256(canonical).hexdigest()
    if bundle_hash != manifest.get("bundle_sha256") or bundle_hash != EXPECTED_BUNDLE_SHA256:
        raise ValueError("bundle hash mismatch")

    aliases = dict(registry.get("language_aliases") or {})
    profiles = dict(registry.get("language_profiles") or {})
    korean = dict(profiles.get("kor") or {})
    if any(aliases.get(alias) != "kor" for alias in ("ko", "ko-kr", "kor", "korean")):
        raise ValueError("Korean alias routing mismatch")
    if korean != {"lora_policy_id": "kor_lora", "dl_policy_id": "kor_dl"}:
        raise ValueError("Korean profile pair mismatch")

    generic = load_json(artifact_root / "generic_policy.json")
    packaging = dict(generic.get("packaging") or {})
    generic_timing = dict(generic.get("timing") or {})
    line_break = dict(generic.get("line_break") or {})
    if (
        generic.get("character_scale_from_korean") != 1.5
        or packaging.get("target_compact_chars_min") != 24
        or packaging.get("target_compact_chars_max") != 30
        or packaging.get("hard_max_compact_chars") != 39
        or packaging.get("orphan_line_max_chars") != 6
        or generic_timing.get("max_cps") != 10.0
        or generic_timing.get("hard_max_duration_min_sec") != 2.8
        or generic_timing.get("hard_max_duration_sec") != 3.2
        or generic_timing.get("min_duration_sec") != 0.3
        or generic_timing.get("word_gap_break_sec") != 0.65
        or line_break.get("natural_break_min_compact_chars") != 14
        or line_break.get("use_language_specific_boundary_lexicon") is not False
    ):
        raise ValueError("generic 1.5x contract mismatch")

    kor_lora = load_json(artifact_root / "kor_lora.json")
    lexicon = dict(kor_lora.get("boundary_lexicon") or {})
    if not lexicon.get("preferred_after") or not lexicon.get("avoid_after") or not lexicon.get("preferred_context"):
        raise ValueError("Korean boundary lexicon missing")
    kor_dl = load_json(artifact_root / "kor_dl.json")
    timing = dict(kor_dl.get("timing_priority") or {})
    if kor_dl.get("text_mutation_allowed") is not False:
        raise ValueError("Korean DL text mutation must be disabled")
    if timing.get("order", [None])[0] != "cut_exact":
        raise ValueError("cut_exact must remain first")
    if timing.get("immutable_cut_aligned_edges") is not True or timing.get("gap_bridge_must_not_cross_cut") is not True:
        raise ValueError("cut immutability contract mismatch")

    symbol_probe = "버전 1.2.3에서 3.14입니다.\nmail@example.com.\n말줄임...\n전각。"
    expected_symbol_probe = "버전 1.2.3에서 3.14입니다\nmail@example.com\n말줄임...\n전각。"
    if strip_sentence_final_ascii_periods(symbol_probe) != expected_symbol_probe:
        raise ValueError("terminal-period contract mismatch")

    canonical_byte_parity = None
    if canonical_root is not None:
        canonical_byte_parity = all(
            (artifact_root / filename).read_bytes() == (canonical_root / filename).read_bytes()
            for filename in ["language_policy_manifest.json", *sorted(expected_hashes)]
        )
        if not canonical_byte_parity:
            raise ValueError("canonical byte parity mismatch")

    return {
        "policy_version": EXPECTED_VERSION,
        "bundle_sha256": bundle_hash,
        "file_count": len(actual_hashes),
        "korean_profile": "kor_lora+kor_dl",
        "generic_profile": "generic_policy",
        "canonical_byte_parity": canonical_byte_parity,
        "status": "PASS",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--artifact-root",
        type=Path,
        default=Path(__file__).resolve().parents[1]
        / "Packages"
        / "TaptionSubtitlePolicy"
        / "PolicyArtifacts",
    )
    parser.add_argument("--canonical-root", type=Path)
    args = parser.parse_args()
    print(json.dumps(verify(args.artifact_root, args.canonical_root), ensure_ascii=False, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
