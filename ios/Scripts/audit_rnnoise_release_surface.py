#!/usr/bin/env python3
"""Audit that RNNoise stays out of the current public release surface."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


POLICY_PATH = Path(
    ".agents/skills/taption-speech-ai/references/rnnoise-review.md"
)

ACCEPTANCE_EVIDENCE_DIR = Path("ios/Reports/ValidationEvidence")
ACCEPTANCE_EVIDENCE_GLOB = "rnnoise_source_model_acceptance_*.json"

PACKAGE_SURFACE_PATHS = [
    Path("ios/taption.xcodeproj/project.pbxproj"),
    Path("ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"),
]

APP_SOURCE_ROOTS = [
    Path("ios/Taption"),
]
APP_SOURCE_EXCLUDED_PATHS = {
    Path("ios/Taption/Core/Common/Help/HelpNoticeCatalog.swift"),
}

PUBLIC_COPY_PATHS = [
    Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift"),
    Path("ios/Taption/Core/Common/Help/HelpContent.swift"),
    Path("ios/Taption/Core/Common/Help/HelpLanguage.swift"),
]

FORBIDDEN_PACKAGE_TOKENS = [
    "RNNoise",
    "rnnoise",
    "xiph/rnnoise",
]

FORBIDDEN_APP_SOURCE_PATTERNS = {
    "rnnoise_runtime_symbol": [
        r"\bRNNoise\w*",
        r"\brnnoise\w*",
        r"\bDenoiseState\b",
        r"\brnnoise_create\b",
        r"\brnnoise_process_frame\b",
    ],
    "rnnoise_model_runtime_fetch": [
        r"https?://[^\"]*rnnoise",
        r"https?://[^\"]*xiph",
        r"\.rnnn\b",
    ],
}

FORBIDDEN_PUBLIC_COPY_TOKENS = [
    "RNNoise",
    "noise reduction",
    "noise-reduction",
]

ALLOWED_THIRD_PARTY_NOTICE = (
    "libfvad provides WebRTC-derived voice activity detection under the BSD "
    "3-Clause License. WebRTC audio processing, Abseil, RNNoise, and "
    "applicable patent notices are also included."
)

REQUIRED_POLICY_PHRASES = [
    "not sufficient for release",
    "hidden/internal",
    "do not put rnnoise on the playback/editor hot path",
    "do not fetch rnnoise model files at app runtime",
    "local wrapper spike",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def iter_source_files(root: Path) -> list[Path]:
    if not root.exists():
        return []
    allowed_suffixes = {".swift", ".h", ".m", ".mm", ".c", ".cpp", ".plist", ".xcconfig"}
    return sorted(
        path
        for path in root.rglob("*")
        if path.is_file() and path.suffix in allowed_suffixes
    )


def token_hits(text: str, tokens: list[str]) -> list[str]:
    lowered_text = text.lower()
    return sorted(token for token in tokens if token.lower() in lowered_text)


def pattern_hits(text: str, patterns: list[str]) -> list[str]:
    hits: list[str] = []
    for pattern in patterns:
        if re.search(pattern, text, flags=re.IGNORECASE | re.MULTILINE):
            hits.append(pattern)
    return hits


def strip_allowed_third_party_notices(text: str) -> str:
    return text.replace(ALLOWED_THIRD_PARTY_NOTICE, "")


def scan_package_surface(repo_root: Path) -> dict[str, list[str]]:
    hits: dict[str, list[str]] = {}
    for relative_path in PACKAGE_SURFACE_PATHS:
        file_hits = token_hits(read_text(repo_root / relative_path), FORBIDDEN_PACKAGE_TOKENS)
        if file_hits:
            hits[str(relative_path)] = file_hits
    return hits


def scan_app_source_surface(repo_root: Path) -> dict[str, dict[str, list[str]]]:
    hits: dict[str, dict[str, list[str]]] = {}
    for source_root in APP_SOURCE_ROOTS:
        for path in iter_source_files(repo_root / source_root):
            if path.relative_to(repo_root) in APP_SOURCE_EXCLUDED_PATHS:
                continue
            text = strip_allowed_third_party_notices(read_text(path))
            file_hits = {
                category: pattern_hits(text, patterns)
                for category, patterns in FORBIDDEN_APP_SOURCE_PATTERNS.items()
            }
            file_hits = {
                category: category_hits
                for category, category_hits in file_hits.items()
                if category_hits
            }
            if file_hits:
                hits[str(path.relative_to(repo_root))] = file_hits
    return hits


def scan_public_copy(repo_root: Path) -> dict[str, list[str]]:
    hits: dict[str, list[str]] = {}
    for relative_path in PUBLIC_COPY_PATHS:
        text = strip_allowed_third_party_notices(read_text(repo_root / relative_path))
        file_hits = token_hits(text, FORBIDDEN_PUBLIC_COPY_TOKENS)
        if file_hits:
            hits[str(relative_path)] = file_hits
    return hits


def scan_acceptance_evidence(repo_root: Path) -> dict[str, Any]:
    """Cross-check every RNNoise source/model acceptance evidence JSON so that
    any generated acceptance record must still report ``status == "blocked"``
    and ``app_target_integration_allowed`` is False. No generated record means
    there is no release acceptance to carry forward; the source and policy
    gates remain authoritative."""
    evidence_dir = repo_root / ACCEPTANCE_EVIDENCE_DIR
    matches = (
        sorted(evidence_dir.glob(ACCEPTANCE_EVIDENCE_GLOB))
        if evidence_dir.exists()
        else []
    )
    files: list[dict[str, Any]] = []
    violations: list[dict[str, Any]] = []
    for path in matches:
        relative = str(path.relative_to(repo_root))
        try:
            payload: Any = json.loads(read_text(path))
        except json.JSONDecodeError:
            payload = None
        if not isinstance(payload, dict):
            violations.append({"path": relative, "reason": "unreadable_or_non_object"})
            continue
        status = payload.get("status")
        integration_allowed = payload.get("app_target_integration_allowed")
        files.append(
            {
                "path": relative,
                "status": status,
                "app_target_integration_allowed": integration_allowed,
            }
        )
        if status != "blocked":
            violations.append(
                {"path": relative, "field": "status", "expected": "blocked", "actual": status}
            )
        if integration_allowed is not False:
            violations.append(
                {
                    "path": relative,
                    "field": "app_target_integration_allowed",
                    "expected": False,
                    "actual": integration_allowed,
                }
            )
    return {
        "matched_paths": [str(path.relative_to(repo_root)) for path in matches],
        "files": files,
        "violations": violations,
        "found": bool(matches),
    }


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    policy_text = read_text(repo_root / POLICY_PATH)
    policy_text_normalized = " ".join(policy_text.lower().split())
    missing_policy_phrases = sorted(
        phrase
        for phrase in REQUIRED_POLICY_PHRASES
        if phrase not in policy_text_normalized
    )
    package_hits = scan_package_surface(repo_root)
    app_source_hits = scan_app_source_surface(repo_root)
    public_copy_hits = scan_public_copy(repo_root)
    acceptance_evidence = scan_acceptance_evidence(repo_root)

    gates = {
        "policy_document_present": bool(policy_text),
        "rnnoise_hidden_internal_policy_documented": not missing_policy_phrases,
        "no_rnnoise_package_or_project_link": not package_hits,
        "no_rnnoise_app_target_runtime_surface": not app_source_hits,
        "no_rnnoise_public_copy_surface": not public_copy_hits,
        "rnnoise_acceptance_evidence_blocked": not acceptance_evidence["violations"],
    }

    findings: list[dict[str, Any]] = []
    if not gates["policy_document_present"]:
        findings.append({"gate": "policy_document_present", "path": str(POLICY_PATH)})
    if missing_policy_phrases:
        findings.append(
            {
                "gate": "rnnoise_hidden_internal_policy_documented",
                "path": str(POLICY_PATH),
                "missing_phrases": missing_policy_phrases,
            }
        )
    if package_hits:
        findings.append({"gate": "no_rnnoise_package_or_project_link", "hits": package_hits})
    if app_source_hits:
        findings.append({"gate": "no_rnnoise_app_target_runtime_surface", "hits": app_source_hits})
    if public_copy_hits:
        findings.append({"gate": "no_rnnoise_public_copy_surface", "hits": public_copy_hits})
    if not gates["rnnoise_acceptance_evidence_blocked"]:
        findings.append(
            {
                "gate": "rnnoise_acceptance_evidence_blocked",
                "found": acceptance_evidence["found"],
                "matched_paths": acceptance_evidence["matched_paths"],
                "violations": acceptance_evidence["violations"],
            }
        )

    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "rnnoise_release_surface_ready": passed,
        "gates": gates,
        "findings": findings,
        "facts": {
            "policy_path": str(POLICY_PATH),
            "package_surface_paths": [str(path) for path in PACKAGE_SURFACE_PATHS],
            "app_source_roots": [str(path) for path in APP_SOURCE_ROOTS],
            "app_source_excluded_paths": [
                str(path) for path in sorted(APP_SOURCE_EXCLUDED_PATHS)
            ],
            "public_copy_paths": [str(path) for path in PUBLIC_COPY_PATHS],
            "allowed_third_party_notice": ALLOWED_THIRD_PARTY_NOTICE,
            "package_hits": package_hits,
            "app_source_hits": app_source_hits,
            "public_copy_hits": public_copy_hits,
            "missing_policy_phrases": missing_policy_phrases,
            "acceptance_evidence_paths": acceptance_evidence["matched_paths"],
            "acceptance_evidence_files": acceptance_evidence["files"],
            "acceptance_evidence_violations": acceptance_evidence["violations"],
        },
        "notes": [
            "This is a release-surface guard; it does not implement RNNoise.",
            "The future wrapper spike should stay outside the app target until source, model, performance, and App Review proof are accepted.",
            "Fail-closed: the RNNoise source/model acceptance evidence JSON must still report status=blocked and app_target_integration_allowed=false.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless RNNoise is absent from the current public release surface.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    # Fail closed by default (consistent with the other release gates): a
    # violation must exit non-zero even if a caller forgot --require-pass.
    if not result["rnnoise_release_surface_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
