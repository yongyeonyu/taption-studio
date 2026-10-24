#!/usr/bin/env python3
"""UIUX022A01 item 1 — replace numeric .padding() literals with design tokens.

Scope: exactly the six files the review named. The replacement is value-exact:
only literals equal to a semantic spacing token (4/8/12/16) are rewritten, so
every rendered pixel is unchanged. Literals with no matching token are left
alone and reported, because inventing a mapping would change layout.

Usage:
  python3 replace_padding_tokens.py --dry-run
  python3 replace_padding_tokens.py --apply
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]  # ios/

FILES = [
    "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
    "Taption/UI/Release/SubtitleEditorSearchReplaceControls.swift",
    "Taption/UI/Release/Components/Help/HelpScreenView.swift",
    "Taption/UI/Release/VideoPlayerPanelOverlays.swift",
    "Taption/UI/Release/SubtitleEditorPanelView.swift",
    "Taption/UI/Release/WaveformVADRunPopupView.swift",
]

# value -> token name. Only exact semantic spacing tokens.
TOKENS = {
    4: "TaptionDesignMetrics.microSpacing",
    8: "TaptionDesignMetrics.compactSpacing",
    12: "TaptionDesignMetrics.standardSpacing",
    16: "TaptionDesignMetrics.standardPadding",
}

# .padding( ... ) with no nested parentheses inside the argument list.
PADDING_RE = re.compile(r"\.padding\(([^()]*)\)")
# A bare numeric literal, not part of an identifier or a larger expression.
NUM_RE = re.compile(r"(?<![\w.])-?\d+(?:\.\d+)?(?![\w.])")


def rewrite_line(line: str) -> tuple[str, int, list[str]]:
    """Return (new_line, replacements, unmapped_literals)."""
    if line.lstrip().startswith("//"):
        return line, 0, []

    count = 0
    unmapped: list[str] = []

    def fix(match: re.Match[str]) -> str:
        nonlocal count
        args = match.group(1)
        out = []
        for piece in args.split(","):
            stripped = piece.strip()
            if stripped.startswith("."):
                # edge spec such as .horizontal / .top
                out.append(piece)
                continue
            numeric = NUM_RE.fullmatch(stripped)
            if not numeric:
                out.append(piece)
                continue
            value = float(stripped)
            if value.is_integer() and int(value) in TOKENS:
                token = TOKENS[int(value)]
                out.append(piece.replace(stripped, token, 1))
                count += 1
            else:
                unmapped.append(stripped)
                out.append(piece)
        return ".padding(" + ",".join(out) + ")"

    new_line = PADDING_RE.sub(fix, line)
    return new_line, count, unmapped


def main() -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--dry-run", action="store_true")
    group.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    total = 0
    total_unmapped: list[tuple[str, str]] = []

    for rel in FILES:
        path = ROOT / rel
        if not path.is_file():
            print(f"MISSING {rel}", file=sys.stderr)
            return 1

        original = path.read_text(encoding="utf-8")
        lines = original.split("\n")
        new_lines = []
        file_count = 0
        for line in lines:
            new_line, count, unmapped = rewrite_line(line)
            new_lines.append(new_line)
            file_count += count
            for value in unmapped:
                total_unmapped.append((rel, value))

        changed = "\n".join(new_lines)
        total += file_count
        print(f"{file_count:3d} replaced  {rel}")
        if args.apply and changed != original:
            path.write_text(changed, encoding="utf-8")

    print(f"\ntotal replaced: {total}")
    if total_unmapped:
        print("\nleft as literals (no matching semantic token):")
        for rel, value in total_unmapped:
            print(f"  {value:>6}  {rel}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
