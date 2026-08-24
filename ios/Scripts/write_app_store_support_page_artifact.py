#!/usr/bin/env python3
"""Write Taption's self-contained public Help, Support and Privacy page."""

from __future__ import annotations

import argparse
import html
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_OUTPUT_PATH = Path(
    "ios/Reports/ValidationEvidence/taption_help_support_page_candidate.html"
)
PRIVACY_TOPIC_ID = "help-privacy-policy"
LEGAL_PLACEHOLDER_MARKERS = (
    "pending legal owner confirmation",
    "pending owner confirmation",
    "legal-owner placeholder",
    "requires legal review",
    "must be reconciled before release",
    "must be confirmed before release",
)
USER_INITIATED_SHARE_MARKERS = (
    "explicitly export or share",
    "explicitly exports or shares",
    "explicit exports or shares",
    "support share",
    "destination you select",
    "recipient",
)

PAGE_SOURCE = """\
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Taption Help and Support</title>
  <meta name="description" content="Taption Help, Support, Privacy, and Open Source Notices.">
  <style>
    :root { color-scheme: light dark; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
    body { margin: 0 auto; max-width: 760px; padding: 32px 20px 64px; line-height: 1.55; }
    h1 { margin-bottom: 8px; }
    h2 { margin-top: 32px; }
    .summary { font-size: 1.08rem; }
  </style>
</head>
<body>
  <main>
    <h1>Taption Help and Support</h1>
    <p class="summary">Taption is a paid upfront subtitle editor for iPad and iPhone. It opens and edits SRT captions with a touch-first, frame-based video timeline.</p>

    <h2>Auto Caption</h2>
    <p>Auto Caption creates on-device subtitle drafts. User media, subtitle text, waveform data, Auto Caption drafts, and local diagnostics are not uploaded by the current app build. Downloaded model resources stay in the app container and can be removed from the Auto Caption menu.</p>

    <h2>Editing Help</h2>
    <p>Open a video, an SRT file, or a matching video and SRT pair. Taption keeps the subtitle editor, video preview, waveform, ruler, fixed-center playhead, clip lane, and subtitle lane synchronized to the same project frame.</p>
    <p>Pan or pinch the timeline from its navigation surfaces. Drag subtitle arrows to trim start and end frames, use connected-boundary handles where available, and use snapping to align edits with nearby subtitle, clip, cut, or playhead boundaries.</p>

    <h2>Support</h2>
    <p>For support, contact support@taption.app. Include the Taption version and build, device model, iOS or iPadOS version, orientation, and a short description of the video and subtitle workflow.</p>

    __CANONICAL_PRIVACY_SECTION__

    <h2>Open Source Notices</h2>
    <p>Taption bundles permissively licensed open-source components and the complete matching license files in the app.</p>
    <p>Video and audio codec components include dav1d under BSD 2-Clause terms, plus libwebm, libvpx, and Opus under BSD 3-Clause terms.</p>
    <p>Voice activity detection uses libfvad under BSD 3-Clause terms, including its WebRTC-derived attribution and patent notice.</p>
    <p>Noise reduction uses WebRTC audio processing. The bundled notices also cover Abseil, RNNoise, and applicable patent notices.</p>
    <p>WhisperKit from Argmax OSS 1.0.0 runs speech recognition under the MIT License. Its notices cover Apache 2.0 swift-transformers-derived code. Downloaded OpenAI Whisper model code and weights are MIT-licensed.</p>
    <p>Speaker diarization uses Taption first-party code and does not bundle an external diarization model.</p>
  </main>
</body>
</html>
"""


class PrivacySourceError(ValueError):
    """The canonical privacy topic is missing or not release-ready."""


def load_privacy_topic(repo_root: Path) -> dict[str, Any]:
    source_path = repo_root / "Language/screens/help.json"
    try:
        payload = json.loads(source_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise PrivacySourceError(f"cannot read canonical Help source: {source_path}") from error

    entries = [
        entry
        for entry in payload.get("entries", [])
        if entry.get("topicID") == PRIVACY_TOPIC_ID
    ]
    if not entries:
        raise PrivacySourceError(f"missing canonical topic: {PRIVACY_TOPIC_ID}")

    summary_entries = [entry for entry in entries if entry.get("kind") == "helpTopicSummary"]
    slide_entries = [entry for entry in entries if entry.get("kind") == "helpSlide"]
    if len(summary_entries) != 1 or not slide_entries:
        raise PrivacySourceError("canonical privacy topic must contain one summary and slides")

    summary = summary_entries[0].get("eng")
    slides = sorted(slide_entries, key=lambda entry: entry.get("slideOrder", 0))
    if not isinstance(summary, str) or not summary.strip():
        raise PrivacySourceError("canonical privacy summary is empty")
    if any(not isinstance(entry.get("eng"), str) or not entry["eng"].strip() for entry in slides):
        raise PrivacySourceError("canonical privacy English slide copy is incomplete")

    return {"summary": summary.strip(), "slides": slides}


def unresolved_privacy_fields(topic: dict[str, Any]) -> list[str]:
    findings: list[str] = []
    values = [topic["summary"]]
    values.extend(entry["eng"] for entry in topic["slides"])
    for value in values:
        lowered = value.lower()
        if any(marker in lowered for marker in LEGAL_PLACEHOLDER_MARKERS):
            findings.append(value)
    return findings


def privacy_mentions_user_initiated_share(topic: dict[str, Any]) -> bool:
    text = " ".join([topic["summary"], *(entry["eng"] for entry in topic["slides"])])
    lowered = text.lower()
    return any(marker in lowered for marker in USER_INITIATED_SHARE_MARKERS)


def canonical_privacy_section(topic: dict[str, Any]) -> str:
    parts = [
        '<h2 id="privacy">Privacy</h2>',
        f"<p>{html.escape(topic['summary'])}</p>",
    ]
    for entry in topic["slides"]:
        heading, _, body = entry["eng"].partition("\n")
        if not body:
            raise PrivacySourceError(f"canonical privacy slide has no heading/body: {entry.get('slideID', '')}")
        parts.append(f"<h3>{html.escape(heading)}</h3>")
        parts.append(f"<p>{html.escape(body)}</p>")
    return "\n    ".join(parts)


def render_page(repo_root: Path) -> str:
    topic = load_privacy_topic(repo_root)
    unresolved = unresolved_privacy_fields(topic)
    if unresolved:
        raise PrivacySourceError(
            "canonical privacy topic contains unresolved legal fields; "
            "publication is blocked"
        )
    if "__CANONICAL_PRIVACY_SECTION__" not in PAGE_SOURCE:
        raise PrivacySourceError("support page template is missing the privacy insertion point")
    return PAGE_SOURCE.replace("__CANONICAL_PRIVACY_SECTION__", canonical_privacy_section(topic), 1)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT_PATH), help="HTML output path")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    output_path = Path(args.output)
    if not output_path.is_absolute():
        output_path = Path(args.repo_root) / output_path
    try:
        page = render_page(Path(args.repo_root))
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(page, encoding="utf-8")
    except PrivacySourceError as error:
        print(f"error: {error}", file=sys.stderr)
        return 5
    print(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
