#!/usr/bin/env python3
"""Audit the NLE software-codec release gate.

This script does not decide legal compliance. It records local evidence and
fails the release-ready gate until explicit product/legal/device proof markers
exist.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
from typing import Any


RELEASE_MARKERS = {
    "license_notice_approved": "software_codec_license_notice_status=approved",
    "binary_size_review_approved": "software_codec_binary_size_review_status=approved",
    "app_store_review_approved": "software_codec_app_store_review_status=approved",
    "real_device_proof_pass": "software_codec_real_device_status=pass",
}


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_swiftvlc_pin(repo_root: Path) -> dict[str, Any]:
    package_resolved = repo_root / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    try:
        data = json.loads(read_text(package_resolved))
    except json.JSONDecodeError:
        return {}

    for pin in data.get("pins", []):
        if str(pin.get("identity", "")).lower() == "swiftvlc":
            state = pin.get("state", {})
            return {
                "identity": pin.get("identity"),
                "location": pin.get("location"),
                "revision": state.get("revision"),
                "version": state.get("version"),
            }
    return {}


def find_swift_files_with(repo_root: Path, needle: str) -> list[str]:
    base = repo_root / "ios/Taption"
    matches: list[str] = []
    if not base.exists():
        return matches
    for path in base.rglob("*.swift"):
        text = read_text(path)
        if needle in text:
            matches.append(str(path.relative_to(repo_root)))
    return sorted(matches)


def app_help_mentions_swiftvlc(repo_root: Path) -> bool:
    help_paths = [
        repo_root / "ios/Taption/Core/Common/Help/HelpContent.swift",
        repo_root / "ios/Taption/Core/Common/Help/HelpLanguage.swift",
    ]
    text = "\n".join(read_text(path) for path in help_paths)
    return "SwiftVLC" in text or "libVLC" in text or "CLibVLC" in text


def active_docs_text(repo_root: Path) -> str:
    paths = [
        repo_root / "implementation_plan.md",
        repo_root / "optimize.md",
        repo_root / "docs/ACTION_ITEMS.md",
        repo_root / "docs/NLE_EXECUTION_PROTOCOL.md",
        repo_root / "docs/NLE_GOAL_PROTOCOL.md",
        repo_root / "docs/test_result.md",
    ]
    paths.extend(sorted((repo_root / "docs").glob("NLE_C*.md")))
    return "\n".join(read_text(path) for path in paths)


def artifact_size_bytes(artifact_root: Path | None) -> int | None:
    if artifact_root is None or not artifact_root.exists():
        return None
    total = 0
    for current_root, _, files in os.walk(artifact_root):
        for filename in files:
            try:
                total += (Path(current_root) / filename).stat().st_size
            except OSError:
                continue
    return total


def human_size(byte_count: int | None) -> str | None:
    if byte_count is None:
        return None
    value = float(byte_count)
    for suffix in ["B", "KB", "MB", "GB", "TB"]:
        if value < 1024 or suffix == "TB":
            return f"{value:.1f}{suffix}" if suffix != "B" else f"{int(value)}B"
        value /= 1024
    return f"{byte_count}B"


def audit(repo_root: Path, artifact_root: Path | None) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    docs_text = active_docs_text(repo_root)
    clibvlc_import_files = find_swift_files_with(repo_root, "import CLibVLC")
    libvlc_call_files = find_swift_files_with(repo_root, "libvlc_")
    swiftvlc_pin = load_swiftvlc_pin(repo_root)
    observed_artifact_size = artifact_size_bytes(artifact_root)

    facts = {
        "swiftvlc_pin": swiftvlc_pin,
        "project_references_swiftvlc": "SwiftVLC" in project_text,
        "project_references_clibvlc": "CLibVLC" in project_text,
        "clibvlc_import_files": clibvlc_import_files,
        "libvlc_call_files": libvlc_call_files,
        "app_help_mentions_swiftvlc_or_libvlc": app_help_mentions_swiftvlc(repo_root),
        "artifact_root": str(artifact_root) if artifact_root else None,
        "artifact_size_bytes": observed_artifact_size,
        "artifact_size_human": human_size(observed_artifact_size),
    }

    runtime_dependency_present = bool(
        swiftvlc_pin
        or facts["project_references_swiftvlc"]
        or facts["project_references_clibvlc"]
        or clibvlc_import_files
        or libvlc_call_files
    )

    gates = {
        marker_name: marker in docs_text
        for marker_name, marker in RELEASE_MARKERS.items()
    }
    gates["app_help_notice_present"] = facts["app_help_mentions_swiftvlc_or_libvlc"]

    required_gates = [
        "license_notice_approved",
        "binary_size_review_approved",
        "app_store_review_approved",
        "real_device_proof_pass",
        "app_help_notice_present",
    ]
    missing = [name for name in required_gates if not gates.get(name, False)]
    release_ready = runtime_dependency_present and not missing

    return {
        "status": "pass" if release_ready else "open",
        "release_ready": release_ready,
        "runtime_dependency_present": runtime_dependency_present,
        "missing_gates": missing,
        "gates": gates,
        "facts": facts,
        "notes": [
            "This audit is an evidence gate, not a legal-compliance opinion.",
            "Release approval requires explicit markers plus app Help notice and real-device proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--artifact-root",
        default=None,
        help="Optional SwiftVLC/libVLC artifact root for observed binary-size evidence",
    )
    parser.add_argument(
        "--require-release-ready",
        action="store_true",
        help="Exit non-zero unless every software-codec release gate is closed",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    artifact_root = Path(args.artifact_root).expanduser() if args.artifact_root else None
    result = audit(Path(args.repo_root), artifact_root)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_release_ready and not result["release_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
