#!/usr/bin/env python3
"""Audit the local Taption Help/Support page candidate before public hosting."""

from __future__ import annotations

import argparse
import hashlib
import html
from html.parser import HTMLParser
import json
from pathlib import Path
import sys
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
from write_app_store_support_page_artifact import (  # noqa: E402
    PRIVACY_TOPIC_ID,
    load_privacy_topic,
    privacy_mentions_user_initiated_share,
    unresolved_privacy_fields,
)


DEFAULT_PAGE_PATH = Path("ios/Reports/ValidationEvidence/taption_help_support_page_candidate.html")

REQUIRED_TOKENS = [
    "Taption",
    "Help",
    "Support",
    "Auto Caption",
    "Privacy",
    "paid upfront",
    "iPad",
    "iPhone",
    "SRT",
    "on-device",
    "not uploaded",
    "Open Source Notices",
    "libfvad",
    "dav1d",
    "libwebm",
    "libvpx",
    "Opus",
    "BSD 2-Clause",
    "BSD 3-Clause",
    "WebRTC audio processing",
    "Abseil",
    "RNNoise",
    "patent notices",
    "WhisperKit",
    "Argmax OSS",
    "OpenAI Whisper",
    "first-party code",
]

FORBIDDEN_TOKENS = [
    "Remove Ads",
    "banner ad",
    "interstitial ad",
    "rewarded ad",
    "SwiftVLC",
    "libVLC",
    "Notion page not found",
    "permission denied",
    "You do not have permission",
]


