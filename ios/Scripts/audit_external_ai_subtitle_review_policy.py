#!/usr/bin/env python3
"""Audit Taption's external AI subtitle review source-surface policy."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


POLICY_PATH = Path("docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md")

PACKAGE_SURFACE_PATHS = [
    Path("ios/taption.xcodeproj/project.pbxproj"),
    Path("ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"),
]

APP_SOURCE_ROOTS = [
    Path("ios/Taption"),
]

FORBIDDEN_PROVIDER_PACKAGE_TOKENS = [
    "AIProxy",
    "AnthropicSDK",
    "ClaudeSDK",
    "CohereSwift",
    "FirebaseAI",
    "GoogleGenerativeAI",
    "MistralAI",
    "OpenAIKit",
    "OpenAISwift",
    "anthropic-sdk",
    "google-generativeai",
    "swift-openai",
]

FORBIDDEN_RUNTIME_PATTERNS = {
    "provider_api_url": [
        r"api\.anthropic\.com",
        r"api\.cartesia\.ai",
        r"api\.cohere\.ai",
        r"api\.elevenlabs\.io",
        r"api\.mistral\.ai",
        r"api\.openai\.com",
        r"generativelanguage\.googleapis\.com",
        r"openrouter\.ai",
    ],
    "provider_api_key_literal": [
        r"\bANTHROPIC_API_KEY\b",
        r"\bCARTESIA_API_KEY\b",
        r"\bCLAUDE_API_KEY\b",
        r"\bCOHERE_API_KEY\b",
        r"\bELEVENLABS_API_KEY\b",
        r"\bGEMINI_API_KEY\b",
        r"\bGOOGLE_AI_API_KEY\b",
        r"\bMISTRAL_API_KEY\b",
        r"\bOPENAI_API_KEY\b",
    ],
    "provider_sdk_import": [
        r"^\s*import\s+AIProxy\b",
        r"^\s*import\s+Anthropic\b",
        r"^\s*import\s+Claude\b",
        r"^\s*import\s+Cohere\b",
        r"^\s*import\s+FirebaseAI\b",
        r"^\s*import\s+GoogleGenerativeAI\b",
        r"^\s*import\s+MistralAI\b",
        r"^\s*import\s+OpenAI\b",
    ],
}

# The release requirements allow exactly each provider transport owner to name
# its own provider host (FEAT-028 Phase 1). The allowance is per file and per
# pattern: the file may not name any other provider host, key literal or SDK.
PROVIDER_HOST_ALLOWLIST = {
    "ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift": {
        "provider_api_url": [r"api\.anthropic\.com"],
    },
    # FNR1207A01 (owner 2026-12-08): cloud speech recognition as a beta,
    # opt-in engine with the user's own key. Only its runtime names the host.
    "ios/Taption/Core/Release/Speech/CartesiaInkRecognitionRuntime.swift": {
        "provider_api_url": [r"api\.cartesia\.ai"],
    },
    # ELB1209A01 (owner 2026-12-09, 2026-12-12): ElevenLabs Scribe as the
    # second opt-in cloud recognition provider, same frame as Cartesia.
    "ios/Taption/Core/Release/Speech/ElevenLabsScribeRecognitionRuntime.swift": {
        "provider_api_url": [r"api\.elevenlabs\.io"],
    },
}

# Owner decision 2026-11-29 (AIASST1128): an app-owned relay is the default
# path; a user-owned key (AIX1125P00) stays a later second path. No provider
# key or provider SDK ships in the app bundle.
REQUIRED_POLICY_FLAGS = {
    "manual_srt_beta_only": "false",
    "user_owned_provider_key_only": "false",
    "app_owned_relay_default": "true",
    "default_source_media_upload": "false",
    "subtitle_text_requires_explicit_action": "true",
    "provider_credentials_in_release": "false",
    "provider_sdk_in_release": "false",
}

POLICY_BLOCK_PATTERN = re.compile(
    r"<!--\s*taption-external-ai-policy(?P<body>.*?)-->",
    flags=re.DOTALL | re.IGNORECASE,
)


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
    allowed_suffixes = {".swift", ".plist", ".entitlements", ".xcconfig"}
    return sorted(
        path
        for path in root.rglob("*")
        if path.is_file() and path.suffix in allowed_suffixes
    )


def token_hits(text: str, tokens: list[str]) -> list[str]:
    return sorted(token for token in tokens if token in text)


def pattern_hits(text: str, patterns: list[str]) -> list[str]:
    hits: list[str] = []
    for pattern in patterns:
        if re.search(pattern, text, flags=re.MULTILINE):
            hits.append(pattern)
    return hits


def parse_policy_flags(text: str) -> dict[str, str]:
    match = POLICY_BLOCK_PATTERN.search(text)
    if match is None:
        return {}

    flags: dict[str, str] = {}
    for raw_line in match.group("body").splitlines():
        key, separator, value = raw_line.strip().partition("=")
        if separator:
            flags[key.strip()] = value.strip().lower()
    return flags


def scan_package_surface(repo_root: Path) -> dict[str, list[str]]:
    hits: dict[str, list[str]] = {}
    for relative_path in PACKAGE_SURFACE_PATHS:
        text = read_text(repo_root / relative_path)
        file_hits = token_hits(text, FORBIDDEN_PROVIDER_PACKAGE_TOKENS)
        if file_hits:
            hits[str(relative_path)] = file_hits
    return hits


def scan_runtime_surface(repo_root: Path) -> dict[str, dict[str, list[str]]]:
    hits: dict[str, dict[str, list[str]]] = {}
    for source_root in APP_SOURCE_ROOTS:
        for path in iter_source_files(repo_root / source_root):
            text = read_text(path)
            relative = path.relative_to(repo_root).as_posix()
            allowed = PROVIDER_HOST_ALLOWLIST.get(relative, {})
            file_hits = {
                category: [
                    hit
                    for hit in pattern_hits(text, patterns)
                    if hit not in allowed.get(category, [])
                ]
                for category, patterns in FORBIDDEN_RUNTIME_PATTERNS.items()
            }
            file_hits = {
                category: category_hits
                for category, category_hits in file_hits.items()
                if category_hits
            }
            if file_hits:
                hits[str(path.relative_to(repo_root))] = file_hits
    return hits


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    policy_text = read_text(repo_root / POLICY_PATH)
    policy_flags = parse_policy_flags(policy_text)
    invalid_policy_flags = sorted(
        key
        for key, expected_value in REQUIRED_POLICY_FLAGS.items()
        if policy_flags.get(key) != expected_value
    )
    package_hits = scan_package_surface(repo_root)
    runtime_hits = scan_runtime_surface(repo_root)

    gates = {
        "policy_document_present": bool(policy_text),
        "manual_srt_policy_documented": not invalid_policy_flags,
        "no_external_ai_provider_sdk_packages": not package_hits,
        "no_external_ai_runtime_api_surface": not runtime_hits,
        "no_default_source_media_upload_contract": (
            policy_flags.get("default_source_media_upload") == "false"
        ),
    }

    findings: list[dict[str, Any]] = []
    if not gates["policy_document_present"]:
        findings.append({"gate": "policy_document_present", "path": str(POLICY_PATH)})
    if invalid_policy_flags:
        findings.append(
            {
                "gate": "manual_srt_policy_documented",
                "path": str(POLICY_PATH),
                "invalid_or_missing_policy_flags": invalid_policy_flags,
            }
        )
    if package_hits:
        findings.append(
            {
                "gate": "no_external_ai_provider_sdk_packages",
                "hits": package_hits,
            }
        )
    if runtime_hits:
        findings.append(
            {
                "gate": "no_external_ai_runtime_api_surface",
                "hits": runtime_hits,
            }
        )
    if not gates["no_default_source_media_upload_contract"]:
        findings.append(
            {
                "gate": "no_default_source_media_upload_contract",
                "path": str(POLICY_PATH),
            }
        )

    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "external_ai_subtitle_review_policy_ready": passed,
        "gates": gates,
        "findings": findings,
        "facts": {
            "policy_path": str(POLICY_PATH),
            "package_surface_paths": [str(path) for path in PACKAGE_SURFACE_PATHS],
            "app_source_roots": [str(path) for path in APP_SOURCE_ROOTS],
            "provider_host_allowlist": PROVIDER_HOST_ALLOWLIST,
            "package_hits": package_hits,
            "runtime_hits": runtime_hits,
            "policy_flags": policy_flags,
            "invalid_or_missing_policy_flags": invalid_policy_flags,
            "missing_policy_phrases": [],
        },
        "notes": [
            "This audit allows local Whisper model IDs such as openai/whisper.",
            "It is a source-surface gate, not a privacy-law or provider account approval.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless the external AI subtitle review policy passes.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result["external_ai_subtitle_review_policy_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
