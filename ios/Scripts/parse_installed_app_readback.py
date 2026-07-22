#!/usr/bin/env python3
"""Parse a `devicectl device info apps` readback and require exact identity.

PR19 rev13 gate 3: the old install check only greped the JSON for the bundle id,
so any stale build of any version satisfied it. This parses the devicectl schema,
finds the target bundle, extracts its `version` and `bundleVersion`, and — when the
expectations are provided — requires an EXACT match. The parsed identity is
persisted (bundle id, version, bundleVersion, artifact path) so the manifest and
analyzer carry the real installed values, not a present-only boolean.

Exit 0 and write the parsed JSON when the bundle is present and (if expected)
matches; exit nonzero otherwise.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


def _apps(payload: Any) -> list[dict]:
    """devicectl nests apps under result.apps; tolerate a top-level apps list too."""
    if isinstance(payload, dict):
        result = payload.get("result")
        if isinstance(result, dict) and isinstance(result.get("apps"), list):
            return [a for a in result["apps"] if isinstance(a, dict)]
        if isinstance(payload.get("apps"), list):
            return [a for a in payload["apps"] if isinstance(a, dict)]
    return []


def _bundle_version(app: dict) -> Any:
    # Real devicectl exposes `bundleVersion`; accept `build` as a fallback alias.
    if "bundleVersion" in app:
        return app.get("bundleVersion")
    return app.get("build")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--readback", required=True)
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--expected-version", default="")
    parser.add_argument("--expected-build", default="")
    parser.add_argument("--out", required=True)
    args = parser.parse_args(argv)

    readback_path = Path(args.readback)
    try:
        payload = json.loads(readback_path.read_text(encoding="utf-8", errors="replace"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"readback unreadable: {exc}", file=sys.stderr)
        return 2

    match = next((a for a in _apps(payload)
                  if a.get("bundleIdentifier") == args.bundle_id), None)
    if match is None:
        print(f"readback did not list bundle id {args.bundle_id!r}", file=sys.stderr)
        return 3

    version = match.get("version")
    build = _bundle_version(match)
    parsed = {
        "bundle_id": args.bundle_id,
        "version": version,
        "bundle_version": build,
        "readback_path": str(readback_path),
        "matched": True,
    }

    failures: list[str] = []
    if args.expected_version and str(version) != args.expected_version:
        failures.append(f"version {version!r} != expected {args.expected_version!r}")
    if args.expected_build and str(build) != args.expected_build:
        failures.append(f"bundleVersion {build!r} != expected {args.expected_build!r}")
    if failures:
        parsed["matched"] = False
        parsed["failures"] = failures
        Path(args.out).write_text(json.dumps(parsed, indent=2) + "\n", encoding="utf-8")
        for failure in failures:
            print(f"installed-app identity mismatch: {failure}", file=sys.stderr)
        return 4

    Path(args.out).write_text(json.dumps(parsed, indent=2) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
