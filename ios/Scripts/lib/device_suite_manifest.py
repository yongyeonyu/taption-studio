#!/usr/bin/env python3
"""Classify TaptionTests suites by whether they can pass on a PHYSICAL device.

Pure and device-free: no xcodebuild, no devicectl, no network. Import this from
orchestration scripts or run it directly to regenerate the allowlist.

Why this exists
---------------
TaptionTests holds 78 Swift Testing suites (~7113 @Test) plus ~38 XCTestCase
classes. A large slice of them read macOS source files through `#filePath`,
`FileManager.default.currentDirectoryPath`, `sourceFile`, `repositoryRoot` or
`Bundle.main.bundlePath`. Those resolve to Mac absolute paths; on a physical
iPad the file is absent and they die with NSCocoaErrorDomain 260. Running them
on-device is not "a test that fails" -- it is a test that can never pass, and
it buries the signal from the suites that can.

So this module separates the two mechanically, by source inspection, and
records WHY each exclusion happened. Excluded suites are never deleted or
edited: they stay owned by the simulator lane, where they resolve correctly.

The classifier is deliberately conservative. Anything it cannot prove safe is
put in `quarantine` rather than in the allowlist, because a false "safe" costs
a full device round-trip (~15 min) while a false "quarantine" only costs a
simulator run.

Usage
-----
    python3 ios/Scripts/lib/device_suite_manifest.py \
        --report-dir ios/Reports/DEV917P1
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Any

# --- Device-hostile markers -------------------------------------------------
# A file containing ANY of these reads something that only exists on the Mac
# build host. Keep this list tight and evidence-based: each entry corresponds
# to an observed NSCocoaErrorDomain 260 on device.
HOSTILE_PATTERNS: tuple[tuple[str, str], ...] = (
    ("source_file_path", r"#filePath"),
    ("source_file_id", r"#fileID"),
    ("cwd_scan", r"FileManager\s*(\.\w+)*\s*\.currentDirectoryPath"),
    ("repository_root", r"repositoryRoot"),
    ("source_file_symbol", r"\bsourceFile\b"),
    ("main_bundle_path", r"Bundle\.main\.bundlePath"),
    ("file_literal_url", r"URL\(fileURLWithPath:\s*#file"),
)

# Snapshot tests compare against reference images. They are not *impossible* on
# device, but they are the most likely to differ by device/render precision, so
# they run in a separate batch that is reported on its own.
QUARANTINE_PATTERNS: tuple[tuple[str, str], ...] = (
    ("snapshot_testing", r"import\s+SnapshotTesting"),
    ("assert_snapshot", r"\bassertSnapshot\s*\("),
)

# `@Suite` may carry traits or a display name, and the attached `struct` may sit
# on a later line, optionally behind other attributes:
#   @Suite
#   @Suite(.serialized)
#   @Suite("Some display name")
#   @Suite @MainActor struct Foo {
#   @Suite struct Foo {
SUITE_MARKER = re.compile(r"^@Suite\b")
# Same, for XCTestCase (the older, still-live lane).
XCTEST_MARKER = re.compile(r"^\s*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase\b")
DECL_NAME = re.compile(r"\b(?:struct|class|enum|extension)\s+(\w+)")
LOOKAHEAD_LINES = 6
# A `@Test` function makes its enclosing type a suite even when the type is not
# marked `@Suite`. Most of this target is written that way, and missing it meant
# roughly four fifths of the suites were never selected for any run.
TEST_MARKER = re.compile(r"^\s*@Test\b")
TOP_LEVEL_DECL = re.compile(
    r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:public\s+|internal\s+|fileprivate\s+|private\s+|final\s+)*"
    r"(?:struct|class|enum)\s+(\w+)"
)


def _matches(path: Path, patterns: tuple[tuple[str, str], ...]) -> str | None:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return "unreadable"
    for label, pattern in patterns:
        if re.search(pattern, text):
            return label
    return None


def _declaration_name(lines: list[str], index: int) -> str | None:
    """Find the type name a declaration attaches to, within a small lookahead."""
    window = lines[index : index + LOOKAHEAD_LINES]
    for offset, line in enumerate(window):
        # On the marker line itself, skip past the macro so `@Suite struct Foo`
        # does not match the literal word "Suite".
        match = DECL_NAME.search(line)
        if match and match.group(1) != "Suite":
            return match.group(1)
        if offset > 0 and line.strip().startswith(("@", "//")):
            continue
    return None


def _implicit_suite_names(lines: list[str]) -> list[tuple[int, str]]:
    """Top-level types in this file that hold `@Test` but are not marked `@Suite`.

    Swift Testing treats such a type as a suite, so the lane must too. Only
    top-level declarations are considered: a nested helper type is addressable
    through its outer suite and would otherwise be selected twice.
    """
    if not any(TEST_MARKER.match(line) for line in lines):
        return []

    declared: list[tuple[int, str]] = []
    for index, line in enumerate(lines):
        match = TOP_LEVEL_DECL.match(line)
        if match:
            declared.append((index, match.group(1)))

    found: list[tuple[int, str]] = []
    for position, (index, name) in enumerate(declared):
        end = declared[position + 1][0] if position + 1 < len(declared) else len(lines)
        if any(TEST_MARKER.match(candidate) for candidate in lines[index:end]):
            found.append((index, name))
    return found


def discover(repo_root: Path, tests_dir: str = "TaptionTests") -> dict[str, list[dict[str, Any]]]:
    """Walk the test target and bucket every suite/class it can find."""
    root = repo_root / tests_dir
    buckets: dict[str, list[dict[str, Any]]] = {
        "device_safe": [],
        "quarantine": [],
        "device_hostile": [],
        "unresolved": [],
    }

    for path in sorted(root.rglob("*.swift")):
        relative = str(path.relative_to(repo_root))
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()

        hostile = _matches(path, HOSTILE_PATTERNS)
        quarantine = _matches(path, QUARANTINE_PATTERNS)
        found = False

        for index, line in enumerate(lines):
            name: str | None = None
            kind = ""
            if SUITE_MARKER.match(line):
                name = _declaration_name(lines, index)
                kind = "suite"
            elif XCTEST_MARKER.match(line):
                name = XCTEST_MARKER.match(line).group(1)
                kind = "xctestcase"
            if not name:
                continue
            found = True

            entry = {"name": name, "kind": kind, "file": relative, "line": index + 1}
            if hostile:
                entry["reason"] = hostile
                buckets["device_hostile"].append(entry)
            elif quarantine:
                entry["reason"] = quarantine
                buckets["quarantine"].append(entry)
            else:
                buckets["device_safe"].append(entry)

        if not found:
            implicit = _implicit_suite_names(lines)
            for line_index, name in implicit:
                found = True
                entry = {"name": name, "kind": "suite", "file": relative, "line": line_index + 1}
                if hostile:
                    entry["reason"] = hostile
                    buckets["device_hostile"].append(entry)
                elif quarantine:
                    entry["reason"] = quarantine
                    buckets["quarantine"].append(entry)
                else:
                    buckets["device_safe"].append(entry)

        # A file could declare nothing we recognised (helper, fixture, or a
        # declaration form this parser does not know). Say so instead of
        # silently pretending the inventory is complete.
        if not found:
            buckets["unresolved"].append(
                {"name": path.stem, "kind": "file", "file": relative, "line": 0}
            )

    return buckets


def write_outputs(buckets: dict[str, list[dict[str, Any]]], report_dir: Path) -> dict[str, Path]:
    report_dir.mkdir(parents=True, exist_ok=True)
    written: dict[str, Path] = {}

    # The allowlist is what callers feed to xcodebuild as repeated
    # -only-testing:TaptionTests/<name> arguments. Quarantine is written too,
    # but as a separate file so it can never be merged in by accident.
    for key, filename in (
        ("device_safe", "device-suites-allowlist.txt"),
        ("quarantine", "device-suites-quarantine.txt"),
        ("device_hostile", "device-suites-excluded.txt"),
    ):
        path = report_dir / filename
        lines = [entry["name"] for entry in buckets[key]]
        path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
        written[key] = path

    manifest = report_dir / "device-suite-manifest.json"
    manifest.write_text(json.dumps(buckets, indent=2) + "\n", encoding="utf-8")
    written["manifest"] = manifest
    return written


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="ios/ directory (default: two levels up from this file)",
    )
    parser.add_argument(
        "--report-dir",
        type=Path,
        default=Path("Reports/DEV917P1"),
        help="where to write the allowlist / quarantine / excluded / manifest",
    )
    args = parser.parse_args()

    buckets = discover(args.repo_root)
    written = write_outputs(buckets, args.report_dir)

    print(f"device_safe   : {len(buckets['device_safe'])}")
    print(f"quarantine    : {len(buckets['quarantine'])}")
    print(f"device_hostile: {len(buckets['device_hostile'])}")
    print(f"unresolved    : {len(buckets['unresolved'])}")
    for key, path in written.items():
        print(f"  {key:14s} -> {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
