#!/usr/bin/env python3
"""Turns Help capture output into app assets and manifest values (HLP015G503).

Input: a capture directory written by ``HelpGuideCaptureUITests`` (one folder per
step with ``before.png``, ``after.png`` and ``capture.json``). For every step whose
capture succeeded this script

* rotates (``--rotate``), crops the status-bar strip, scales to ``--width`` and
  compresses to JPEG with ``sips`` (macOS), then writes
  ``Taption/Assets.xcassets/HelpGuide/<name>.imageset``;
* writes ``beforeImage`` / ``afterImage``, ``callouts`` (normalized centers of the
  real controls' accessibility frames), ``metrics`` (the app-reported values of
  ``metricsToCapture``) and ``changeChipSpecs`` (every captured metric that
  changed) into ``help_guide_manifest.json``;
* sets ``captureStatus`` to ``captured`` ONLY when the capture succeeded, every
  ``metricsToCapture`` value was reported and at least one callout was found.

Anything else keeps ``placeholder`` and is listed in ``summary.json`` with the
reason; nothing is invented. Callout label copy is authored separately in
``Language/screens/help_guide_captions.json`` (the ship gate checks it).
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "Taption/Resources/HelpGuide/help_guide_manifest.json"
ASSETS = ROOT / "Taption/Assets.xcassets/HelpGuide"
FLAG_METRICS = {
    "popupOpen", "isPlaying", "keyboardVisible", "loopActive", "modelInstalled",
    "noiseFilterOn", "styleBorderOn", "styleShadowOn", "styleBackgroundOn", "projectSaved",
}


def image_name(step_id: str, side: str) -> str:
    return f"help-{step_id}-{side}"


def png_size(path: Path) -> tuple[int, int]:
    out = subprocess.run(
        ["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(path)],
        capture_output=True, text=True, check=True,
    ).stdout
    values = {line.split(":")[0].strip(): int(line.split(":")[1]) for line in out.splitlines() if ":" in line}
    return values["pixelWidth"], values["pixelHeight"]


def process_image(source: Path, destination: Path, *, rotate: int, crop_top_px: int, width: int, quality: int) -> None:
    """rotate -> crop top strip -> scale -> JPEG."""
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp) / "work.png"
        shutil.copy(source, work)
        if rotate:
            subprocess.run(["sips", "-r", str(rotate), str(work)], capture_output=True, check=True)
        w, h = png_size(work)
        if crop_top_px:
            subprocess.run(
                ["sips", "-c", str(h - crop_top_px), str(w), "--cropOffset", str(crop_top_px), "0", str(work)],
                capture_output=True, check=True,
            )
        destination.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["sips", "-s", "format", "jpeg", "-s", "formatOptions", str(quality),
             "--resampleWidth", str(width), str(work), "--out", str(destination)],
            capture_output=True, check=True,
        )


def write_imageset(name: str, jpeg: Path, assets: Path = ASSETS) -> None:
    folder = assets / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.iterdir():
        old.unlink()
    shutil.copy(jpeg, folder / f"{name}.jpg")
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"{name}.jpg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")


def _center(frame: dict, window: dict, crop: float):
    """Normalized center of the visible part of `frame`, or None when not visible."""
    width, height = window["width"], window["height"]
    x0, y0 = max(frame["x"], 0), max(frame["y"], crop)
    x1, y1 = min(frame["x"] + frame["w"], width), min(frame["y"] + frame["h"], height)
    if x1 - x0 < 2 or y1 - y0 < 2:
        return None  # not visible: never placed by guess
    return ((x0 + x1) / 2) / width, (((y0 + y1) / 2) - crop) / (height - crop)


def normalized_callouts(capture: dict) -> list[dict]:
    """One entry per callout: position from the image it is visible in, `side`
    set when it is visible in only one of the two."""
    window, crop = capture["window"], capture.get("cropTop", 0)
    callouts = []
    for item in capture.get("callouts", []):
        before = _center(item["before"], window, crop) if item.get("before") else None
        after = _center(item["after"], window, crop) if item.get("after") else None
        if before is None and after is None:
            continue
        side = None
        if before is None:
            side = "after"
        elif after is None:
            side = "before"
        x, y = before or after
        callouts.append({"x": round(x, 4), "y": round(y, 4), "source": item["source"], "side": side})
    return callouts


def metric_values(raw: dict, names: list[str]) -> dict:
    values = {}
    for name in names:
        if name in raw and isinstance(raw[name], (int, str)) and not isinstance(raw[name], bool):
            values[name] = raw[name]
    return values


def apply_step(step: dict, capture: dict, *, built_images: bool) -> tuple[bool, str]:
    """Updates `step` from `capture`. Returns (captured, reason). A capture that did
    not succeed never touches the step."""
    if capture.get("status") != "captured":
        return False, f"{capture.get('status')}: {capture.get('reason', '')}"
    needed = step.get("metricsToCapture", [])
    before = metric_values(capture.get("before", {}), needed)
    after = metric_values(capture.get("after", {}), needed)
    callouts = normalized_callouts(capture)
    missing = [m for m in needed if m not in before or m not in after]
    step["metrics"] = {"before": before, "after": after}
    # A capture with no visible callout target is not accepted below; keep the
    # authored placeholder callouts instead of wiping them (guide-06-05 lost
    # its two callouts this way while staying "placeholder").
    if callouts:
        step["callouts"] = [
            {"number": i + 1, "x": c["x"], "y": c["y"],
             "labelKey": f"help.guidebook.callout.{step['id']}.{i + 1}",
             **({"side": c["side"]} if c["side"] else {})}
            for i, c in enumerate(callouts)
        ]
    if not step.get("changeChipSpecs") or step.get("_generatedChips"):
        specs = []
        for name in needed:
            if name in before and name in after and before[name] != after[name]:
                spec = {"metric": name}
                if name in FLAG_METRICS:
                    spec["format"] = "flag"
                specs.append(spec)
        step["changeChipSpecs"] = specs
    step.pop("_generatedChips", None)
    if capture.get("status") != "captured":
        return False, f"{capture.get('status')}: {capture.get('reason', '')}"
    if not built_images:
        return False, "images not built"
    if missing:
        return False, "metrics not reported: " + ", ".join(missing)
    if not callouts:
        return False, "no visible callout target"
    step["beforeImage"] = image_name(step["id"], "before")
    step["afterImage"] = image_name(step["id"], "after")
    step["captureStatus"] = "captured"
    return True, ""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("capture_dir", type=Path)
    parser.add_argument("--rotate", type=int, default=0, help="degrees clockwise to make images upright")
    parser.add_argument("--scale", type=int, default=2, help="pixels per point of the capture")
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--quality", type=int, default=70)
    parser.add_argument("--steps", help="comma list of step ids (default: every folder)")
    args = parser.parse_args(argv)

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    steps = {s["id"]: s for s in manifest["steps"]}
    wanted = args.steps.split(",") if args.steps else sorted(p.name for p in args.capture_dir.iterdir() if p.is_dir())
    summary: dict[str, dict] = {}
    sources_file = args.capture_dir / "callout-sources.json"
    sources: dict[str, list[str]] = json.loads(sources_file.read_text()) if sources_file.exists() else {}
    for step_id in wanted:
        folder = args.capture_dir / step_id
        capture_file = folder / "capture.json"
        if step_id not in steps or not capture_file.exists():
            summary[step_id] = {"captured": False, "reason": "no capture"}
            continue
        capture = json.loads(capture_file.read_text())
        built = False
        if capture.get("status") == "captured":
            for side in ("before", "after"):
                process_image(
                    folder / f"{side}.png", folder / f"{side}.jpg",
                    rotate=args.rotate, crop_top_px=int(capture.get("cropTop", 0) * args.scale),
                    width=args.width, quality=args.quality,
                )
                write_imageset(image_name(step_id, side), folder / f"{side}.jpg")
            built = True
        sources[step_id] = [c["source"] for c in normalized_callouts(capture)]
        ok, reason = apply_step(steps[step_id], capture, built_images=built)
        summary[step_id] = {"captured": ok, "reason": reason, "status": capture.get("status")}
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    sources_file.write_text(json.dumps(sources, indent=2, ensure_ascii=False) + "\n")
    (args.capture_dir / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    done = sum(1 for v in summary.values() if v["captured"])
    print(f"{done}/{len(summary)} steps marked captured")
    for step_id, value in summary.items():
        if not value["captured"]:
            print(f"  {step_id}: {value['reason']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
