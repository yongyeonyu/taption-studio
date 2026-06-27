#!/usr/bin/env python3
"""Write observed SwiftVLC/libVLC release evidence.

This is not an approval tool. It records locally observable facts so the
software-codec release gate can separate measured evidence from owner/legal/
App Store and real-device approval.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys
from typing import Any


DEFAULT_OUTPUT = Path("docs/validation_evidence/software_codec_release_observations.json")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def sha256(path: Path) -> str | None:
    try:
        digest = hashlib.sha256()
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
        return digest.hexdigest()
    except OSError:
        return None


def file_size(path: Path) -> int | None:
    try:
        return path.stat().st_size
    except OSError:
        return None


def human_size(byte_count: int | None) -> str | None:
    if byte_count is None:
        return None
    value = float(byte_count)
    for suffix in ["B", "KB", "MB", "GB", "TB"]:
        if value < 1024 or suffix == "TB":
            return f"{value:.1f}{suffix}" if suffix != "B" else f"{int(value)}B"
        value /= 1024
    return f"{byte_count}B"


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


def taption_derived_data_rank(path: Path) -> int:
    names = {part.lower() for part in path.parts}
    if any(name.startswith("taption-") for name in names):
        return 0
    if any(name.startswith("taptionencoder-") for name in names):
        return 2
    return 1


def sorted_swiftvlc_candidates(pattern: str) -> list[Path]:
    derived_data = Path.home() / "Library/Developer/Xcode/DerivedData"
    candidates = list(derived_data.glob(pattern))
    return sorted(
        candidates,
        key=lambda path: (
            taption_derived_data_rank(path),
            -(path.stat().st_mtime if path.exists() else 0),
        ),
    )


def find_swiftvlc_artifact_root(repo_root: Path, explicit: Path | None) -> Path | None:
    if explicit is not None:
        return explicit.expanduser().resolve()
    candidates = sorted_swiftvlc_candidates("*/SourcePackages/artifacts/swiftvlc")
    return candidates[0].resolve() if candidates else None


def find_swiftvlc_checkout_root(explicit: Path | None) -> Path | None:
    if explicit is not None:
        return explicit.expanduser().resolve()
    candidates = sorted_swiftvlc_candidates("*/SourcePackages/checkouts/SwiftVLC")
    return candidates[0].resolve() if candidates else None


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


def xcframework_slices(xcframework: Path) -> list[dict[str, Any]]:
    if not xcframework.exists():
        return []
    slices: list[dict[str, Any]] = []
    for child in sorted(xcframework.iterdir()):
        if not child.is_dir() or child.name == "Headers":
            continue
        archive = child / "libvlc.a"
        slices.append(
            {
                "name": child.name,
                "libvlc_archive": str(archive),
                "exists": archive.exists(),
                "size_bytes": file_size(archive),
                "size_human": human_size(file_size(archive)),
                "sha256": sha256(archive),
            }
        )
    return slices


def app_help_notice(repo_root: Path) -> dict[str, Any]:
    help_path = repo_root / "ios/Taption/Core/Common/Help/HelpContent.swift"
    text = read_text(help_path)
    keywords = ["SwiftVLC", "libVLC", "AV1 compatibility conversion"]
    return {
        "path": str(help_path.relative_to(repo_root)),
        "exists": help_path.exists(),
        "mentions": {keyword: keyword in text for keyword in keywords},
    }


def swift_source_refs(repo_root: Path, needle: str) -> list[str]:
    base = repo_root / "ios/Taption"
    refs: list[str] = []
    if not base.exists():
        return refs
    for path in base.rglob("*.swift"):
        if needle in read_text(path):
            refs.append(str(path.relative_to(repo_root)))
    return sorted(refs)


def write_observations(
    repo_root: Path,
    artifact_root: Path | None,
    checkout_root: Path | None,
    output: Path,
) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    artifact_root = find_swiftvlc_artifact_root(repo_root, artifact_root)
    checkout_root = find_swiftvlc_checkout_root(checkout_root)
    license_path = checkout_root / "LICENSE" if checkout_root else None
    artifact_size = directory_size(artifact_root)
    libvlc_xcframework = (
        artifact_root / "libvlc/libvlc.xcframework"
        if artifact_root is not None
        else Path("__missing__")
    )
    payload: dict[str, Any] = {
        "schema_version": 1,
        "generated_by": "ios/Scripts/write_software_codec_release_observations.py",
        "release_approval": "not_granted",
        "proof_boundary": [
            "observed local dependency evidence only",
            "not legal approval",
            "not App Store review approval",
            "not connected-device thermal/performance proof",
        ],
        "swiftvlc_pin": load_swiftvlc_pin(repo_root),
        "artifact_root": str(artifact_root) if artifact_root else None,
        "artifact_size_bytes": artifact_size,
        "artifact_size_human": human_size(artifact_size),
        "libvlc_xcframework": str(libvlc_xcframework) if artifact_root else None,
        "libvlc_slices": xcframework_slices(libvlc_xcframework),
        "checkout_root": str(checkout_root) if checkout_root else None,
        "swiftvlc_license": {
            "path": str(license_path) if license_path else None,
            "exists": bool(license_path and license_path.exists()),
            "sha256": sha256(license_path) if license_path else None,
            "first_line": license_first_line(license_path),
        },
        "app_help_notice": app_help_notice(repo_root),
        "source_refs": {
            "clibvlc_import_files": swift_source_refs(repo_root, "import CLibVLC"),
            "libvlc_call_files": swift_source_refs(repo_root, "libvlc_"),
        },
    }
    if not output.is_absolute():
        output = repo_root / output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return payload


def license_first_line(path: Path | None) -> str | None:
    if path is None:
        return None
    lines = read_text(path).splitlines()
    return lines[0] if lines else None


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--artifact-root", default=None, help="Optional SwiftVLC artifact root")
    parser.add_argument("--checkout-root", default=None, help="Optional SwiftVLC checkout root")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT), help="Output JSON path")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    payload = write_observations(
        repo_root=Path(args.repo_root),
        artifact_root=Path(args.artifact_root).expanduser() if args.artifact_root else None,
        checkout_root=Path(args.checkout_root).expanduser() if args.checkout_root else None,
        output=Path(args.output),
    )
    print(json.dumps(payload, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
