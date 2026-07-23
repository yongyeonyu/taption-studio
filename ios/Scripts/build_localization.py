#!/usr/bin/env python3
"""Build Taption's editable Language catalog into app resources.

The authoring source of truth is ``Language/screens/*.json`` at the repository
root.  Every entry keeps all supported languages side by side:

    {
      "variable": "openFilesMenuTitle",
      "source": "File",
      "eng": "File",
      "kor": "파일",
      "jpn": "N/A",
      "spa": "N/A",
      "fra": "N/A",
      "deu": "N/A",
      "por": "N/A",
      "hin": "N/A",
      "zho": "N/A"
    }

``source`` is the stable legacy lookup value used by existing Swift call sites.
Owners normally edit only the three-letter language fields.  ``N/A`` is not
shipped as visible text: the app falls back to English immediately and requests
an on-device Apple Translation result, which is cached by catalog signature.

Commands:
    build_localization.py write
    build_localization.py check
    build_localization.py report
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

LANG_FIELD_TO_LPROJ = {
    "eng": "en",
    "kor": "ko",
    "jpn": "ja",
    "spa": "es",
    "fra": "fr",
    "deu": "de",
    "por": "pt",
    "hin": "hi",
    "zho": "zh-Hans",
}
LANGUAGE_FIELDS = tuple(LANG_FIELD_TO_LPROJ)
NOT_AVAILABLE = "N/A"
SCHEMA_VERSION = 2

STRINGS_LINE = re.compile(
    r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;'
)
_UNESCAPE_MAP = {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def language_dir(root: Path) -> Path:
    return root / "Language" / "screens"


def resources_dir(root: Path) -> Path:
    return root / "ios" / "Taption" / "Resources"


def _unescape(value: str) -> str:
    if "\\" not in value:
        return value
    out: list[str] = []
    index = 0
    while index < len(value):
        char = value[index]
        if char == "\\" and index + 1 < len(value):
            next_char = value[index + 1]
            out.append(_UNESCAPE_MAP.get(next_char, next_char))
            index += 2
        else:
            out.append(char)
            index += 1
    return "".join(out)


def _escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\t", "\\t")
    )


def parse_strings(path: Path) -> list[tuple[str, str]]:
    pairs: list[tuple[str, str]] = []
    if not path.exists():
        return pairs
    for line in path.read_text(encoding="utf-8").splitlines():
        match = STRINGS_LINE.match(line)
        if match:
            pairs.append((_unescape(match.group(1)), _unescape(match.group(2))))
    return pairs


def _read_screen(path: Path) -> tuple[str, list[dict]]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if payload.get("schemaVersion") != SCHEMA_VERSION:
        raise ValueError(
            f"{path}: schemaVersion must be {SCHEMA_VERSION}, "
            f"got {payload.get('schemaVersion')!r}"
        )
    screen = payload.get("screen")
    if not isinstance(screen, str) or not screen.strip():
        raise ValueError(f"{path}: non-empty screen is required")
    entries = payload.get("entries")
    if not isinstance(entries, list):
        raise ValueError(f"{path}: entries must be an array")
    return screen, entries


def load_catalog(root: Path) -> list[dict]:
    entries: list[dict] = []
    seen_variables: dict[str, Path] = {}
    seen_keys: dict[str, str] = {}
    for path in sorted(language_dir(root).glob("*.json")):
        screen, screen_entries = _read_screen(path)
        for raw in screen_entries:
            if not isinstance(raw, dict):
                raise ValueError(f"{path}: every entry must be an object")
            entry = dict(raw)
            variable = entry.get("variable")
            if not isinstance(variable, str) or not variable.strip():
                raise ValueError(f"{path}: every entry needs a non-empty variable")
            if variable in seen_variables:
                raise ValueError(
                    f"{path}: duplicate variable {variable!r}; "
                    f"already in {seen_variables[variable]}"
                )
            seen_variables[variable] = path
            entry["screen"] = screen
            source = entry.get("source")
            key = entry.get("key")
            if not isinstance(source, str) or not source:
                raise ValueError(f"{path}: {variable} needs a non-empty source")
            if key is not None and (not isinstance(key, str) or not key):
                raise ValueError(f"{path}: {variable} has an invalid key")
            for field in LANGUAGE_FIELDS:
                value = entry.get(field)
                if not isinstance(value, str) or not value:
                    raise ValueError(f"{path}: {variable} needs {field}")
            if entry["eng"] == NOT_AVAILABLE:
                raise ValueError(f"{path}: {variable} English base cannot be N/A")
            if key:
                previous = seen_keys.get(key)
                if previous and previous != variable:
                    raise ValueError(
                        f"{path}: key {key!r} is used by both {previous} and {variable}"
                    )
                seen_keys[key] = variable
            entries.append(entry)
    if not entries:
        raise ValueError(f"no catalog files found under {language_dir(root)}")
    return entries


def target_for(entry: dict, language_field: str) -> str | None:
    value = entry[language_field].strip()
    if not value or value == NOT_AVAILABLE:
        return None
    return value


def emitted_pairs(entries: list[dict], language_field: str) -> list[tuple[str, str]]:
    pairs: list[tuple[str, str]] = []
    positions: dict[str, int] = {}
    for entry in entries:
        target = target_for(entry, language_field)
        if target is None:
            continue
        lookup_values = [entry["variable"]]
        if entry.get("key"):
            lookup_values.append(entry["key"])
        if entry.get("emitSource", True):
            lookup_values.append(entry["source"])
        for lookup in lookup_values:
            if lookup in positions:
                pairs[positions[lookup]] = (lookup, target)
            else:
                positions[lookup] = len(pairs)
                pairs.append((lookup, target))
    return pairs


def render_strings(entries: list[dict], language_field: str) -> str:
    grouped: dict[str, list[dict]] = defaultdict(list)
    for entry in entries:
        if target_for(entry, language_field) is not None:
            grouped[entry["screen"]].append(entry)

    lines = [
        "/* Generated from Language/screens. Edit the JSON catalog, not this file. */"
    ]
    seen: set[str] = set()
    for screen in sorted(grouped):
        lines.extend(["", f"/* Screen: {screen} */"])
        for entry in grouped[screen]:
            target = target_for(entry, language_field)
            assert target is not None
            lookups = [entry["variable"]]
            if entry.get("key"):
                lookups.append(entry["key"])
            if entry.get("emitSource", True):
                lookups.append(entry["source"])
            for lookup in lookups:
                if lookup in seen:
                    continue
                seen.add(lookup)
                lines.append(f'"{_escape(lookup)}" = "{_escape(target)}";')
    return "\n".join(lines) + "\n"


def runtime_payload(entries: list[dict]) -> dict:
    canonical = json.dumps(
        entries,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    signature = hashlib.sha256(canonical).hexdigest()[:24]
    return {
        "schemaVersion": SCHEMA_VERSION,
        "signature": signature,
        "languageFields": list(LANGUAGE_FIELDS),
        "entries": entries,
    }


def render_runtime_catalog(entries: list[dict]) -> str:
    return (
        json.dumps(
            runtime_payload(entries),
            ensure_ascii=False,
            indent=2,
            sort_keys=False,
        )
        + "\n"
    )


def expected_outputs(root: Path) -> dict[Path, str]:
    entries = load_catalog(root)
    outputs: dict[Path, str] = {}
    for field, lproj in LANG_FIELD_TO_LPROJ.items():
        outputs[
            resources_dir(root) / f"{lproj}.lproj" / "Localizable.strings"
        ] = render_strings(entries, field)
    outputs[
        resources_dir(root) / "LanguageCatalog.json"
    ] = render_runtime_catalog(entries)
    return outputs


def cmd_write(root: Path) -> int:
    for path, content in expected_outputs(root).items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        print(f"wrote {path.relative_to(root)}")
    return 0


def cmd_check(root: Path) -> int:
    problems = 0
    for path, expected in expected_outputs(root).items():
        actual = path.read_text(encoding="utf-8") if path.exists() else None
        if actual != expected:
            problems += 1
            print(f"stale or missing: {path.relative_to(root)}")
    source_root = root / "ios" / "Taption" / "Core"
    seed_script = root / "ios" / "Scripts" / "seed_language_catalog.py"
    if source_root.exists() and seed_script.exists():
        audit = subprocess.run(
            [
                sys.executable,
                str(seed_script),
                "--root",
                str(root),
                "--check",
            ],
            check=False,
            capture_output=True,
            text=True,
        )
        if audit.stdout.strip():
            print(audit.stdout.strip())
        if audit.stderr.strip():
            print(audit.stderr.strip(), file=sys.stderr)
        if audit.returncode != 0:
            problems += 1
    if problems:
        print(f"{problems} generated localization resource(s) are stale; run `write`.")
        return 1
    print("check: Language catalog and generated app resources match")
    return 0


def cmd_report(root: Path) -> int:
    entries = load_catalog(root)
    print(f"catalog entries: {len(entries)}")
    for field in LANGUAGE_FIELDS:
        available = sum(target_for(entry, field) is not None for entry in entries)
        missing = len(entries) - available
        behavior = "English base" if field == "eng" else "on-device auto translation"
        print(
            f"[{field}] {available}/{len(entries)} authored; "
            f"{missing} N/A -> {behavior}"
        )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build editable Language JSON into Taption resources"
    )
    parser.add_argument("command", choices=["write", "check", "report"])
    parser.add_argument("--root", type=Path, default=None, help="repo root override")
    args = parser.parse_args(argv)
    root = args.root.resolve() if args.root else repo_root()
    try:
        if args.command == "write":
            return cmd_write(root)
        if args.command == "check":
            return cmd_check(root)
        return cmd_report(root)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"localization error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
