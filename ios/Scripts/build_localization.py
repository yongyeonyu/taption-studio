#!/usr/bin/env python3
"""Compile per-language UI-string authoring JSON into runtime .strings files.

Authoring source of truth lives under ``ios/Taption/language/<lang3>/<namespace>.json``
where ``<lang3>`` is a 3-letter language code (kor, jpn, eng, ...). Each file:

    {
      "schemaVersion": 1,
      "languageID": "ko",            # optional; derived from folder when absent
      "namespace": "main.menu",
      "entries": [
        { "key": "menu.file", "source": "File", "target": "파일" },
        ...
      ]
    }

An entry contributes up to two runtime lines to ``Resources/<lproj>.lproj/Localizable.strings``:
  * ``"<key>" = "<target>";``     — for views that localize by stable namespaced key
  * ``"<source>" = "<target>";``  — for views that localize by the English source string

The generator is **overlay/merge**: it starts from the existing shipped ``.strings``
(so nothing already translated is ever dropped) and lets JSON entries add/override.
This makes migration incremental — move one namespace at a time into JSON, regenerate,
and the diff is exactly that namespace. Legacy ``.strings`` lines not yet migrated are
preserved verbatim.

Auto-fill policy (owner spec): a language is only responsible for entries whose source
strings appear in the English master set. ``report`` lists, per language, which master
sources still lack a target ("없는 언어만 자동" — you fill only the gaps).

Usage:
    build_localization.py check           # non-zero exit if a JSON entry is missing/stale in .strings
    build_localization.py write           # regenerate every <lang>.lproj/Localizable.strings
    build_localization.py write --lang kor
    build_localization.py report          # coverage gaps per language
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# 3-letter authoring folder -> Apple .lproj identifier.
LANG_FOLDER_TO_LPROJ = {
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

# A key that looks like a namespaced identifier (lowercase, dotted, no spaces) rather
# than an English source string. Used only to decide the default emit shape.
NAMESPACED_KEY = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z0-9_]+)+$")

# "<key>" = "<value>"; with optional trailing comment, tolerant of escaped quotes.
STRINGS_LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;')


def repo_root() -> Path:
    # ios/Scripts/build_localization.py -> repo root
    return Path(__file__).resolve().parents[2]


def language_dir(root: Path) -> Path:
    return root / "ios" / "Taption" / "language"


def resources_dir(root: Path) -> Path:
    return root / "ios" / "Taption" / "Resources"


_UNESCAPE_MAP = {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}


def _unescape(s: str) -> str:
    # Targeted unescape that never re-decodes bytes, so multibyte UTF-8 is preserved.
    if "\\" not in s:
        return s
    out: list[str] = []
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            nxt = s[i + 1]
            out.append(_UNESCAPE_MAP.get(nxt, nxt))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def parse_strings(path: Path) -> "list[tuple[str, str]]":
    """Return ordered (key, value) pairs; later duplicates win but keep first position."""
    pairs: list[tuple[str, str]] = []
    if not path.exists():
        return pairs
    for line in path.read_text(encoding="utf-8").splitlines():
        m = STRINGS_LINE.match(line)
        if m:
            pairs.append((_unescape(m.group(1)), _unescape(m.group(2))))
    return pairs


def load_language_entries(root: Path, lang_folder: str) -> "list[dict]":
    """All entries authored for a language, across its namespace files (sorted by name)."""
    folder = language_dir(root) / lang_folder
    entries: list[dict] = []
    if not folder.exists():
        return entries
    for jf in sorted(folder.glob("*.json")):
        payload = json.loads(jf.read_text(encoding="utf-8"))
        for e in payload.get("entries", []):
            entries.append(e)
    return entries


def emit_lines_for_entry(entry: dict) -> "list[tuple[str, str]]":
    """(lookup_key, target) lines this entry contributes to the .strings file.

    An entry with ``"emitSource": false`` contributes only the ``key`` line: the
    English source is shared with another control, so it must NOT be written as a
    source-keyed translation (that would clobber the other control). Views localize
    such entries by key via ``text(key:source:)``, which falls back to the Swift
    ``source:`` argument for English — no source line needed in .strings.
    """
    target = entry.get("target")
    if target is None:
        return []
    lines: list[tuple[str, str]] = []
    key = entry.get("key")
    source = entry.get("source")
    if not key and not source:
        raise ValueError(f"entry needs key or source: {entry}")
    if key:
        lines.append((key, target))
    if source and source != key and entry.get("emitSource", True):
        lines.append((source, target))
    return lines


def merged_pairs(root: Path, lang_folder: str) -> "list[tuple[str, str]]":
    """Existing .strings (base) overlaid with JSON authoring entries."""
    lproj = LANG_FOLDER_TO_LPROJ[lang_folder]
    base = parse_strings(resources_dir(root) / f"{lproj}.lproj" / "Localizable.strings")
    overlay: dict[str, str] = {}
    for e in load_language_entries(root, lang_folder):
        for k, v in emit_lines_for_entry(e):
            overlay[k] = v
    out: list[tuple[str, str]] = []
    seen: set[str] = set()
    for k, v in base:
        out.append((k, overlay.get(k, v)))
        seen.add(k)
    for k, v in overlay.items():
        if k not in seen:
            out.append((k, v))
            seen.add(k)
    return out


def render_strings(pairs: "list[tuple[str, str]]") -> str:
    lines = [f'"{_escape(k)}" = "{_escape(v)}";' for k, v in pairs]
    return "\n".join(lines) + "\n"


def authored_languages(root: Path) -> "list[str]":
    base = language_dir(root)
    if not base.exists():
        return []
    return sorted(
        d.name for d in base.iterdir()
        if d.is_dir() and d.name in LANG_FOLDER_TO_LPROJ and any(d.glob("*.json"))
    )


def overlay_for(root: Path, lang_folder: str) -> "dict[str, str]":
    overlay: dict[str, str] = {}
    for e in load_language_entries(root, lang_folder):
        for k, v in emit_lines_for_entry(e):
            overlay[k] = v
    return overlay


def rewrite_preserving(existing: str, overlay: "dict[str, str]") -> str:
    """Update overridden values in place, preserve comments/blank lines/order, append new keys."""
    out: list[str] = []
    seen: set[str] = set()
    for line in existing.splitlines():
        m = STRINGS_LINE.match(line)
        if m:
            key = _unescape(m.group(1))
            if key in overlay:
                out.append(f'"{_escape(key)}" = "{_escape(overlay[key])}";')
                seen.add(key)
                continue
        out.append(line)  # comment, blank, or non-overridden entry preserved verbatim
    new_keys = [k for k in overlay if k not in seen]
    if new_keys:
        if out and out[-1].strip():
            out.append("")
        for k in new_keys:
            out.append(f'"{_escape(k)}" = "{_escape(overlay[k])}";')
    return "\n".join(out) + "\n"


def cmd_write(root: Path, only: "str | None") -> int:
    langs = [only] if only else authored_languages(root)
    for lang in langs:
        if lang not in LANG_FOLDER_TO_LPROJ:
            print(f"unknown language folder: {lang}", file=sys.stderr)
            return 2
        lproj = LANG_FOLDER_TO_LPROJ[lang]
        out_path = resources_dir(root) / f"{lproj}.lproj" / "Localizable.strings"
        out_path.parent.mkdir(parents=True, exist_ok=True)
        existing = out_path.read_text(encoding="utf-8") if out_path.exists() else ""
        out_path.write_text(rewrite_preserving(existing, overlay_for(root, lang)), encoding="utf-8")
        print(f"wrote {out_path.relative_to(root)}")
    return 0


def cmd_check(root: Path) -> int:
    """Fail if any JSON-authored line is absent or stale in the shipped .strings."""
    problems = 0
    for lang in authored_languages(root):
        lproj = LANG_FOLDER_TO_LPROJ[lang]
        shipped = dict(parse_strings(resources_dir(root) / f"{lproj}.lproj" / "Localizable.strings"))
        for e in load_language_entries(root, lang):
            for k, v in emit_lines_for_entry(e):
                if shipped.get(k) != v:
                    problems += 1
                    print(f"[{lang}] '{k}' -> shipped={shipped.get(k)!r} json={v!r}")
    if problems:
        print(f"{problems} JSON entr{'y' if problems == 1 else 'ies'} not reflected in .strings; run `write`.")
        return 1
    print("check: all JSON authoring entries present in shipped .strings")
    return 0


def cmd_report(root: Path) -> int:
    """Per-language coverage: master English sources with no target yet."""
    master: set[str] = set()
    for e in load_language_entries(root, "eng"):
        if e.get("source"):
            master.add(e["source"])
    # Fall back to union of all languages' sources when no eng master authored yet.
    if not master:
        for lang in authored_languages(root):
            for e in load_language_entries(root, lang):
                if e.get("source"):
                    master.add(e["source"])
    for lang in authored_languages(root):
        if lang == "eng":
            continue
        translated = {e["source"] for e in load_language_entries(root, lang) if e.get("source") and e.get("target")}
        missing = sorted(master - translated)
        print(f"[{lang}] {len(translated)}/{len(master)} translated; {len(missing)} missing")
        for s in missing[:40]:
            print(f"    - {s}")
        if len(missing) > 40:
            print(f"    … +{len(missing) - 40} more")
    return 0


def main(argv: "list[str] | None" = None) -> int:
    p = argparse.ArgumentParser(description="Compile UI localization JSON -> .strings")
    p.add_argument("command", choices=["write", "check", "report"])
    p.add_argument("--lang", help="restrict `write` to one 3-letter folder (e.g. kor)")
    p.add_argument("--root", type=Path, default=None, help="repo root override (tests)")
    args = p.parse_args(argv)
    root = args.root.resolve() if args.root else repo_root()
    if args.command == "write":
        return cmd_write(root, args.lang)
    if args.command == "check":
        return cmd_check(root)
    return cmd_report(root)


if __name__ == "__main__":
    raise SystemExit(main())
