#!/usr/bin/env python3
"""Read-only inventory of the legacy product name ("Taption") in tracked files.

Purpose (BRD015N502): classify every case-insensitive ``taption`` occurrence so
the public-name change touches only user-visible text and never an internal
identifier (bundle ID, iCloud container, module/type names, paths).

Categories
    catalog_copy      Language/screens/*.json values in a language field
    generated_copy    Resources/*.lproj/*.strings and LanguageCatalog.json
                      (derived from catalog_copy; regenerate, never hand-edit)
    plist_visible     Info.plist display name / usage descriptions
    swift_visible     Swift string literal that reads like shipping copy
    swift_visible_filename  exported file name containing the legacy name
    swift_internal    Swift identifier, import, path, bundle ID, env var, log key
    test_or_script    Tests, scripts and tooling
    docs              docs/, AGENTS.md, .agents/
    other             everything else tracked

Gate: after the rename, ``--check`` exits 1 while any ``*_visible`` or
``*_copy`` occurrence remains.

Usage:
    inventory_app_brand.py [--json PATH] [--check]
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

LEGACY = re.compile(r"taption", re.IGNORECASE)
LANGUAGE_FIELDS = ("eng", "kor", "jpn", "spa", "fra", "deu", "por", "hin", "zho")
SWIFT_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
IDENTIFIER_LITERAL = re.compile(r"^[A-Za-z0-9_.\-/:@#$%{}()\[\]*+=,\\ ]*$")
VISIBLE_PLIST_KEYS = ("CFBundleDisplayName", "UsageDescription")
SKIP_PREFIXES = ("ios/Reports/", "handoff/")
BINARY_SUFFIXES = {
    ".png", ".jpg", ".jpeg", ".heic", ".pdf", ".mp4", ".mov", ".webm", ".caf",
    ".m4a", ".wav", ".zip", ".gz", ".a", ".xcframework", ".bin", ".mlmodel",
    ".mlpackage", ".safetensors", ".json.gz", ".sqlite", ".db", ".ttf", ".otf",
}


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def tracked_files(root: Path) -> list[str]:
    out = subprocess.run(
        ["git", "ls-files", "-z"], cwd=root, capture_output=True, check=True
    ).stdout.decode("utf-8", "replace")
    return [name for name in out.split("\0") if name]


FILENAME_LITERAL = re.compile(r'"(?:Taption[A-Za-z]*-|Taption )')

# Reviewed 2026-12-05 (W8, RESUB1204A list): literals the heuristic reads as
# visible but that never reach the user. Keyed by path and an exact substring
# of the line, so a new visible literal in the same file is still reported.
REVIEWED_INTERNAL: dict[tuple[str, str], str] = {
    ("ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift",
     'legacyLogPackageFilePrefix = "TaptionLogs-"'):
        "read-only prefix that finds packages written by older builds",
    ("ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift",
     'hasPrefix("TaptionSupport-")'):
        "read-only prefix that prunes packages written by older builds",
    ("ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift",
     '"TaptionFinalCutExport-"'):
        "app tmp staging folder prefix, cleared by Clear cache",
    ("ios/Taption/Core/Common/Utilities/YouTubeChapterExport.swift",
     "TaptionChapterTextCodec.timestamp"):
        "type name inside an interpolation; the exported line has no name",
    ("ios/Taption/Core/Release/Speech/SpeechAnalysisProvenance.swift",
     '"Taption-proprietary'):
        "licence id validated by the model boundary policy",
    ("ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift",
     'issuer == "Taption"'):
        "signed model-catalog issuer field",
}


def is_reviewed_internal(path: str, line: str) -> bool:
    return any(path == p and s in line for p, s in REVIEWED_INTERNAL)
NON_VISIBLE_HINTS = ("fatalError(", "preconditionFailure(", "TAPTION_", "AISS_",
                     "taption_webm_", "LabError", "executable")


def classify_swift_line(line: str) -> str:
    stripped = line.lstrip()
    if stripped.startswith("//"):
        return "swift_internal"
    if any(hint in line for hint in NON_VISIBLE_HINTS):
        return "swift_internal"
    for literal in SWIFT_LITERAL.findall(line):
        if not LEGACY.search(literal):
            continue
        looks_like_identifier = (
            " " not in literal
            and (
                "." in literal or "/" in literal or "_" in literal
                or literal.lower() == literal or literal.upper() == literal
            )
        )
        if looks_like_identifier:
            continue
        if FILENAME_LITERAL.match('"' + literal) and "-" in literal.split(" ")[0]:
            return "swift_visible_filename"
        if " " in literal or literal in {"Taption", "Taption Studio"}:
            return "swift_visible"
    return "swift_internal"


def classify(path: str, text: str) -> list[dict]:
    rows: list[dict] = []
    suffix = Path(path).suffix.lower()
    if path.startswith("Language/screens/") and suffix == ".json":
        try:
            entries = json.loads(text).get("entries", [])
        except json.JSONDecodeError:
            entries = []
        for entry in entries:
            key = entry.get("key") or entry.get("variable") or ""
            # The Test Console (`ios/Taption/test/TestConsoleView.swift`) is
            # compiled only under `#if DEBUG`; its copy never ships.
            catalog_category = (
                "test_or_script"
                if path == "Language/screens/internal.json"
                and key.startswith("literal_testconsoleview_")
                else "catalog_copy"
            )
            for field in LANGUAGE_FIELDS:
                value = entry.get(field)
                if isinstance(value, str) and LEGACY.search(value):
                    rows.append({
                        "category": catalog_category, "path": path,
                        "key": entry.get("key") or entry.get("variable"),
                        "field": field, "excerpt": value[:120],
                    })
            source = entry.get("source")
            if isinstance(source, str) and LEGACY.search(source):
                rows.append({
                    "category": catalog_category, "path": path,
                    "key": entry.get("key") or entry.get("variable"),
                    "field": "source", "excerpt": source[:120],
                })
        return rows

    for number, line in enumerate(text.splitlines(), start=1):
        if not LEGACY.search(line):
            continue
        if path.startswith("ios/Taption/Resources/") and (
            suffix == ".strings" or path.endswith("LanguageCatalog.json")
        ):
            category = "generated_copy"
        elif path.endswith("Info.plist"):
            category = "other"
        elif suffix == ".swift" and path.startswith("ios/Taption/") and "/test/" not in path:
            category = (
                "swift_internal" if is_reviewed_internal(path, line)
                else classify_swift_line(line)
            )
        elif suffix == ".swift" and path.startswith("ios/Packages/") and "/Tests/" not in path:
            category = "swift_internal" if path.endswith("main.swift") else classify_swift_line(line)
        elif path.startswith(("docs/", ".agents/")) or path == "AGENTS.md":
            category = "docs"
        elif (
            "Tests" in path or "/test/" in path or path.startswith("ios/Scripts/")
            or path.startswith("tools/") or "UITests" in path
        ):
            category = "test_or_script"
        else:
            category = "other"
        rows.append({
            "category": category, "path": path, "line": number,
            "excerpt": line.strip()[:140],
        })
    return rows


def plist_follow_ups(root: Path) -> list[dict]:
    """Info.plist usage keys whose value (next line) mentions the legacy name."""
    path = root / "ios/Taption/Info.plist"
    rows: list[dict] = []
    if not path.exists():
        return rows
    lines = path.read_text(encoding="utf-8").splitlines()
    for index, line in enumerate(lines):
        if "<key>" in line and any(k in line for k in VISIBLE_PLIST_KEYS):
            value = lines[index + 1] if index + 1 < len(lines) else ""
            if LEGACY.search(value):
                rows.append({
                    "category": "plist_visible", "path": "ios/Taption/Info.plist",
                    "line": index + 2, "excerpt": value.strip()[:140],
                })
    return rows


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path, help="write the full inventory here")
    parser.add_argument("--check", action="store_true",
                        help="exit 1 while user-visible legacy names remain")
    parser.add_argument("--root", type=Path, default=repo_root())
    args = parser.parse_args(argv)

    root: Path = args.root
    rows: list[dict] = []
    for name in tracked_files(root):
        if name.startswith(SKIP_PREFIXES) or Path(name).suffix.lower() in BINARY_SUFFIXES:
            continue
        try:
            text = (root / name).read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if LEGACY.search(text):
            rows.extend(classify(name, text))
    # Info.plist value lines carry the visible text; replace line-level guesses.
    rows.extend(plist_follow_ups(root))

    counts = Counter(r["category"] for r in rows)
    visible = sum(c for k, c in counts.items()
                  if k.endswith(("_visible", "_visible_filename", "catalog_copy")))
    summary = {"counts": dict(sorted(counts.items())), "user_visible_total": visible,
               "occurrences_total": len(rows)}
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps({"summary": summary, "rows": rows},
                                        ensure_ascii=False, indent=1) + "\n",
                             encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    if args.check and visible:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
