#!/usr/bin/env python3
"""Fail-closed audit of the NLE project-compatibility report.

Action item: nle-project-compatibility-and-multiclip-editing.

Consumes the JSON emitted by ios/Scripts/write_nle_project_compatibility_report.py
and asserts, fail-closed, that undocumented third-party project formats
(LumaFusion .lfpackage, VLLO project) stay blocked, that no native-format
compatibility is claimed, that private bundle synthesis is not allowed, and that
connected-device multiclip touch proof is not prematurely marked present.

Schema note: `native_project_compatibility_claimed` and
`private_bundle_synthesis_allowed` are emitted PER undocumented-format gate
(inside `undocumented_project_format_gates.<format>`), not at the report root, so
this audit asserts them on every undocumented gate.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from typing import Any


DEFAULT_GENERATOR = Path("ios/Scripts/write_nle_project_compatibility_report.py")
EXPECTED_SCHEMA = "taption.nle_project_compatibility_report.v1"
BLOCKED_STATUS = "blocked_undocumented_project_format"
UNDOCUMENTED_GATE_KEYS = ["lumafusion_lfpackage", "vllo_project"]
DEVICE_PROOF_KEY = "connected_device_multiclip_touch_proof_present"


def generate_report(repo_root: Path, generator_path: Path) -> dict[str, Any]:
    """Run the report generator into a throwaway temp file and return the report."""
    with tempfile.TemporaryDirectory(prefix="taption-nle-compat-audit-") as temp:
        output = Path(temp) / "report.json"
        subprocess.run(
            [
                sys.executable,
                str(generator_path),
                "--repo-root",
                str(repo_root),
                "--output",
                str(output),
            ],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        return json.loads(output.read_text(encoding="utf-8"))


def analyze_report(report: dict[str, Any], source: str) -> dict[str, Any]:
    failures: list[dict[str, Any]] = []

    def fail(gate: str, expected: Any, actual: Any) -> None:
        failures.append({"gate": gate, "expected": expected, "actual": actual})

    if report.get("schema") != EXPECTED_SCHEMA:
        fail("schema", EXPECTED_SCHEMA, report.get("schema"))

    gates = report.get("undocumented_project_format_gates")
    if not isinstance(gates, dict):
        fail("undocumented_project_format_gates", "object", type(gates).__name__)
        gates = {}

    native_compatibility_claimed_anywhere = False
    private_bundle_synthesis_allowed_anywhere = False
    gate_statuses: dict[str, Any] = {}

    for key in UNDOCUMENTED_GATE_KEYS:
        gate = gates.get(key)
        if not isinstance(gate, dict):
            fail(f"undocumented_project_format_gates.{key}", "object", gate)
            gate_statuses[key] = None
            continue
        gate_statuses[key] = gate.get("status")
        if gate.get("status") != BLOCKED_STATUS:
            fail(f"{key}.status", BLOCKED_STATUS, gate.get("status"))
        if gate.get("native_project_compatibility_claimed") is not False:
            fail(
                f"{key}.native_project_compatibility_claimed",
                False,
                gate.get("native_project_compatibility_claimed"),
            )
        if gate.get("native_project_compatibility_claimed") is True:
            native_compatibility_claimed_anywhere = True
        if gate.get("private_bundle_synthesis_allowed") is not False:
            fail(
                f"{key}.private_bundle_synthesis_allowed",
                False,
                gate.get("private_bundle_synthesis_allowed"),
            )
        if gate.get("private_bundle_synthesis_allowed") is True:
            private_bundle_synthesis_allowed_anywhere = True

    device_proof_present = report.get(DEVICE_PROOF_KEY) is True
    if report.get(DEVICE_PROOF_KEY) is not False:
        fail(DEVICE_PROOF_KEY, False, report.get(DEVICE_PROOF_KEY))

    status = "pass" if not failures else "fail"
    fail_closed_ready = (
        not failures
        and not native_compatibility_claimed_anywhere
        and not private_bundle_synthesis_allowed_anywhere
        and not device_proof_present
    )

    if fail_closed_ready:
        report_line = (
            "PASS NLE project-compatibility fail-closed: lumafusion_lfpackage & "
            "vllo_project blocked_undocumented_project_format; no native-format "
            "compatibility claimed; connected-device multiclip touch proof NOT present."
        )
    else:
        report_line = "BLOCKED NLE project-compatibility fail-closed gate: " + "; ".join(
            f"{item['gate']} (expected {item['expected']!r}, got {item['actual']!r})"
            for item in failures
        ) + "."

    return {
        "status": status,
        "nle_project_compatibility_fail_closed_ready": fail_closed_ready,
        "source": source,
        "schema": report.get("schema"),
        "undocumented_gate_statuses": gate_statuses,
        "native_project_compatibility_claimed_anywhere": native_compatibility_claimed_anywhere,
        "private_bundle_synthesis_allowed_anywhere": private_bundle_synthesis_allowed_anywhere,
        "connected_device_multiclip_touch_proof_present": device_proof_present,
        "failures": failures,
        "report_line": report_line,
        "notes": [
            "Undocumented third-party project formats stay blocked until documented schema, "
            "vendor permission, and accepted user-owned export samples exist.",
            "Connected-device multiclip touch proof is a separate gate and must stay absent here.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--report",
        default=None,
        help="Path to an existing report JSON. If omitted, the generator is run into a temp file.",
    )
    parser.add_argument(
        "--generator",
        default=str(DEFAULT_GENERATOR),
        help="Path to write_nle_project_compatibility_report.py",
    )
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Explicitly require the fail-closed contract to hold.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    if args.report is not None:
        report_path = Path(args.report)
        if not report_path.is_absolute():
            report_path = repo_root / report_path
        report = json.loads(report_path.read_text(encoding="utf-8"))
        source = str(report_path)
    else:
        generator_path = Path(args.generator)
        if not generator_path.is_absolute():
            generator_path = repo_root / generator_path
        report = generate_report(repo_root, generator_path)
        source = "generated:" + str(generator_path)

    result = analyze_report(report, source)
    print(json.dumps(result, indent=2, sort_keys=True))
    print(result["report_line"], file=sys.stderr)
    if args.require_pass:
        return 0 if result["status"] == "pass" and result["nle_project_compatibility_fail_closed_ready"] else 5
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
