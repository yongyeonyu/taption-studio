#!/usr/bin/env python3
"""Export and summarize the Taption process from an Instruments SwiftUI trace."""

from __future__ import annotations

import argparse
import json
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path


SCHEMAS = ("time-profile", "SwiftUIFilteredUpdates", "potential-hangs", "hitches")


def export_table(trace: Path, schema: str, destination: Path) -> None:
    xpath = f'/trace-toc/run[@number="1"]/data/table[@schema="{schema}"]'
    subprocess.run(
        [
            "xcrun",
            "xctrace",
            "export",
            "--input",
            str(trace),
            "--xpath",
            xpath,
            "--output",
            str(destination),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )


def export_toc(trace: Path, destination: Path) -> None:
    subprocess.run(
        ["xcrun", "xctrace", "export", "--input", str(trace), "--toc", "--output", str(destination)],
        check=True,
        stdout=subprocess.DEVNULL,
    )


def indexed_elements(root: ET.Element) -> dict[str, ET.Element]:
    return {
        element.attrib["id"]: element
        for element in root.iter()
        if "id" in element.attrib
    }


def resolved(element: ET.Element | None, index: dict[str, ET.Element]) -> ET.Element | None:
    if element is None:
        return None
    reference = element.attrib.get("ref")
    return index.get(reference, element) if reference else element


def fmt(element: ET.Element | None, index: dict[str, ET.Element]) -> str:
    value = resolved(element, index)
    return value.attrib.get("fmt", "") if value is not None else ""


def integer_value(element: ET.Element | None, index: dict[str, ET.Element]) -> int:
    value = resolved(element, index)
    if value is None:
        return 0
    try:
        return int(value.text or "0")
    except ValueError:
        return 0


def process_matches(row: ET.Element, index: dict[str, ET.Element], app_name: str) -> bool:
    return fmt(row.find("process"), index).lower().startswith(f"{app_name.lower()} (")


def stack_names(row: ET.Element, index: dict[str, ET.Element]) -> tuple[set[str], set[str]]:
    frame_names: set[str] = set()
    binary_names: set[str] = set()
    tagged = resolved(row.find("tagged-backtrace"), index)
    if tagged is None:
        return frame_names, binary_names
    backtrace = resolved(tagged.find("backtrace"), index)
    if backtrace is None:
        return frame_names, binary_names
    for frame_element in backtrace.findall("frame"):
        frame = resolved(frame_element, index)
        if frame is None:
            continue
        name = frame.attrib.get("name", "")
        if name:
            frame_names.add(name)
        binary = resolved(frame.find("binary"), index)
        if binary is not None:
            binary_name = binary.attrib.get("name", "")
            if binary_name:
                binary_names.add(binary_name)
    return frame_names, binary_names


def stack_category(frame_names: set[str], binary_names: set[str]) -> str:
    joined = " ".join(frame_names | binary_names).lower()
    if any(token in joined for token in ("avfoundation", "videotoolbox", "mediatoolbox", "videocodec", "avplayer")):
        return "media_decode"
    if any(token in joined for token in ("coretext", "textkit", "textlayout", "glyph", "uifoundation")):
        return "text_measurement"
    if any(token in joined for token in ("swiftui", "attributegraph")):
        return "swiftui_layout"
    if any(token in joined for token in ("libsystem_malloc", "malloc")):
        return "allocation"
    return "other"


def summarize_time_profile(path: Path, app_name: str, trace_duration_seconds: float) -> dict[str, object]:
    root = ET.parse(path).getroot()
    index = indexed_elements(root)
    sample_count = 0
    main_thread_sample_count = 0
    weight_ns = 0
    main_thread_weight_ns = 0
    core_counts: Counter[str] = Counter()
    categories: Counter[str] = Counter()
    for row in root.iter("row"):
        if not process_matches(row, index, app_name):
            continue
        sample_count += 1
        row_weight = integer_value(row.find("weight"), index)
        weight_ns += row_weight
        thread_name = fmt(row.find("thread"), index)
        if thread_name.startswith("Main Thread"):
            main_thread_sample_count += 1
            main_thread_weight_ns += row_weight
        core_name = fmt(row.find("core"), index)
        if "P Core" in core_name:
            core_counts["performance"] += 1
        elif "E Core" in core_name:
            core_counts["efficiency"] += 1
        else:
            core_counts["unknown"] += 1
        categories[stack_category(*stack_names(row, index))] += 1
    denominator_ns = max(trace_duration_seconds, 0.000001) * 1_000_000_000
    return {
        "sample_count": sample_count,
        "main_thread_sample_count": main_thread_sample_count,
        "sampled_cpu_percent": round(weight_ns / denominator_ns * 100, 3),
        "sampled_main_thread_cpu_percent": round(main_thread_weight_ns / denominator_ns * 100, 3),
        "core_samples": dict(core_counts),
        "stack_category_samples": dict(categories),
        "dominant_stack_category": categories.most_common(1)[0][0] if categories else "missing",
    }


def summarize_event_table(path: Path, app_name: str) -> dict[str, object]:
    root = ET.parse(path).getroot()
    index = indexed_elements(root)
    durations_ns: list[int] = []
    count = 0
    for row in root.iter("row"):
        process_element = row.find("process")
        if process_element is not None and not process_matches(row, index, app_name):
            continue
        count += 1
        duration = integer_value(row.find("duration"), index)
        if duration > 0:
            durations_ns.append(duration)
    return {
        "count": count,
        "duration_total_ms": round(sum(durations_ns) / 1_000_000, 3),
        "duration_max_ms": round(max(durations_ns, default=0) / 1_000_000, 3),
    }


def trace_info(toc_path: Path) -> dict[str, object]:
    root = ET.parse(toc_path).getroot()
    run = root.find("run")
    if run is None:
        raise ValueError("trace has no run")
    device = run.find("./info/target/device")
    summary = run.find("./info/summary")
    duration_text = summary.findtext("duration", "0") if summary is not None else "0"
    return {
        "device_model": device.attrib.get("model", "") if device is not None else "",
        "device_name": device.attrib.get("name", "") if device is not None else "",
        "device_os": device.attrib.get("os-version", "") if device is not None else "",
        "device_udid": device.attrib.get("uuid", "") if device is not None else "",
        "duration_seconds": float(duration_text),
        "template": summary.findtext("template-name", "") if summary is not None else "",
        "end_reason": summary.findtext("end-reason", "") if summary is not None else "",
    }


def analyze(trace: Path, app_name: str) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix="taption-instruments-") as directory:
        root = Path(directory)
        toc = root / "toc.xml"
        export_toc(trace, toc)
        info = trace_info(toc)
        exports: dict[str, Path] = {}
        for schema in SCHEMAS:
            exports[schema] = root / f"{schema}.xml"
            export_table(trace, schema, exports[schema])
        profile = summarize_time_profile(exports["time-profile"], app_name, float(info["duration_seconds"]))
        return {
            "trace": str(trace.resolve()),
            "app_name": app_name,
            "info": info,
            "time_profile": profile,
            "swiftui_updates": summarize_event_table(exports["SwiftUIFilteredUpdates"], app_name),
            "potential_hangs": summarize_event_table(exports["potential-hangs"], app_name),
            "hitches": summarize_event_table(exports["hitches"], app_name),
            "status": "ok" if int(profile["sample_count"]) > 0 else "missing_app_samples",
        }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("trace", type=Path)
    parser.add_argument("--app-name", default="Taption")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = analyze(args.trace, args.app_name)
    payload = json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(payload + "\n", encoding="utf-8")
    print(payload)
    return 0 if result["status"] == "ok" else 2


if __name__ == "__main__":
    raise SystemExit(main())
