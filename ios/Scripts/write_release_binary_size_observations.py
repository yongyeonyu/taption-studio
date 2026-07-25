#!/usr/bin/env python3
"""Write observed release binary-size evidence.

This is not a release approval tool. It records locally observable archive and
IPA size facts so binary-size review can be separated from owner approval.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
from typing import Any
import zipfile


DEFAULT_OUTPUT = Path("ios/Reports/ValidationEvidence/release_binary_size_observations.json")
EXPORT_LABEL_RE = re.compile(r"(?P<version>\d+\.\d+\.\d+)-(?P<build>\d+)$")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def read_plist(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as handle:
            payload = plistlib.load(handle)
        return payload if isinstance(payload, dict) else {}
    except (OSError, plistlib.InvalidFileException, ValueError):
        return {}


def sha256(path: Path) -> str | None:
    try:
        digest = hashlib.sha256()
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
        return digest.hexdigest()
    except OSError:
        return None


def file_size(path: Path | None) -> int | None:
    if path is None:
        return None
    try:
        return path.stat().st_size
    except OSError:
        return None


def directory_size(path: Path | None) -> int | None:
    if path is None or not path.exists():
        return None
    total = 0
    for root, _, files in os.walk(path):
        for filename in files:
            size = file_size(Path(root) / filename)
            if size is not None:
                total += size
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


def current_git_sha(repo_root: Path) -> str | None:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
        check=False,
        text=True,
        capture_output=True,
    )
    return completed.stdout.strip() if completed.returncode == 0 else None


def current_project_version(repo_root: Path) -> dict[str, str | None]:
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    marketing = re.search(r"MARKETING_VERSION = ([^;]+);", project_text)
    build = re.search(r"CURRENT_PROJECT_VERSION = ([^;]+);", project_text)
    return {
        "marketing_version": marketing.group(1).strip() if marketing else None,
        "build_number": build.group(1).strip() if build else None,
    }


def candidate_ipas(repo_root: Path) -> list[Path]:
    export_root = repo_root / "ios/Reports/TestFlightExport"
    candidates = list(export_root.glob("*/Taption.ipa"))
    root_ipa = export_root / "Taption.ipa"
    if root_ipa.exists():
        candidates.append(root_ipa)
    return sorted(candidates, key=lambda path: path.stat().st_mtime, reverse=True)


def select_ipa(repo_root: Path, explicit: Path | None) -> Path | None:
    if explicit is not None:
        return explicit.expanduser().resolve()
    candidates = candidate_ipas(repo_root)
    return candidates[0].resolve() if candidates else None


def export_label(ipa_path: Path | None) -> dict[str, str | None]:
    label = ipa_path.parent.name if ipa_path else None
    match = EXPORT_LABEL_RE.match(label or "")
    return {
        "label": label,
        "version": match.group("version") if match else None,
        "build": match.group("build") if match else None,
    }


def select_archive(repo_root: Path, explicit: Path | None, label: dict[str, str | None]) -> Path | None:
    if explicit is not None:
        return explicit.expanduser().resolve()
    version = label.get("version")
    build = label.get("build")
    if version and build:
        candidate = repo_root / f"ios/Reports/Archives/Taption-{version}-{build}.xcarchive"
        if candidate.exists():
            return candidate.resolve()
    archives = sorted(
        (repo_root / "ios/Reports/Archives").glob("Taption-*.xcarchive"),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    return archives[0].resolve() if archives else None


def app_path_for_archive(archive_path: Path | None) -> Path | None:
    if archive_path is None:
        return None
    app = archive_path / "Products/Applications/Taption.app"
    return app if app.exists() else None


def summarize_frameworks(app_path: Path | None) -> list[dict[str, Any]]:
    frameworks_path = app_path / "Frameworks" if app_path else None
    if frameworks_path is None or not frameworks_path.exists():
        return []
    entries: list[dict[str, Any]] = []
    for child in sorted(frameworks_path.iterdir()):
        if not child.name.endswith((".framework", ".dylib")):
            continue
        info = read_plist(child / "Info.plist") if child.is_dir() else {}
        size = directory_size(child) if child.is_dir() else file_size(child)
        entries.append(
            {
                "name": child.name,
                "path": str(child),
                "size_bytes": size,
                "size_human": human_size(size),
                "version": info.get("CFBundleShortVersionString"),
                "build": info.get("CFBundleVersion"),
            }
        )
    return entries


def summarize_distribution(distribution_summary: Path | None) -> dict[str, Any]:
    if distribution_summary is None or not distribution_summary.exists():
        return {"path": str(distribution_summary) if distribution_summary else None, "exists": False}
    payload = read_plist(distribution_summary)
    app_entries = payload.get("Taption.ipa")
    app_entry = app_entries[0] if isinstance(app_entries, list) and app_entries else {}
    embedded = app_entry.get("embeddedBinaries", []) if isinstance(app_entry, dict) else []
    return {
        "path": str(distribution_summary),
        "exists": True,
        "app": {
            "name": app_entry.get("name"),
            "version": app_entry.get("versionNumber"),
            "build": app_entry.get("buildNumber"),
            "architectures": app_entry.get("architectures", []),
        },
        "embedded_binaries": [
            {
                "name": item.get("name"),
                "version": item.get("versionNumber"),
                "build": item.get("buildNumber"),
                "architectures": item.get("architectures", []),
            }
            for item in embedded
            if isinstance(item, dict)
        ],
    }


def summarize_ipa_zip(ipa_path: Path | None) -> dict[str, Any]:
    if ipa_path is None or not ipa_path.exists():
        return {"exists": False, "path": str(ipa_path) if ipa_path else None}
    try:
        with zipfile.ZipFile(ipa_path) as archive:
            infos = archive.infolist()
    except zipfile.BadZipFile:
        return {"exists": True, "path": str(ipa_path), "valid_zip": False}
    file_infos = [info for info in infos if not info.is_dir()]
    largest = sorted(file_infos, key=lambda info: info.file_size, reverse=True)[:10]
    return {
        "exists": True,
        "path": str(ipa_path),
        "valid_zip": True,
        "file_count": len(file_infos),
        "compressed_size_bytes": sum(info.compress_size for info in file_infos),
        "compressed_size_human": human_size(sum(info.compress_size for info in file_infos)),
        "uncompressed_size_bytes": sum(info.file_size for info in file_infos),
        "uncompressed_size_human": human_size(sum(info.file_size for info in file_infos)),
        "largest_entries": [
            {
                "path": info.filename,
                "compressed_size_bytes": info.compress_size,
                "compressed_size_human": human_size(info.compress_size),
                "uncompressed_size_bytes": info.file_size,
                "uncompressed_size_human": human_size(info.file_size),
            }
            for info in largest
        ],
    }


def write_observations(
    repo_root: Path,
    ipa_path: Path | None,
    archive_path: Path | None,
    output: Path,
) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    ipa_path = select_ipa(repo_root, ipa_path)
    label = export_label(ipa_path)
    archive_path = select_archive(repo_root, archive_path, label)
    app_path = app_path_for_archive(archive_path)
    info = read_plist(app_path / "Info.plist") if app_path else {}
    executable_name = info.get("CFBundleExecutable")
    executable_path = app_path / executable_name if app_path and executable_name else None
    distribution_summary = ipa_path.parent / "DistributionSummary.plist" if ipa_path else None
    project_version = current_project_version(repo_root)
    archive_version = {
        "marketing_version": info.get("CFBundleShortVersionString"),
        "build_number": info.get("CFBundleVersion"),
    }
    payload: dict[str, Any] = {
        "schema_version": 1,
        "generated_by": "ios/Scripts/write_release_binary_size_observations.py",
        "release_approval": "not_granted",
        "binary_size_approval": "not_granted",
        "proof_boundary": [
            "observed local archive/export size evidence only",
            "not release approval",
            "not App Store review approval",
            "not owner binary-size approval",
            "not proof that the selected archive was built from current HEAD",
        ],
        "current_git_sha": current_git_sha(repo_root),
        "current_project_version": project_version,
        "selected_export_label": label,
        "selected_artifact_matches_current_project_version": (
            archive_version == project_version and all(archive_version.values())
        ),
        "ipa": {
            "path": str(ipa_path) if ipa_path else None,
            "exists": bool(ipa_path and ipa_path.exists()),
            "size_bytes": file_size(ipa_path),
            "size_human": human_size(file_size(ipa_path)),
            "sha256": sha256(ipa_path) if ipa_path else None,
        },
        "ipa_zip": summarize_ipa_zip(ipa_path),
        "archive": {
            "path": str(archive_path) if archive_path else None,
            "exists": bool(archive_path and archive_path.exists()),
            "size_bytes": directory_size(archive_path),
            "size_human": human_size(directory_size(archive_path)),
        },
        "app_bundle": {
            "path": str(app_path) if app_path else None,
            "exists": bool(app_path and app_path.exists()),
            "size_bytes": directory_size(app_path),
            "size_human": human_size(directory_size(app_path)),
            "info": archive_version,
        },
        "executable": {
            "path": str(executable_path) if executable_path else None,
            "exists": bool(executable_path and executable_path.exists()),
            "size_bytes": file_size(executable_path),
            "size_human": human_size(file_size(executable_path)),
            "sha256": sha256(executable_path) if executable_path else None,
        },
        "embedded_frameworks": summarize_frameworks(app_path),
        "distribution_summary": summarize_distribution(distribution_summary),
    }
    if not output.is_absolute():
        output = repo_root / output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return payload


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--ipa", help="Optional Taption.ipa path")
    parser.add_argument("--archive", help="Optional .xcarchive path")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT), help="Output JSON path")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    payload = write_observations(
        repo_root=Path(args.repo_root),
        ipa_path=Path(args.ipa).expanduser() if args.ipa else None,
        archive_path=Path(args.archive).expanduser() if args.archive else None,
        output=Path(args.output),
    )
    print(json.dumps(payload, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
