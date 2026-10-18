#!/usr/bin/env python3
"""Help guide ship gate for release closeout (HLP015G503).

Reads the repository, not a build: ``Resources/HelpGuide/help_guide_manifest.json``,
the ``HelpGuide`` image sets in ``Assets.xcassets`` and the localization sources in
``Language/screens``. It applies the same rules as ``HelpGuideShipGate.swift`` (the
in-app gate for the public channel):

* ``captureStatus`` is ``captured`` or ``deviceOnly`` (never ``placeholder``); ``deviceOnly``
  steps still need every rule below, i.e. real device screenshots, callouts and metrics;
* a before and an after image that exist as image sets with a real file;
* at least one callout, each label authored in Korean and English;
* every ``metricsToCapture`` entry recorded in both ``before`` and ``after``;
* shortcut ids and gesture spec ids that resolve in the Swift catalogs;
* a ``startStateID`` that exists in ``HelpStartStateCatalog.swift``.

Exit status is 0 only when no violation is found. ``--allow-placeholder`` lists
violations but exits 0 (progress report during capture).
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
MANIFEST = ROOT / "Taption/Resources/HelpGuide/help_guide_manifest.json"
ASSETS = ROOT / "Taption/Assets.xcassets"
LANGUAGE_SCREENS = REPO / "Language/screens"
SHORTCUT_CATALOG = ROOT / "Taption/UX/Release/KeyboardShortcutCatalog.swift"
GESTURE_SOURCES = [
    ROOT / "Taption/Core/Common/Help/HelpGestureSpecCatalog.swift",
    ROOT / "Taption/Core/Common/Help/HelpContent.swift",
]
START_STATE_CATALOG = ROOT / "Taption/Core/Common/Help/HelpStartStateCatalog.swift"
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".heic", ".pdf", ".webp"}


def load_copy(screens: Path = LANGUAGE_SCREENS) -> dict[str, dict[str, str]]:
    """key -> {"eng": text, "kor": text} over every screen file."""
    copy: dict[str, dict[str, str]] = {}
    for path in sorted(screens.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        for entry in data.get("entries", []):
            key = entry.get("key") or entry.get("variable")
            if key:
                copy[key] = {"eng": entry.get("eng", ""), "kor": entry.get("kor", "")}
    return copy


def shortcut_ids(source: Path = SHORTCUT_CATALOG) -> set[str]:
    text = source.read_text(encoding="utf-8")
    return set(re.findall(r'shortcutID: "([a-z_]+)"', text)) | set(re.findall(r'\bid: "([a-z_]+)"', text))


def gesture_ids(sources: list[Path] = GESTURE_SOURCES) -> set[str]:
    found: set[str] = set()
    for source in sources:
        found |= set(re.findall(r'"(help-touch-widget-slide-\d+)"', source.read_text(encoding="utf-8")))
    return found


def start_state_ids(source: Path = START_STATE_CATALOG) -> set[str]:
    text = source.read_text(encoding="utf-8")
    numbers = re.findall(r"^\s*recipe\((\d+),", text, flags=re.MULTILINE)
    return {f"start-ch{number}" for number in numbers}


def image_exists(name: str, assets: Path = ASSETS) -> bool:
    for imageset in assets.rglob(f"{name}.imageset"):
        if any(f.suffix.lower() in IMAGE_SUFFIXES and f.stat().st_size > 0 for f in imageset.iterdir()):
            return True
    return False


def usable(text: str | None, key: str) -> bool:
    return bool(text and text.strip() and text != key)


def violations(
    manifest: dict,
    *,
    copy: dict[str, dict[str, str]],
    shortcuts: set[str],
    gestures: set[str],
    start_states: set[str],
    has_image=image_exists,
    public_only: bool = False,
) -> list[tuple[str, str, str]]:
    found: list[tuple[str, str, str]] = []
    for step in manifest.get("steps", []):
        if public_only and step.get("availability") == "beta":
            continue
        sid = step["id"]

        def add(rule: str, detail: str = "") -> None:
            found.append((sid, rule, detail))

        if step.get("captureStatus") not in ("captured", "deviceOnly"):
            add("placeholderStatus", str(step.get("captureStatus")))
        start = step.get("startStateID")
        if not start or start not in start_states:
            add("missingStartState", str(start))
        for side in ("before", "after"):
            image = step.get(f"{side}Image")
            if not image:
                add("missingBeforeImage" if side == "before" else "missingAfterImage")
            elif not has_image(image):
                add("missingImageAsset", f"{side}: {image}")
        callouts = step.get("callouts") or []
        if not callouts:
            add("missingCallouts")
        for callout in callouts:
            key = callout.get("labelKey", "")
            for language in ("kor", "eng"):
                if not usable(copy.get(key, {}).get(language), key):
                    add("missingCalloutLabel", f"{key} [{language}]")
        metrics = step.get("metrics") or {}
        for metric in step.get("metricsToCapture") or []:
            for side in ("before", "after"):
                if metric not in (metrics.get(side) or {}):
                    add("missingMetric", f"{side}.{metric}")
        for spec in step.get("changeChipSpecs") or []:
            key = spec.get("labelKey") or f"help.guidebook.metric.{spec['metric']}"
            for language in ("kor", "eng"):
                if not usable(copy.get(key, {}).get(language), key):
                    add("missingChipLabel", f"{key} [{language}]")
        for shortcut in step.get("shortcutIDs") or []:
            if shortcut not in shortcuts:
                add("unresolvedShortcut", shortcut)
        gesture = step.get("gestureSpecID")
        if gesture and gesture not in gestures:
            add("unresolvedGesture", gesture)
    return found


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--allow-placeholder", action="store_true",
                        help="report violations but exit 0 (capture progress)")
    parser.add_argument("--public-only", action="store_true", help="skip beta steps (sales build)")
    parser.add_argument("--summary", action="store_true", help="print counts per rule instead of every violation")
    args = parser.parse_args(argv)

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    found = violations(
        manifest,
        copy=load_copy(),
        shortcuts=shortcut_ids(),
        gestures=gesture_ids(),
        start_states=start_state_ids(),
        public_only=args.public_only,
    )
    steps = [s for s in manifest["steps"] if not (args.public_only and s.get("availability") == "beta")]
    bad = {sid for sid, _, _ in found}
    print(f"help guide ship gate: {len(steps) - len(bad)}/{len(steps)} steps ship-ready, "
          f"{len(found)} violation(s)")
    if args.summary:
        counts: dict[str, int] = {}
        for _, rule, _ in found:
            counts[rule] = counts.get(rule, 0) + 1
        for rule, count in sorted(counts.items()):
            print(f"  {rule}: {count}")
    else:
        for sid, rule, detail in found:
            print(f"  {sid}: {rule}{' ' + detail if detail else ''}")
    if found and not args.allow_placeholder:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