class TextExtractor(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.title_parts: list[str] = []
        self.body_parts: list[str] = []
        self.html_lang = ""
        self.viewport_content = ""
        self.blocked_tags: list[str] = []
        self.remote_refs: list[str] = []
        self._in_title = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        normalized_tag = tag.lower()
        attrs_by_name = {
            key.lower(): value or ""
            for key, value in attrs
        }
        if normalized_tag == "title":
            self._in_title = True
        if normalized_tag == "html":
            self.html_lang = attrs_by_name.get("lang", "")
        if normalized_tag == "meta" and attrs_by_name.get("name", "").lower() == "viewport":
            self.viewport_content = attrs_by_name.get("content", "")
        if normalized_tag in {"script", "iframe"}:
            self.blocked_tags.append(normalized_tag)
        for key in ("src", "href", "action"):
            value = attrs_by_name.get(key, "")
            if value.startswith(("http://", "https://", "//")):
                self.remote_refs.append(value)
        for key, value in attrs:
            if key.lower() in {"content", "aria-label"} and value:
                self.body_parts.append(value)

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() == "title":
            self._in_title = False

    def handle_data(self, data: str) -> None:
        if self._in_title:
            self.title_parts.append(data)
        self.body_parts.append(data)

    @property
    def title(self) -> str:
        return " ".join(part.strip() for part in self.title_parts if part.strip())

    @property
    def text(self) -> str:
        return html.unescape(" ".join(part.strip() for part in self.body_parts if part.strip()))


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def audit(page_path: Path, repo_root: Path = Path(".")) -> dict[str, Any]:
    source = read_text(page_path)
    parser = TextExtractor()
    parser.feed(source)
    rendered_text = parser.text
    missing_tokens = sorted(token for token in REQUIRED_TOKENS if token not in rendered_text)
    forbidden_hits = sorted(token for token in FORBIDDEN_TOKENS if token in rendered_text)
    canonical_topic: dict[str, Any] | None = None
    canonical_error = ""
    try:
        canonical_topic = load_privacy_topic(repo_root)
    except ValueError as error:
        canonical_error = str(error)

    unresolved_fields = unresolved_privacy_fields(canonical_topic) if canonical_topic else []
    canonical_privacy_copy_present = bool(canonical_topic) and all(
        " ".join(entry["eng"].split()) in " ".join(rendered_text.split())
        for entry in [
            {"eng": canonical_topic["summary"]},
            *canonical_topic["slides"],
        ]
    )
    user_initiated_share = bool(canonical_topic and privacy_mentions_user_initiated_share(canonical_topic))
    data_not_collected_claim = "Data Not Collected" in rendered_text
    data_not_collected_safe = not (user_initiated_share and data_not_collected_claim)
    source_bytes = source.encode("utf-8")
    gates = {
        "page_exists": bool(source),
        "title_contains_taption_help": "Taption" in parser.title and "Help" in parser.title,
        "html_lang_en": parser.html_lang.lower().startswith("en"),
        "viewport_meta_present": "width=device-width" in parser.viewport_content,
        "no_script_or_iframe": not parser.blocked_tags,
        "no_remote_dependencies": not parser.remote_refs,
        "required_tokens_present": not missing_tokens,
        "forbidden_tokens_absent": not forbidden_hits,
        "canonical_privacy_topic_present": canonical_topic is not None,
        "canonical_privacy_has_no_unresolved_legal_placeholders": not unresolved_fields,
        "privacy_section_matches_canonical": canonical_privacy_copy_present,
        "data_not_collected_claim_is_not_auto_asserted": data_not_collected_safe,
        "body_long_enough": len(rendered_text) >= 800,
    }
    findings: list[dict[str, Any]] = []
    if missing_tokens:
        findings.append({"gate": "required_tokens_present", "missing_tokens": missing_tokens})
    if forbidden_hits:
        findings.append({"gate": "forbidden_tokens_absent", "forbidden_hits": forbidden_hits})
    if canonical_error:
        findings.append({"gate": "canonical_privacy_topic_present", "error": canonical_error})
    if unresolved_fields:
        findings.append({
            "gate": "canonical_privacy_has_no_unresolved_legal_placeholders",
            "unresolved_fields": unresolved_fields,
        })
    if canonical_topic is not None and not canonical_privacy_copy_present:
        findings.append({
            "gate": "privacy_section_matches_canonical",
            "expected": "canonical Help privacy summary and English slides",
        })
    if not data_not_collected_safe:
        findings.append({
            "gate": "data_not_collected_claim_is_not_auto_asserted",
            "reason": "canonical privacy topic documents user-initiated external sharing",
        })
    for name, passed in gates.items():
        if not passed and name not in {"required_tokens_present", "forbidden_tokens_absent"}:
            findings.append({"gate": name, "expected": True, "actual": passed})
    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "support_page_candidate_ready": passed,
        "page_path": str(page_path),
        "gates": gates,
        "findings": findings,
        "facts": {
            "title": parser.title,
            "body_length": len(rendered_text),
            "source_byte_count": len(source_bytes),
            "source_sha256": hashlib.sha256(source_bytes).hexdigest() if source else "",
            "html_lang": parser.html_lang,
            "viewport_content": parser.viewport_content,
            "blocked_tags": sorted(set(parser.blocked_tags)),
            "remote_refs": sorted(set(parser.remote_refs)),
            "missing_tokens": missing_tokens,
            "forbidden_hits": forbidden_hits,
            "canonical_privacy_topic_id": PRIVACY_TOPIC_ID if canonical_topic else "",
            "canonical_privacy_unresolved_fields": unresolved_fields,
            "canonical_privacy_mentions_user_initiated_share": user_initiated_share,
            "data_not_collected_claim_present": data_not_collected_claim,
        },
        "notes": [
            "This proves the local self-contained support-page artifact only; public URL hosting and App Store Connect entry remain account-side work.",
            "After hosting, rerun the rendered URL proof and paid public release audit with --url-render-proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--page", default=str(DEFAULT_PAGE_PATH), help="Local support page artifact")
    parser.add_argument("--require-pass", action="store_true", help="Exit nonzero unless artifact passes")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    page_path = Path(args.page)
    if not page_path.is_absolute():
        page_path = Path(args.repo_root) / page_path
    repo_root = Path(args.repo_root)
    result = audit(page_path, repo_root=repo_root)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result["support_page_candidate_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
