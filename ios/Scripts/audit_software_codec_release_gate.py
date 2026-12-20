#!/usr/bin/env python3
"""Audit Taption's independently pinned permissive software-codec release gate.

This script records source, binary, notice and approval evidence. It is not a
legal opinion, and it deliberately does not carry approvals across a codec
runtime change.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import sys
from typing import Any


DEFAULT_EVIDENCE_FILE = Path("ios/Reports/ValidationEvidence/software_codec_release_gate.json")
EXPECTED_EVIDENCE_SCHEMA_VERSION = 1
EXPECTED_RUNTIME_ID = (
    "dav1d-1.5.2+libwebm-1.0.0.32+libvpx-1.15.2+"
    "opus-1.5.2+apple-hevc-aac"
)

SOURCE_ARCHIVES = {
    "dav1d": (
        "ios/ThirdParty/dav1d/Source/dav1d-1.5.2.tar.xz",
        "cce88ebcffd3f790bde49caa75f97b9cc2dd54ca8f57e38c62707266ec71bc4e",
    ),
    "libvpx": (
        "ios/ThirdParty/webm-codecs/Source/libvpx-1.15.2.tar.gz",
        "26fcd3db88045dee380e581862a6ef106f49b74b6396ee95c2993a260b4636aa",
    ),
    "libwebm": (
        "ios/ThirdParty/webm-codecs/Source/libwebm-1.0.0.32.tar.gz",
        "7fd5e085bda9f8031cf2ad2a1e52d9b7b29cba9c0b96ad2ce794ce89e4249eb8",
    ),
    "opus": (
        "ios/ThirdParty/webm-codecs/Source/opus-1.5.2.tar.gz",
        "65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1",
    ),
}

FRAMEWORK_BINARIES = {
    "dav1d_device": (
        "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework/ios-arm64/"
        "TaptionDav1d.framework/TaptionDav1d",
        "734e117070e6ebe01cd5b4bc2c2deceb360d79a623ddc777a9536d6bedaebb96",
    ),
    "dav1d_simulator": (
        "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework/ios-arm64-simulator/"
        "TaptionDav1d.framework/TaptionDav1d",
        "14c5af3ab0c92ad143955878fd6b32571962cc52f1a55f0f7c6eae787b97d9a2",
    ),
    "webm_device": (
        "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework/ios-arm64/"
        "TaptionWebMCodecs.framework/TaptionWebMCodecs",
        "39ab9a673f0d1dbebb3240c8254916bd08f97de6307bd9ad7845d7bc89032c74",
    ),
    "webm_simulator": (
        "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework/"
        "ios-arm64-simulator/TaptionWebMCodecs.framework/TaptionWebMCodecs",
        "c74e571924c6cb6be3bd1ba02b3ac398099ba778c92cdec42a26eb223df397bb",
    ),
}

FRAMEWORK_INFO_PLISTS = [
    "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework/ios-arm64/TaptionDav1d.framework/Info.plist",
    "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework/ios-arm64-simulator/TaptionDav1d.framework/Info.plist",
    "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework/ios-arm64/TaptionWebMCodecs.framework/Info.plist",
    "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework/ios-arm64-simulator/TaptionWebMCodecs.framework/Info.plist",
]

NOTICE_FILES = [
    "ios/Taption/Resources/ThirdPartyNotices/Cohere-Transcribe-Apache-2.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/D2Coding-OFL-1.1.txt",
    "ios/Taption/Resources/ThirdPartyNotices/FluentEmoji-MIT.txt",
    "ios/Taption/Resources/ThirdPartyNotices/PostHog-iOS-MIT.txt",
    "ios/Taption/Resources/ThirdPartyNotices/fontvibe-kaomoji-CC-BY-4.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/Taption-Third-Party-Notice-Index.txt",
    "ios/Taption/Resources/ThirdPartyNotices/Argmax-OSS-MIT.txt",
    "ios/Taption/Resources/ThirdPartyNotices/Argmax-OSS-NOTICES.txt",
    "ios/Taption/Resources/ThirdPartyNotices/OpenAI-Whisper-MIT.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libfvad-BSD-3-Clause.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libfvad-PATENTS.txt",
    "ios/Taption/Resources/ThirdPartyNotices/WebRTCAPM-LICENSE.txt",
    "ios/Taption/Resources/ThirdPartyNotices/WebRTCAPM-PATENTS.txt",
    "ios/Taption/Resources/ThirdPartyNotices/WebRTCAPM-Abseil-LICENSE.txt",
    "ios/Taption/Resources/ThirdPartyNotices/WebRTCAPM-RNNoise-LICENSE.txt",
    "ios/Taption/Resources/ThirdPartyNotices/FluidAudio-Apache-2.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/FluidAudio-fastcluster-BSD-2-Clause.txt",
    "ios/Taption/Resources/ThirdPartyNotices/FluidAudio-VBx-Apache-2.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/FluidInference-Speaker-Diarization-CC-BY-4.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/dav1d-BSD-2-Clause.txt",
    "ios/Taption/Resources/ThirdPartyNotices/AOM-Patent-License-1.0.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libvpx-BSD-3-Clause.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libvpx-WebM-Patent-Grant.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libwebm-BSD-3-Clause.txt",
    "ios/Taption/Resources/ThirdPartyNotices/libwebm-WebM-Patent-Grant.txt",
    "ios/Taption/Resources/ThirdPartyNotices/opus-BSD-3-Clause.txt",
]

REQUIRED_HELP_TOKENS = [
    "Open Source Notices",
    "dav1d 1.5.2",
    "libwebm 1.0.0.32",
    "libvpx 1.15.2",
    "Opus 1.5.2",
    "BSD 2-Clause",
    "BSD 3-Clause",
    "AOM Patent License",
    "WhisperKit",
    "Argmax OSS 1.0.0",
    "OpenAI Whisper",
    "libfvad",
    "first-party code",
    "Neural Speaker Model",
    "FluidAudio 0.18.6",
    "fastcluster",
    "VBx",
    "Apache License 2.0",
    "CC BY 4.0",
]

HELP_TOKEN_ALIASES = {
    "BSD 2-Clause": ("BSD 2-Clause", "BSD-2-Clause"),
    "BSD 3-Clause": ("BSD 3-Clause", "BSD-3-Clause"),
    "Apache License 2.0": ("Apache License 2.0", "Apache-2.0"),
}

RELEASE_EVIDENCE_FIELDS = {
    "license_notice_approved": ("license_notice", "approved"),
    "binary_size_review_approved": ("binary_size_review", "approved"),
    "app_store_review_approved": ("app_store_review", "approved"),
    "real_device_proof_pass": ("real_device_proof", "pass"),
}


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def sha256_file(path: Path) -> str | None:
    try:
        return hashlib.sha256(path.read_bytes()).hexdigest()
    except OSError:
        return None


def hashed_artifacts(repo_root: Path, specs: dict[str, tuple[str, str]]) -> dict[str, Any]:
    results: dict[str, Any] = {}
    for name, (relative_path, expected_sha256) in specs.items():
        path = repo_root / relative_path
        actual_sha256 = sha256_file(path)
        results[name] = {
            "path": relative_path,
            "exists": path.is_file(),
            "expected_sha256": expected_sha256,
            "actual_sha256": actual_sha256,
            "matches": actual_sha256 == expected_sha256,
        }
    return results


def framework_bundle_metadata(repo_root: Path) -> dict[str, Any]:
    results: dict[str, Any] = {}
    for relative_path in FRAMEWORK_INFO_PLISTS:
        path = repo_root / relative_path
        try:
            with path.open("rb") as stream:
                payload = plistlib.load(stream)
        except (OSError, plistlib.InvalidFileException):
            payload = {}
        bundle_version = payload.get("CFBundleVersion")
        short_version = payload.get("CFBundleShortVersionString")
        results[relative_path] = {
            "exists": path.is_file(),
            "bundle_version": bundle_version,
            "short_version": short_version,
            "app_store_version_metadata_present": bool(bundle_version and short_version),
        }
    return results


def find_swift_files_with(repo_root: Path, needle: str) -> list[str]:
    base = repo_root / "ios/Taption"
    if not base.exists():
        return []
    return sorted(
        str(path.relative_to(repo_root))
        for path in base.rglob("*.swift")
        if needle in read_text(path)
    )


def load_release_evidence(path: Path) -> tuple[dict[str, Any], str | None]:
    if not path.exists():
        return {}, "missing"
    try:
        payload = json.loads(read_text(path))
    except json.JSONDecodeError as error:
        return {}, f"invalid_json:{error.msg}"
    if not isinstance(payload, dict):
        return {}, "root_not_object"
    return payload, None


def release_evidence_schema_error(evidence: dict[str, Any], load_error: str | None) -> str | None:
    if load_error is not None:
        return load_error
    if evidence.get("schema_version") != EXPECTED_EVIDENCE_SCHEMA_VERSION:
        return f"unsupported_schema_version:{evidence.get('schema_version')}"
    if not isinstance(evidence.get("release_ready_intent"), bool):
        return "missing_or_invalid_release_ready_intent"
    return None


def evidence_ref_exists(repo_root: Path, ref: str) -> bool:
    if ref.startswith(("http://", "https://")):
        return True
    path = Path(ref)
    return path.exists() if path.is_absolute() else (repo_root / path).exists()


def validate_evidence_refs(repo_root: Path, entry: dict[str, Any]) -> tuple[bool, list[str]]:
    refs = entry.get("evidence_refs")
    if not isinstance(refs, list) or not refs:
        return False, []
    invalid_refs = [
        str(item).strip()
        for item in refs
        if not isinstance(item, str)
        or not item.strip()
        or not evidence_ref_exists(repo_root, item.strip())
    ]
    return not invalid_refs, invalid_refs


def gate_from_structured_evidence(
    repo_root: Path,
    evidence: dict[str, Any],
    schema_error: str | None,
    field_name: str,
    required_status: str,
) -> tuple[bool, dict[str, Any]]:
    if schema_error is not None:
        return False, {"field": field_name, "reason": "schema_invalid", "schema_error": schema_error}
    entry = evidence.get(field_name)
    if not isinstance(entry, dict):
        return False, {"field": field_name, "reason": "missing_or_not_object"}
    status = str(entry.get("status", "")).strip().lower()
    refs_ok, invalid_refs = validate_evidence_refs(repo_root, entry)
    approved = status == required_status and refs_ok
    return approved, {
        "field": field_name,
        "required_status": required_status,
        "status": status,
        "has_evidence_refs": refs_ok,
        "invalid_evidence_refs": invalid_refs,
        "reason": "ok" if approved else "status_or_refs_incomplete",
    }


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


def dependency_version_labels(repo_root: Path) -> list[str]:
    path = repo_root / "ios/Taption/Resources/DependencyVersions.json"
    try:
        payload = json.loads(read_text(path))
    except json.JSONDecodeError:
        return []
    entries = payload.get("entries") if isinstance(payload, dict) else None
    if not isinstance(entries, list):
        return []
    display_aliases = {
        "swift-package-argmax-oss-swift": "Argmax OSS",
    }
    labels: list[str] = []
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        name = display_aliases.get(entry.get("id"), entry.get("name"))
        version = entry.get("version")
        if isinstance(name, str) and isinstance(version, str):
            labels.append(f"{name} {version}")
    return labels


def audit(repo_root: Path, artifact_root: Path | None, evidence_file: Path | None) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    package_text = read_text(
        repo_root
        / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    )
    graph_text = f"{project_text}\n{package_text}"
    evidence_path = evidence_file or (repo_root / DEFAULT_EVIDENCE_FILE)
    if not evidence_path.is_absolute():
        evidence_path = repo_root / evidence_path
    evidence, evidence_error = load_release_evidence(evidence_path)
    schema_error = release_evidence_schema_error(evidence, evidence_error)

    source_archives = hashed_artifacts(repo_root, SOURCE_ARCHIVES)
    framework_binaries = hashed_artifacts(repo_root, FRAMEWORK_BINARIES)
    framework_metadata = framework_bundle_metadata(repo_root)
    notices = {
        relative_path: (repo_root / relative_path).is_file()
        for relative_path in NOTICE_FILES
    }
    notice_directory = repo_root / "ios/Taption/Resources/ThirdPartyNotices"
    if notice_directory.is_dir():
        discovered_notice_files = sorted(
            str(path.relative_to(repo_root))
            for path in notice_directory.iterdir()
            if path.is_file() and not path.name.startswith(".")
        )
    else:
        discovered_notice_files = []
    untracked_notice_files = sorted(set(discovered_notice_files) - set(NOTICE_FILES))
    notice_index_path = (
        repo_root
        / "ios/Taption/Resources/ThirdPartyNotices/Taption-Third-Party-Notice-Index.txt"
    )
    notice_index_text = read_text(notice_index_path)
    normalized_notice_index_text = " ".join(notice_index_text.split())
    required_notice_index_tokens = [
        Path(relative_path).name
        for relative_path in NOTICE_FILES
        if Path(relative_path).name != notice_index_path.name
    ] + [
        "first-party code",
        "optional Neural Speaker Model",
        "FluidAudio 0.18.6",
        "downloaded only after the user chooses this engine",
    ]
    missing_notice_index_tokens = [
        token for token in required_notice_index_tokens
        if token not in normalized_notice_index_text
    ]
    artifact_notices = (
        {
            Path(relative_path).name: (artifact_root / Path(relative_path).name).is_file()
            for relative_path in NOTICE_FILES
        }
        if artifact_root is not None
        else None
    )
    help_notice_catalog_path = (
        repo_root / "ios/Taption/Core/Common/Help/HelpNoticeCatalog.swift"
    )
    help_notice_catalog_text = read_text(help_notice_catalog_path)
    missing_catalog_notice_files = (
        [
            Path(relative_path).name
            for relative_path in NOTICE_FILES
            if Path(relative_path).name != notice_index_path.name
            and Path(relative_path).name not in help_notice_catalog_text
        ]
        if help_notice_catalog_path.is_file()
        else []
    )
    help_text = "\n".join(
        read_text(repo_root / relative_path)
        for relative_path in [
            "ios/Taption/Core/Common/Help/HelpContent.swift",
            "ios/Taption/Core/Common/Help/HelpLanguage.swift",
            "ios/Taption/Core/Common/Help/HelpNoticeCatalog.swift",
            "ios/Taption/UI/Release/Components/Help/HelpLegalDocumentViews.swift",
            "Language/screens/help.json",
        ]
    )
    help_text = "\n".join(
        [
            help_text,
            notice_index_text,
            *dependency_version_labels(repo_root),
            *(Path(relative_path).name.replace("-", " ") for relative_path in NOTICE_FILES),
        ]
    )
    forbidden_graph_tokens = [
        token for token in ["SwiftVLC", "CLibVLC", "libvlc", "FFmpeg"] if token in graph_text
    ]
    forbidden_source_refs = {
        needle: find_swift_files_with(repo_root, needle)
        for needle in ["import SwiftVLC", "import CLibVLC", "libvlc_", "import FFmpeg"]
    }
    missing_help_tokens = [
        token
        for token in REQUIRED_HELP_TOKENS
        if not any(
            candidate in help_text
            for candidate in HELP_TOKEN_ALIASES.get(token, (token,))
        )
    ]
    source_integrity = all(item["matches"] for item in source_archives.values())
    binary_integrity = all(item["matches"] for item in framework_binaries.values())
    framework_metadata_present = all(
        item["app_store_version_metadata_present"]
        for item in framework_metadata.values()
    )
    notices_present = all(notices.values())
    package_graph_present = all(
        token in project_text for token in ["TaptionDav1d", "TaptionWebMCodecs"]
    )
    imports_present = bool(find_swift_files_with(repo_root, "import TaptionDav1d")) and bool(
        find_swift_files_with(repo_root, "import TaptionWebMCodecs")
    )
    no_forbidden_runtime = not forbidden_graph_tokens and not any(forbidden_source_refs.values())
    runtime_dependency_present = (
        source_integrity
        and binary_integrity
        and framework_metadata_present
        and notices_present
        and package_graph_present
        and imports_present
        and no_forbidden_runtime
    )
    observed_artifact_size = artifact_size_bytes(artifact_root)

    facts = {
        "codec_runtime_id": EXPECTED_RUNTIME_ID,
        "source_archives": source_archives,
        "framework_binaries": framework_binaries,
        "framework_bundle_metadata": framework_metadata,
        "notice_files": notices,
        "discovered_notice_files": discovered_notice_files,
        "untracked_notice_files": untracked_notice_files,
        "missing_notice_index_tokens": missing_notice_index_tokens,
        "artifact_notice_files": artifact_notices,
        "package_graph_present": package_graph_present,
        "imports_present": imports_present,
        "forbidden_graph_tokens": forbidden_graph_tokens,
        "forbidden_source_refs": forbidden_source_refs,
        "missing_help_tokens": missing_help_tokens,
        "missing_catalog_notice_files": missing_catalog_notice_files,
        "artifact_root": str(artifact_root) if artifact_root else None,
        "artifact_size_bytes": observed_artifact_size,
        "artifact_size_human": human_size(observed_artifact_size),
        "release_evidence_file": str(evidence_path),
        "release_evidence_schema_version": evidence.get("schema_version"),
        "release_evidence_schema_valid": schema_error is None,
        "release_evidence_load_error": evidence_error,
    }

    gates: dict[str, bool] = {
        "codec_runtime_matches": schema_error is None
        and evidence.get("codec_runtime") == EXPECTED_RUNTIME_ID,
        "source_hashes_match": source_integrity,
        "framework_hashes_match": binary_integrity,
        "framework_bundle_metadata_present": framework_metadata_present,
        "notice_files_present": notices_present,
        "notice_manifest_covers_source_directory": (
            not untracked_notice_files
            and set(discovered_notice_files) == set(NOTICE_FILES)
        ),
        "notice_index_complete": not missing_notice_index_tokens,
        "package_graph_present": package_graph_present,
        "codec_imports_present": imports_present,
        "no_vlc_or_ffmpeg_runtime": no_forbidden_runtime,
        "app_help_notice_present": (
            not missing_help_tokens and not missing_catalog_notice_files
        ),
        "release_ready_intent_true": schema_error is None
        and evidence.get("release_ready_intent") is True,
    }
    if artifact_notices is not None:
        gates["artifact_notice_files_present"] = all(artifact_notices.values())
    gate_details: dict[str, Any] = {
        "codec_runtime_matches": {
            "expected": EXPECTED_RUNTIME_ID,
            "actual": evidence.get("codec_runtime"),
        },
        "app_help_notice_present": {
            "missing_tokens": missing_help_tokens,
            "missing_catalog_notice_files": missing_catalog_notice_files,
        },
        "notice_manifest_covers_source_directory": {
            "untracked_notice_files": untracked_notice_files,
            "declared_notice_files": NOTICE_FILES,
            "discovered_notice_files": discovered_notice_files,
        },
        "notice_index_complete": {
            "missing_tokens": missing_notice_index_tokens,
        },
        "artifact_notice_files_present": {
            "missing_files": (
                sorted(name for name, present in artifact_notices.items() if not present)
                if artifact_notices is not None
                else []
            )
        },
        "no_vlc_or_ffmpeg_runtime": {
            "forbidden_graph_tokens": forbidden_graph_tokens,
            "forbidden_source_refs": forbidden_source_refs,
        },
    }
    for gate_name, (field_name, required_status) in RELEASE_EVIDENCE_FIELDS.items():
        passed, detail = gate_from_structured_evidence(
            repo_root, evidence, schema_error, field_name, required_status
        )
        gates[gate_name] = passed
        gate_details[gate_name] = detail

    required_gates = list(gates)
    missing = [name for name in required_gates if not gates[name]]
    release_ready = runtime_dependency_present and not missing
    return {
        "status": "pass" if release_ready else "open",
        "release_ready": release_ready,
        "runtime_dependency_present": runtime_dependency_present,
        "missing_gates": missing,
        "gates": gates,
        "gate_details": gate_details,
        "facts": facts,
        "notes": [
            "This audit is an evidence gate, not a legal-compliance opinion.",
            "Approvals from the removed SwiftVLC/libVLC runtime do not carry over.",
            "Connected-device behavior remains a separate proof surface.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--artifact-root",
        default=None,
        help="Optional built app/archive root for observed binary-size evidence",
    )
    parser.add_argument("--evidence-file", default=None)
    parser.add_argument("--require-release-ready", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    artifact_root = Path(args.artifact_root).expanduser() if args.artifact_root else None
    evidence_file = Path(args.evidence_file).expanduser() if args.evidence_file else None
    result = audit(Path(args.repo_root), artifact_root, evidence_file)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_release_ready and not result["release_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
