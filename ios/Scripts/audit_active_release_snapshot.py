#!/usr/bin/env python3
"""Fail closed when active release/version documents drift from Xcode."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
from typing import Any


PROJECT = Path("ios/taption.xcodeproj/project.pbxproj")
APP_VERSION = Path("ios/Taption/Core/Common/AppVersion.swift")
AGENTS = Path("AGENTS.md")
ACTION_ITEMS = Path("docs/planning_queue/ACTION_ITEMS.md")
TEST_RESULT = Path("docs/quality_validation/test_result.md")


def unique_value(text: str, pattern: str) -> str | None:
    values = set(re.findall(pattern, text, flags=re.MULTILINE))
    return next(iter(values)) if len(values) == 1 else None


def next_patch(version: str) -> str:
    parts = version.split(".")
    if len(parts) != 3 or not all(part.isdigit() for part in parts):
        raise ValueError(f"invalid release version: {version}")
    values = [int(part) for part in parts]
    values[-1] += 1
    return ".".join(f"{value:02d}" for value in values)


def candidate_value(text: str, label: str) -> tuple[str, str] | None:
    value = unique_value(
        text,
        rf"{re.escape(label)}:\s*`([0-9]+\.[0-9]+\.[0-9]+) \(([0-9]+)\)`",
    )
    if value is None:
        return None
    return value


def audit(repo_root: Path) -> dict[str, Any]:
    project_text = (repo_root / PROJECT).read_text(encoding="utf-8")
    app_version_text = (repo_root / APP_VERSION).read_text(encoding="utf-8")
    agents_text = (repo_root / AGENTS).read_text(encoding="utf-8")
    action_text = (repo_root / ACTION_ITEMS).read_text(encoding="utf-8")
    test_result_text = (repo_root / TEST_RESULT).read_text(encoding="utf-8")

    version = unique_value(
        project_text,
        r"^\s*MARKETING_VERSION\s*=\s*([0-9]+\.[0-9]+\.[0-9]+);",
    )
    build = unique_value(
        project_text,
        r"^\s*CURRENT_PROJECT_VERSION\s*=\s*([0-9]+);",
    )
    app_version = unique_value(
        app_version_text,
        r'static let current\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"',
    )
    app_build = unique_value(
        app_version_text,
        r'static let initialBuildNumber\s*=\s*"([0-9]+)"',
    )
    agents_validated = candidate_value(
        agents_text,
        "latest validated installed checkpoint",
    )
    action_validated = candidate_value(
        action_text,
        "latest device-validated candidate",
    )
    test_result_validated = candidate_value(test_result_text, "validated candidate")

    checks: list[dict[str, Any]] = []

    def check(name: str, passed: bool, **facts: Any) -> None:
        checks.append({"check": name, "passed": passed, **facts})

    check("project_version_unique", version is not None, actual=version)
    check("project_build_unique", build is not None, actual=build)
    check(
        "app_version_matches_project",
        version is not None and app_version == version,
        project=version,
        app_version=app_version,
    )
    check(
        "app_build_matches_project",
        build is not None and app_build == build,
        project=build,
        app_build=app_build,
    )
    check(
        "validated_candidates_match",
        agents_validated is not None
        and agents_validated == action_validated == test_result_validated,
        agents=agents_validated,
        action_items=action_validated,
        test_result=test_result_validated,
    )

    if version is not None and build is not None:
        current = f"{version} ({build})"
        next_version = next_patch(version)
        next_build = str(int(build) + 1)
        next_install = f"{next_version} ({next_build})"
        release_note = f"docs/release_notes/RELEASE_v{version}.md"

        expected_tokens = {
            "agents_current_source": (agents_text, f"current source version: `{current}`"),
            "agents_next_install": (agents_text, f"next iPad app install: `{next_install}`"),
            "agents_release_note": (agents_text, f"latest release note: `{release_note}`"),
            "action_current_source": (action_text, f"current source candidate: `{current}`"),
            "action_installed_app": (action_text, f"iPad installed app: `{current}`"),
            "action_next_install": (action_text, f"next iPad app install: `{next_install}`"),
            "test_result_installed": (test_result_text, f"installed app: `{current}`"),
            "test_result_release_note": (
                test_result_text,
                f"release note: `{release_note}`",
            ),
        }
        for name, (text, token) in expected_tokens.items():
            check(name, token in text, expected=token)
        check(
            "release_note_exists",
            (repo_root / release_note).is_file(),
            expected=release_note,
        )
        if agents_validated is not None:
            validated_version, validated_build = agents_validated
            validated = f"{validated_version} ({validated_build})"
            proof_path = (
                f"docs/validation_evidence/current_candidate_proof_v{validated_version}.md"
            )
            check(
                "validated_candidate_not_newer_than_source",
                int(validated_build) <= int(build),
                source=current,
                validated=validated,
            )
            validated_tokens = {
                "agents_latest_validated": (
                    agents_text,
                    f"latest validated installed checkpoint: `{validated}`",
                ),
                "action_latest_validated": (
                    action_text,
                    f"latest device-validated candidate: `{validated}`",
                ),
                "test_result_validated": (
                    test_result_text,
                    f"validated candidate: `{validated}`",
                ),
                "test_result_completed_baseline": (test_result_text, proof_path),
            }
            for name, (text, token) in validated_tokens.items():
                check(name, token in text, expected=token)
            check(
                "validated_candidate_proof_exists",
                (repo_root / proof_path).is_file(),
                expected=proof_path,
            )

    return {
        "schema": "taption.active_release_snapshot_audit.v1",
        "version": version,
        "build": build,
        "validated_version": agents_validated[0] if agents_validated else None,
        "validated_build": agents_validated[1] if agents_validated else None,
        "passed": bool(checks) and all(row["passed"] for row in checks),
        "checks": checks,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--require-pass", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        result = audit(Path(args.repo_root).resolve())
    except (OSError, ValueError) as error:
        result = {
            "schema": "taption.active_release_snapshot_audit.v1",
            "passed": False,
            "error": str(error),
        }
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result.get("passed"):
        return 5
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
