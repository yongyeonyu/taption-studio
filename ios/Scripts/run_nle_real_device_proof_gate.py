#!/usr/bin/env python3
"""Run or prepare the Complete NLE real-device proof gate."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any


DEFAULT_FINAL_GATE_ARGS = [
    "--require-fresh",
    "--min-playback-samples",
    "5",
    "--min-render-packet-samples",
    "5",
    "--min-display-fps",
    "120",
    "--require-observer-source-bound",
    "--require-display-observer-decoupled",
    "--require-codec-route",
    "--require-static-dynamic-render-evidence",
    "--max-cpu-p95",
    "65",
    "--require-frame-drop-evidence",
    "--max-frame-drop-count",
    "0",
    "--require-cache-rebuild-counter-evidence",
    "--max-cache-rebuild-events",
    "1",
    "--max-playback-cache-rebuild-events",
    "0",
    "--require-swiftui-publish-counter-evidence",
    "--max-swiftui-publish-events",
    "0",
]


def run_command(command: list[str], output_path: Path | None = None) -> dict[str, Any]:
    completed = subprocess.run(
        command,
        check=False,
        text=True,
        capture_output=True,
    )
    if output_path is not None:
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(
            completed.stdout + completed.stderr,
            encoding="utf-8",
        )
    return {
        "command": command,
        "exit_code": completed.returncode,
        "stdout": completed.stdout,
        "stderr": completed.stderr,
        "output_path": str(output_path) if output_path else None,
    }


def current_git_sha(repo_root: Path) -> str | None:
    result = run_command(["git", "-C", str(repo_root), "rev-parse", "HEAD"])
    if result["exit_code"] != 0:
        return None
    return str(result["stdout"]).strip()


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def current_project_version(repo_root: Path) -> dict[str, str | None]:
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    marketing = re.search(r"MARKETING_VERSION = ([^;]+);", project_text)
    build = re.search(r"CURRENT_PROJECT_VERSION = ([^;]+);", project_text)
    return {
        "version": marketing.group(1).strip() if marketing else None,
        "build": build.group(1).strip() if build else None,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--run-id", default="nle-real-device-proof-gate")
    parser.add_argument(
        "--latest-log",
        help=(
            "Latest Taption device log (collected directly from the app "
            "container, e.g. via Scripts/collect_device_automation_log.sh). "
            "Required for a proved run; the retired iCloud TaptionLogs "
            "fallback is gone."
        ),
    )
    parser.add_argument("--input-log", help="Optional input interaction log")
    parser.add_argument("--manifest", help="Output manifest path")
    parser.add_argument(
        "--require-proof",
        action="store_true",
        help="Exit 5 when no analyzable real-device log is available.",
    )
    parser.add_argument(
        "--final-gate",
        action="store_true",
        help="Use strict final-run analyzer gates for NLE completion claims.",
    )
    parser.add_argument("--expected-version")
    parser.add_argument("--expected-build")
    parser.add_argument(
        "--no-current-project-version-default",
        action="store_true",
        help=(
            "Do not auto-pin --expected-version/--expected-build from the current "
            "project settings when --final-gate is used."
        ),
    )
    parser.add_argument(
        "--analyzer-arg",
        action="append",
        default=[],
        help="Extra argument forwarded to analyze_device_timeline_log.py. Repeat for multiple args.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    ios_root = repo_root / "ios"
    log_dir = ios_root / "Reports/Logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = Path(args.manifest) if args.manifest else log_dir / f"{args.run_id}-manifest.json"
    if not manifest_path.is_absolute():
        manifest_path = repo_root / manifest_path
    device_list_log = log_dir / f"{args.run_id}-devices.log"
    analysis_log = log_dir / f"{args.run_id}-analysis.txt"

    list_devices = ios_root / "Scripts/list_test_devices.sh"
    device_result = run_command([str(list_devices)], device_list_log) if list_devices.exists() else {
        "command": [str(list_devices)],
        "exit_code": 127,
        "stdout": "",
        "stderr": "missing list_test_devices.sh",
        "output_path": str(device_list_log),
    }

    # Owner 2026-07-29: the iCloud TaptionLogs export gate is retired — device
    # logs are collected straight from the app container
    # (Scripts/collect_device_automation_log.sh / devicectl copy from), so the
    # latest log must be passed explicitly; no iCloud fallback discovery.
    latest_log = Path(args.latest_log).expanduser() if args.latest_log else None
    input_log = Path(args.input_log).expanduser() if args.input_log else None
    analyzer_result: dict[str, Any] | None = None
    status = "unavailable"
    is_real_device_proof = False
    project_version = current_project_version(repo_root)
    expected_version = args.expected_version
    expected_build = args.expected_build
    expected_value_sources = {
        "version": "explicit" if expected_version else None,
        "build": "explicit" if expected_build else None,
    }
    if args.final_gate and not args.no_current_project_version_default:
        if not expected_version and project_version.get("version"):
            expected_version = project_version["version"]
            expected_value_sources["version"] = "current_project"
        if not expected_build and project_version.get("build"):
            expected_build = project_version["build"]
            expected_value_sources["build"] = "current_project"
    expected_source_values = {
        source for source in expected_value_sources.values() if source is not None
    }
    expected_source = (
        expected_source_values.pop() if len(expected_source_values) == 1 else "mixed"
    ) if expected_source_values else None
    analyzer_args: list[str] | None = None

    if latest_log is not None and latest_log.exists():
        analyzer = ios_root / "Scripts/analyze_device_timeline_log.py"
        analyzer_args = [sys.executable, str(analyzer), "--latest", str(latest_log)]
        if input_log is not None:
            analyzer_args.extend(["--input", str(input_log)])
        if expected_version:
            analyzer_args.extend(["--expected-version", expected_version])
        if expected_build:
            analyzer_args.extend(["--expected-build", expected_build])
        if args.final_gate:
            analyzer_args.extend(DEFAULT_FINAL_GATE_ARGS)
        analyzer_args.extend(args.analyzer_arg)

        analyzer_result = run_command(analyzer_args, analysis_log)
        if analyzer_result["exit_code"] == 0:
            status = "proved"
            is_real_device_proof = True
        else:
            status = "analysis_failed"

    manifest = {
        "run_id": args.run_id,
        "git_sha": current_git_sha(repo_root),
        "status": status,
        "is_real_device_proof": is_real_device_proof,
        "require_proof": args.require_proof,
        "final_gate": args.final_gate,
        "current_project_version": project_version,
        "expected_version": expected_version,
        "expected_build": expected_build,
        "expected_version_source": expected_source,
        "expected_value_sources": expected_value_sources,
        "analyzer_args": analyzer_args,
        "default_final_gate_args": DEFAULT_FINAL_GATE_ARGS if args.final_gate else [],
        "device_list_log": str(device_list_log),
        "device_list_exit_code": device_result["exit_code"],
        "latest_log": str(latest_log) if latest_log else None,
        "input_log": str(input_log) if input_log else None,
        "analysis_log": str(analysis_log) if analyzer_result else None,
        "analysis_exit_code": analyzer_result["exit_code"] if analyzer_result else None,
        "proof_boundary": [
            "status=proved requires an analyzer-passing current real-device log",
            "status=unavailable is not behavior or performance proof",
            "simulator/non-device proof cannot close this gate",
        ],
    }
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(manifest, indent=2, sort_keys=True))

    if status == "proved":
        return 0
    if args.require_proof:
        return 5
    if status == "analysis_failed":
        return 4
    return 0


if __name__ == "__main__":
    sys.exit(main())
