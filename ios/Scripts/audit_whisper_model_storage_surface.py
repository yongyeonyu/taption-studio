#!/usr/bin/env python3
"""Audit user-visible Whisper model storage surface."""

from __future__ import annotations

import argparse
import json
import plistlib
from pathlib import Path
import sys
from typing import Any


INFO_PLIST_PATH = Path("ios/Taption/Info.plist")
WHISPER_SOURCE_PATH = Path("ios/Taption/UI/Release/ContentViewModel+WhisperMenuModelStorage.swift")
WHISPER_CATALOG_PATH = Path("ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift")
WHISPER_RUNTIME_PATH = Path("ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift")
WHISPER_PAD_UI_PATH = Path("ios/Taption/UI/Release/VideoTimelinePanels.swift")
WHISPER_SHARED_UI_PATH = Path("ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift")
WHISPER_SHARED_STT_UI_PATH = Path("ios/Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_plist(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as handle:
            payload = plistlib.load(handle)
    except (FileNotFoundError, OSError, plistlib.InvalidFileException):
        return {}
    return payload if isinstance(payload, dict) else {}


def function_body(source: str, signature: str) -> str:
    start = source.find(signature)
    if start < 0:
        return ""
    brace = source.find("{", start)
    if brace < 0:
        return ""
    depth = 0
    for index in range(brace, len(source)):
        char = source[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[brace:index + 1]
    return ""


def token_present(text: str, token: str) -> bool:
    return token in text


def analyze(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    plist = load_plist(repo_root / INFO_PLIST_PATH)
    source = read_text(repo_root / WHISPER_SOURCE_PATH)
    catalog_source = read_text(repo_root / WHISPER_CATALOG_PATH)
    runtime_source = read_text(repo_root / WHISPER_RUNTIME_PATH)
    ui_source = "\n".join([
        read_text(repo_root / WHISPER_PAD_UI_PATH),
        read_text(repo_root / WHISPER_SHARED_UI_PATH),
        read_text(repo_root / WHISPER_SHARED_STT_UI_PATH),
    ])
    primary_body = function_body(source, "static func whisperMenuModelBaseURL")
    legacy_body = function_body(source, "static func legacyWhisperMenuModelBaseURL")

    # 00.03.12 moved model state out of Documents (a public interface) into
    # Application Support; Documents is now only the legacy migration source.
    document_index = primary_body.find(".documentDirectory")
    app_support_index = primary_body.find(".applicationSupportDirectory")
    primary_uses_app_support = (
        token_present(primary_body, ".applicationSupportThenTemporary")
        or (
            app_support_index >= 0
            and (document_index < 0 or app_support_index < document_index)
        )
    )
    primary_has_user_visible_path = (
        token_present(primary_body, '"WhisperModels"')
        and token_present(primary_body, '"Menu"')
    )
    legacy_reads_documents = (
        token_present(legacy_body, ".documentsThenApplicationSupportThenTemporary")
        or token_present(legacy_body, ".documentDirectory")
    )
    install_metadata_present = token_present(source, "taption-model-install.json")
    install_info_byte_count_present = (
        token_present(catalog_source, "installedByteCount")
        and token_present(source, "WhisperRecognitionModelChecksum.byteCount")
        and token_present(runtime_source, "WhisperRecognitionModelChecksum.byteCount")
    )
    install_info_checksum_algorithm_present = (
        token_present(catalog_source, "checksumAlgorithm")
        and token_present(source, "WhisperRecognitionModelChecksum.algorithm")
        and token_present(runtime_source, "WhisperRecognitionModelChecksum.algorithm")
    )
    install_info_checksum_source_present = (
        token_present(catalog_source, "checksumSource")
        and token_present(source, "WhisperRecognitionModelChecksumSource.artifactDigest")
        and token_present(runtime_source, "WhisperRecognitionModelChecksumSource.artifactDigest")
    )
    install_info_path_category_present = (
        token_present(catalog_source, "localPathCategory")
        and token_present(catalog_source, "WhisperRecognitionModelLocalPathCategory")
        and token_present(source, "WhisperRecognitionModelLocalPathCategory.category")
        and token_present(runtime_source, "WhisperRecognitionModelLocalPathCategory.category")
    )
    ui_model_size_display_present = (
        token_present(catalog_source, "installedSizeText")
        and token_present(ui_source, "installedSizeText")
    )
    backup_exclusion_present = token_present(source, "isExcludedFromBackup = true")
    cache_migration_present = (
        token_present(source, ".cache")
        and token_present(source, "huggingface")
        and token_present(source, "download")
        and (
            token_present(source, "migrateLegacyWhisperMenuModelIfNeeded")
            or token_present(source, "migratedModelIDs")
        )
    )

    gates = {
        "info_plist_loaded": bool(plist),
        "file_sharing_enabled": plist.get("UIFileSharingEnabled") is True,
        "opening_documents_in_place_enabled": plist.get("LSSupportsOpeningDocumentsInPlace") is True,
        "primary_storage_uses_application_support_first": primary_uses_app_support,
        "primary_storage_has_whispermodels_menu_path": primary_has_user_visible_path,
        "legacy_documents_migration_path_present": legacy_reads_documents,
        "install_metadata_written_for_hydrate": install_metadata_present,
        "install_info_byte_count_present": install_info_byte_count_present,
        "install_info_checksum_algorithm_present": install_info_checksum_algorithm_present,
        "install_info_checksum_source_present": install_info_checksum_source_present,
        "install_info_path_category_present": install_info_path_category_present,
        "ui_model_size_display_present": ui_model_size_display_present,
        "model_storage_excluded_from_backup": backup_exclusion_present,
        "huggingface_cache_migration_path_present": cache_migration_present,
    }
    findings = [
        {"gate": gate, "expected": True, "actual": value}
        for gate, value in gates.items()
        if value is not True
    ]
    status = "pass" if not findings else "fail"
    return {
        "status": status,
        "user_visible_model_storage_ready": status == "pass",
        "facts": {
            "info_plist": str(INFO_PLIST_PATH),
            "source": str(WHISPER_SOURCE_PATH),
            "catalog_source": str(WHISPER_CATALOG_PATH),
            "runtime_source": str(WHISPER_RUNTIME_PATH),
            "ui_sources": [str(WHISPER_PAD_UI_PATH), str(WHISPER_SHARED_UI_PATH), str(WHISPER_SHARED_STT_UI_PATH)],
            "storage_root": "Application Support/WhisperModels/Menu",
            "file_sharing_enabled": plist.get("UIFileSharingEnabled"),
            "opening_documents_in_place_enabled": plist.get("LSSupportsOpeningDocumentsInPlace"),
            "primary_document_directory_index": document_index,
            "primary_application_support_index": app_support_index,
        },
        "gates": gates,
        "findings": findings,
        "notes": [
            "Application Support/WhisperModels/Menu is the primary store; it is rebuildable model state, excluded from backup and not exposed through Files.",
            "Documents/WhisperModels/Menu remains only as a legacy migration source.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--require-pass", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = analyze(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and result["status"] != "pass":
        return 5
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
