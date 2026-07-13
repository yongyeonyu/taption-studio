#!/usr/bin/env python3
"""Guard the current AV1 editor path wording and owner flow."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


REQUIRED_SUBSTRINGS = {
    "media_open_detects_av1": (
        "ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift",
        "detectAV1Codec",
    ),
    "media_open_prompts_transcode": (
        "ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift",
        "presentAV1TranscodingPrompt",
    ),
    "transcode_opens_output_url": (
        "ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift",
        "from: playbackURL",
    ),
    "transcode_skips_second_prompt": (
        "ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift",
        "skipAV1Prompt: true",
    ),
    "reader_writer_outputs_hevc": (
        "ios/Taption/Core/Release/Media/AV1ReaderWriterHEVCTranscoder.swift",
        "AVVideoCodecType.hevc",
    ),
    "direct_av1_registration_disabled": (
        "ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift",
        "AV1 no longer enters a direct playback path",
    ),
}

DOC_REQUIRED_SUBSTRINGS = {
    "action_items_current_path": (
        "docs/planning_queue/ACTION_ITEMS.md",
        "Pin `dav1d 1.5.2` as a standalone BSD-2-Clause",
    ),
    "nle_protocol_direct_path_warning": (
        "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md",
        "Do not describe that path as direct original-AV1",
    ),
    "lesson_current_path": (
        "docs/planning_queue/lesson_n_learned.md",
        "현재 release path는 AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다",
    ),
}

BANNED_ACTIVE_DOC_PHRASES = [
    "AV1 direct playback 계약",
    "import/playback asset은 원본 AV1을 그대로 유지한다",
    "AV1 영상 표시만 SwiftVLC/libVLC `VideoView`로 우회한다",
    "SwiftVLC `VideoView` 자체를 single source로 둔다",
    "원본 asset을 직접 플레이어에 연결한다",
]


def read_text(repo_root: Path, relative_path: str) -> str:
    path = repo_root / relative_path
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    failures: list[str] = []
    passed: list[str] = []

    for name, (relative_path, needle) in {
        **REQUIRED_SUBSTRINGS,
        **DOC_REQUIRED_SUBSTRINGS,
    }.items():
        text = read_text(repo_root, relative_path)
        if needle in text:
            passed.append(name)
        else:
            failures.append(f"missing {name}: {relative_path} lacks {needle!r}")

    active_doc_paths = [
        "docs/planning_queue/ACTION_ITEMS.md",
        "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md",
        "docs/nle_engine/NLE_GOAL_PROTOCOL.md",
        "docs/project_reference/COMPATIBLE_DEVICES.md",
        "docs/planning_queue/lesson_n_learned.md",
        "docs/nle_engine/optimize.md",
    ]
    banned_hits: list[dict[str, str]] = []
    for relative_path in active_doc_paths:
        text = read_text(repo_root, relative_path)
        for phrase in BANNED_ACTIVE_DOC_PHRASES:
            if phrase in text:
                banned_hits.append({"path": relative_path, "phrase": phrase})
                failures.append(f"banned stale AV1 direct-path phrase in {relative_path}: {phrase}")

    return {
        "status": "pass" if not failures else "fail",
        "passed_checks": sorted(passed),
        "banned_hits": banned_hits,
        "failures": failures,
        "notes": [
            "Current release path is Apple AV1 decode when available, otherwise dav1d decode -> Apple HEVC compatibility output -> native AVPlayer editing.",
            "Direct original-AV1 editor playback is a separate future gate.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
