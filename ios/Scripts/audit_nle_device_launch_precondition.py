#!/usr/bin/env python3
"""Audit connected-device build/install/launch preconditions for NLE proof."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
from typing import Any


DEFAULT_BUNDLE_ID = "com.taption.studio"


def read_text(path: Path | None) -> str:
    if path is None:
        return ""
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path | None) -> dict[str, Any]:
    if path is None:
        return {}
    try:
        value = json.loads(read_text(path))
    except json.JSONDecodeError:
        return {}
    return value if isinstance(value, dict) else {}


def current_git_sha(repo_root: Path) -> str | None:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
        check=False,
        text=True,
        capture_output=True,
    )
    return completed.stdout.strip() if completed.returncode == 0 else None


def latest_path(
    log_dir: Path,
    patterns: list[str],
    excluded_name_fragments: tuple[str, ...] = (),
) -> Path | None:
    candidates: list[Path] = []
    for pattern in patterns:
        candidates.extend(
            path
            for path in log_dir.glob(pattern)
            if path.is_file()
            and not any(fragment in path.name for fragment in excluded_name_fragments)
        )
    if not candidates:
        return None
    return max(candidates, key=lambda path: path.stat().st_mtime)


def preferred_or_latest_path(
    log_dir: Path,
    preferred_name: str,
    fallback_patterns: list[str],
    excluded_name_fragments: tuple[str, ...] = (),
) -> Path | None:
    preferred = log_dir / preferred_name
    if preferred.is_file():
        return preferred
    return latest_path(log_dir, fallback_patterns, excluded_name_fragments)


def resolve_path(repo_root: Path, value: str | None) -> Path | None:
    if not value:
        return None
    path = Path(value).expanduser()
    return path if path.is_absolute() else repo_root / path


def launch_status(launch_text: str, bundle_id: str) -> str:
    if f"Launched application with {bundle_id} bundle identifier" in launch_text:
        return "launched"
    if "device was not, or could not be, unlocked" in launch_text or "BSErrorCodeDescription = Locked" in launch_text:
        return "locked"
    if "invalid code signature" in launch_text or "profile has not been explicitly trusted" in launch_text:
        return "security_rejected"
    if "failed to launch" in launch_text or "ERROR:" in launch_text:
        return "failed"
    if not launch_text.strip():
        return "missing"
    return "unknown"


def audit(
    repo_root: Path,
    build_manifest_path: Path | None = None,
    install_log_path: Path | None = None,
    launch_log_path: Path | None = None,
    bundle_id: str = DEFAULT_BUNDLE_ID,
) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    log_dir = repo_root / "ios/Reports/Logs"
    if build_manifest_path is None:
        build_manifest_path = preferred_or_latest_path(
            log_dir,
            "device-build.log.json",
            ["*device-build*.log.json"],
            ("precondition", "test", "tests", "run"),
        )
    if install_log_path is None:
        install_log_path = preferred_or_latest_path(
            log_dir,
            "device-install.log",
            ["*device-install*.log"],
            ("precondition", "test", "tests", "run"),
        )
    if launch_log_path is None:
        launch_log_path = preferred_or_latest_path(
            log_dir,
            "device-launch.log",
            ["*device-launch*.log"],
            ("precondition", "test", "tests", "run"),
        )

    head = current_git_sha(repo_root)
    build_manifest = load_json(build_manifest_path)
    install_text = read_text(install_log_path)
    launch_text = read_text(launch_log_path)

    build_exit_status = build_manifest.get("exit_status")
    build_git_sha = build_manifest.get("git_sha")
    build_current = bool(build_git_sha and head and build_git_sha == head)
    install_succeeded = "App installed:" in install_text and f"bundleID: {bundle_id}" in install_text
    status = launch_status(launch_text, bundle_id)
    launch_succeeded = status == "launched"

    missing: list[str] = []
    if build_manifest_path is None or not build_manifest_path.exists():
        missing.append("device build manifest is missing")
    if build_exit_status != 0:
        missing.append(f"device build exit_status is not 0: {build_exit_status}")
    if not build_current:
        missing.append(f"device build git_sha must match current HEAD expected={head} actual={build_git_sha}")
    if install_log_path is None or not install_log_path.exists():
        missing.append("device install log is missing")
    elif not install_succeeded:
        missing.append("device install log does not prove App installed for com.taption.studio")
    if launch_log_path is None or not launch_log_path.exists():
        missing.append("device launch log is missing")
    elif not launch_succeeded:
        missing.append(f"device launch is not proved: launch_status={status}")

    if build_current and install_succeeded and launch_succeeded:
        audit_status = "proved"
    elif build_current and install_succeeded:
        audit_status = "partial"
    else:
        audit_status = "unproved"

    return {
        "schema_version": 1,
        "status": audit_status,
        "current_git_sha": head,
        "bundle_id": bundle_id,
        "build_manifest_path": str(build_manifest_path) if build_manifest_path else None,
        "install_log_path": str(install_log_path) if install_log_path else None,
        "launch_log_path": str(launch_log_path) if launch_log_path else None,
        "build_git_sha": build_git_sha,
        "build_exit_status": build_exit_status,
        "build_git_sha_matches_head": build_current,
        "install_succeeded": install_succeeded,
        "launch_status": status,
        "launch_succeeded": launch_succeeded,
        "missing": missing,
        "proof_boundary": [
            "launch_status=launched is only install/launch precondition proof",
            "install/launch proof is not playback, visual, 120Hz, CPU, keyboard, or AV1 proof",
            "launch_status=locked means the owner must unlock the iPad before runtime proof can proceed",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--build-manifest", help="xcode build sidecar JSON")
    parser.add_argument("--install-log", help="devicectl install log")
    parser.add_argument("--launch-log", help="devicectl launch log")
    parser.add_argument("--bundle-id", default=DEFAULT_BUNDLE_ID)
    parser.add_argument("--output", help="Optional JSON output path")
    parser.add_argument("--require-launched", action="store_true", help="Exit 5 unless launch is proved.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    result = audit(
        repo_root,
        resolve_path(repo_root, args.build_manifest),
        resolve_path(repo_root, args.install_log),
        resolve_path(repo_root, args.launch_log),
        args.bundle_id,
    )
    output = json.dumps(result, indent=2, sort_keys=True)
    if args.output:
        output_path = resolve_path(repo_root, args.output)
        assert output_path is not None
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(output + "\n", encoding="utf-8")
    print(output)
    return 0 if result["status"] == "proved" or not args.require_launched else 5


if __name__ == "__main__":
    raise SystemExit(main())
