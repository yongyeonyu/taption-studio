#!/usr/bin/env python3
"""Inspect the pinned RNNoise model tarball for checksum and license evidence."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import tarfile
import tempfile
import urllib.request
from typing import Any


SCHEMA = "taption.rnnoise_model_artifact_review.v1"
LICENSE_BASENAME_RE = re.compile(r"(copying|copyright|licen[cs]e|notice)", re.IGNORECASE)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def download_to_temp(url: str) -> Path:
    suffix = Path(url).name or "rnnoise-model.tar.gz"
    handle = tempfile.NamedTemporaryFile(prefix="taption-rnnoise-", suffix=f"-{suffix}", delete=False)
    path = Path(handle.name)
    try:
        with handle, urllib.request.urlopen(url, timeout=120) as response:
            while True:
                chunk = response.read(1024 * 1024)
                if not chunk:
                    break
                handle.write(chunk)
    except Exception:
        try:
            path.unlink()
        finally:
            raise
    return path


def inspect_members(path: Path) -> tuple[dict[str, Any], list[str]]:
    members: dict[str, Any] = {}
    license_candidates: list[str] = []
    with tarfile.open(path, "r:gz") as archive:
        for member in archive.getmembers():
            if not member.isfile():
                continue
            if LICENSE_BASENAME_RE.search(Path(member.name).name):
                license_candidates.append(member.name)
            extracted = archive.extractfile(member)
            digest = hashlib.sha256()
            if extracted is not None:
                for chunk in iter(lambda: extracted.read(1024 * 1024), b""):
                    digest.update(chunk)
            members[member.name] = {
                "byte_count": member.size,
                "checksum_sha256": digest.hexdigest(),
            }
    return members, sorted(license_candidates)


def inspect_artifact(
    *,
    artifact_path: Path,
    artifact_name: str,
    artifact_url: str,
    expected_checksum: str,
    expected_byte_count: int,
) -> dict[str, Any]:
    actual_checksum = sha256_file(artifact_path)
    actual_byte_count = artifact_path.stat().st_size
    members, license_candidates = inspect_members(artifact_path)
    checksum_verified = actual_checksum == expected_checksum
    byte_count_verified = actual_byte_count == expected_byte_count
    license_file_present = bool(license_candidates)
    status = (
        "license_file_absent_blocked"
        if checksum_verified and byte_count_verified and not license_file_present
        else "review_failed"
    )
    return {
        "schema": SCHEMA,
        "status": status,
        "artifact_name": artifact_name,
        "artifact_url": artifact_url,
        "expected_checksum_sha256": expected_checksum,
        "actual_checksum_sha256": actual_checksum,
        "checksum_verified": checksum_verified,
        "expected_byte_count": expected_byte_count,
        "actual_byte_count": actual_byte_count,
        "byte_count_verified": byte_count_verified,
        "file_member_count": len(members),
        "member_files": members,
        "license_file_candidate_count": len(license_candidates),
        "license_file_candidate_paths": license_candidates,
        "artifact_tarball_license_file_present": license_file_present,
        "model_license_acceptance_status": (
            "blocked_missing_separate_license"
            if checksum_verified and byte_count_verified and not license_file_present
            else "unaccepted_review_mismatch"
        ),
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--artifact-path", help="Existing RNNoise model tarball")
    source.add_argument("--artifact-url", help="RNNoise model tarball URL to download and inspect")
    parser.add_argument("--artifact-name", required=True)
    parser.add_argument("--expected-sha256", required=True)
    parser.add_argument("--expected-byte-count", required=True, type=int)
    parser.add_argument("--output", required=True)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    downloaded_path: Path | None = None
    if args.artifact_path:
        artifact_path = Path(args.artifact_path)
        artifact_url = ""
    else:
        artifact_url = args.artifact_url
        downloaded_path = download_to_temp(artifact_url)
        artifact_path = downloaded_path
    try:
        result = inspect_artifact(
            artifact_path=artifact_path,
            artifact_name=args.artifact_name,
            artifact_url=artifact_url,
            expected_checksum=args.expected_sha256,
            expected_byte_count=args.expected_byte_count,
        )
        output = Path(args.output)
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"wrote={output}")
        return 0 if result["checksum_verified"] and result["byte_count_verified"] else 5
    finally:
        if downloaded_path is not None:
            downloaded_path.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main())
