#!/usr/bin/env python3
"""Clear a stale Xcode incremental build before reusing a DerivedData lane.

INCBLD1212: with Xcode 27's incremental Debug build, changing the body of an
opaque-result declaration (`func x() -> some View`, `var x: some View`) did not
recompile another file that embedded it. The app then ran the old layout, or
crashed with EXC_BAD_ACCESS once the underlying type's size changed. A clean
build was correct every time.

This guard keeps a stamp in the DerivedData lane: the content hash of every app
or test source file that declares such a member (other than `body`). When any of
those files changed, appeared or lost its declarations since the last stamp,
the app project's intermediates (`Build/Intermediates.noindex/taption.build`)
are removed so the next build recompiles the app and test targets. Package
intermediates, SourcePackages and the module cache are kept.

Run it while holding the build lock, right before `xcodebuild`.
TAPTION_SKIP_INCREMENTAL_BUILD_GUARD=1 skips it for a deliberate one-off.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sys

STAMP_NAME = ".taption-incremental-build-guard.json"
STAMP_VERSION = 1
SOURCE_DIRS = ("Taption", "TaptionTests", "TaptionTestsApp", "TaptionUITests")
APP_INTERMEDIATES = Path("Build") / "Intermediates.noindex" / "taption.build"

# `-> some` only appears in a function or subscript result; closures cannot
# return an opaque type. A stored or computed `var` other than `body` counts
# too: a view's own `body` is reached through its protocol witness, not
# embedded in another file's type.
OPAQUE_FUNC = re.compile(r"->\s*some\s")
OPAQUE_VAR = re.compile(r"\bvar\s+(?!body\b)[A-Za-z_][A-Za-z0-9_]*\s*:\s*some\s")


def declares_opaque_member(text: str) -> bool:
    return bool(OPAQUE_FUNC.search(text) or OPAQUE_VAR.search(text))


def fingerprint(ios_root: Path) -> dict[str, str]:
    result: dict[str, str] = {}
    for directory in SOURCE_DIRS:
        base = ios_root / directory
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.swift")):
            data = path.read_bytes()
            if declares_opaque_member(data.decode("utf-8", errors="replace")):
                result[path.relative_to(ios_root).as_posix()] = hashlib.sha256(data).hexdigest()
    return result


def read_stamp(derived_data: Path) -> dict[str, str] | None:
    try:
        stamp = json.loads((derived_data / STAMP_NAME).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(stamp, dict) or stamp.get("version") != STAMP_VERSION:
        return None
    files = stamp.get("files")
    return files if isinstance(files, dict) else None


def changed_files(previous: dict[str, str], current: dict[str, str]) -> list[str]:
    return sorted(
        path for path in set(previous) | set(current) if previous.get(path) != current.get(path)
    )


def run(ios_root: Path, derived_data: Path, dry_run: bool = False) -> tuple[str, list[str]]:
    """Return (verdict, changed paths). Verdict: clean, fresh-clean, unchanged, empty."""
    current = fingerprint(ios_root)
    previous = read_stamp(derived_data)
    intermediates = derived_data / APP_INTERMEDIATES

    if previous is None:
        changed = sorted(current)
        verdict = "fresh-clean" if intermediates.exists() else "empty"
    else:
        changed = changed_files(previous, current)
        if not changed:
            verdict = "unchanged"
        else:
            verdict = "clean" if intermediates.exists() else "empty"

    if dry_run:
        return verdict, changed
    if verdict in ("clean", "fresh-clean"):
        shutil.rmtree(intermediates)
    derived_data.mkdir(parents=True, exist_ok=True)
    (derived_data / STAMP_NAME).write_text(
        json.dumps({"version": STAMP_VERSION, "files": current}, indent=1, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    return verdict, changed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--derived-data", required=True, type=Path)
    parser.add_argument("--ios-root", type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    if os.environ.get("TAPTION_SKIP_INCREMENTAL_BUILD_GUARD") == "1":
        print("incremental build guard: skipped (TAPTION_SKIP_INCREMENTAL_BUILD_GUARD=1)")
        return 0

    verdict, changed = run(args.ios_root.resolve(), args.derived_data, args.dry_run)
    removed = "would remove" if args.dry_run else "removed"
    if verdict == "clean":
        shown = ", ".join(changed[:5]) + (f" (+{len(changed) - 5})" if len(changed) > 5 else "")
        print(f"incremental build guard: opaque-result sources changed ({shown}); "
              f"{removed} {APP_INTERMEDIATES} for a clean app build")
    elif verdict == "fresh-clean":
        print(f"incremental build guard: no stamp in this lane; {removed} {APP_INTERMEDIATES} once")
    else:
        print(f"incremental build guard: {verdict}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
