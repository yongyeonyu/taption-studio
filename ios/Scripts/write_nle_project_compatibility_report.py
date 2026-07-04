#!/usr/bin/env python3
"""Write the first local NLE project compatibility report.

The report intentionally covers local, deterministic gates only:
- Taption native package v0 fixture round-trip
- FCPXML structure/media/caption parse-back compatibility

Connected-device multiclip interaction and real Final Cut Pro import proof stay
separate gates.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import xml.etree.ElementTree as ET
from typing import Any


DEFAULT_OUTPUT = Path("docs/validation_evidence/nle_project_compatibility_report_20260704.json")


def canonical_json(value: Any) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


def taption_package_fixture() -> dict[str, Any]:
    return {
        "manifest": {
            "schema_version": "TaptionProjectPackage.v0",
            "project_id": "nle-compatibility-fixture",
            "created_app_version": "01.00.56",
            "last_saved_app_version": "01.00.56",
            "timeline_timebase": "30fps",
            "duration_frames": 600,
            "primary_language": "en",
            "media_reference_policy": "external_reference",
            "compatibility_targets": [
                {
                    "format": "fcpxml",
                    "report_path": "compatibility/fcpxml.json",
                }
            ],
        },
        "media": {
            "sources": [
                {
                    "source_id": "source_a",
                    "filename": "clip-a.mov",
                    "display_name": "Clip A",
                    "duration_frames": 300,
                    "natural_size": {"width": 1920, "height": 1080},
                    "frame_rate": 30,
                    "codec": "h264",
                    "container": "mov",
                    "hash_status": "fixture_partial_hash",
                    "bookmark_status": "external_reference",
                    "missing_media_recovery_status": "available",
                },
                {
                    "source_id": "source_b",
                    "filename": "clip-b.mov",
                    "display_name": "Clip B",
                    "duration_frames": 300,
                    "natural_size": {"width": 1920, "height": 1080},
                    "frame_rate": 30,
                    "codec": "h264",
                    "container": "mov",
                    "hash_status": "fixture_partial_hash",
                    "bookmark_status": "external_reference",
                    "missing_media_recovery_status": "available",
                },
            ],
        },
        "timeline": {
            "tracks": [{"track_id": "video_track_0", "type": "video", "order": 0}],
            "clips": [
                {
                    "clip_id": "clip_a",
                    "source_id": "source_a",
                    "source_in_frame": 0,
                    "source_out_frame": 300,
                    "timeline_start_frame": 0,
                    "timeline_end_frame": 300,
                    "playback_rate": 1.0,
                },
                {
                    "clip_id": "clip_b",
                    "source_id": "source_b",
                    "source_in_frame": 0,
                    "source_out_frame": 300,
                    "timeline_start_frame": 300,
                    "timeline_end_frame": 600,
                    "playback_rate": 1.0,
                },
            ],
            "cut_boundaries": [
                {"frame": 300, "kind": "clip_seam", "left_clip_id": "clip_a", "right_clip_id": "clip_b"}
            ],
            "selected_clip_id": "clip_b",
            "current_playhead_frame": 330,
        },
        "captions": {
            "segments": [
                {
                    "caption_id": "caption_1",
                    "text": "First caption",
                    "language": "en",
                    "start_frame": 30,
                    "end_frame": 90,
                    "source": "editable",
                    "clip_id": "clip_a",
                },
                {
                    "caption_id": "caption_2",
                    "text": "Second caption",
                    "language": "en",
                    "start_frame": 330,
                    "end_frame": 390,
                    "source": "editable",
                    "clip_id": "clip_b",
                },
            ],
        },
        "artifacts": {
            "waveform_ids": ["waveform_source_a", "waveform_source_b"],
            "vad_ids": ["vad_source_a", "vad_source_b"],
            "stt_ids": ["stt_editable_en"],
        },
        "exports": {
            "settings": {
                "burned_subtitles": True,
                "fcpxml_media_reference_mode": "relative_to_fcpxml",
            }
        },
    }


def write_taption_package(root: Path, fixture: dict[str, Any]) -> dict[str, Path]:
    package_root = root / "TaptionProject"
    paths = {
        "manifest": package_root / "manifest.json",
        "timeline": package_root / "timeline/timeline.json",
        "media": package_root / "media/sources.json",
        "captions": package_root / "captions/captions.json",
        "final_srt": package_root / "captions/final.srt",
        "waveform": package_root / "artifacts/waveform/waveform_source_a.json",
        "vad": package_root / "artifacts/vad/vad_source_a.json",
        "stt": package_root / "artifacts/stt/stt_editable_en.json",
        "exports": package_root / "exports/settings.json",
        "compatibility": package_root / "compatibility/fcpxml.json",
    }
    write_json(paths["manifest"], fixture["manifest"])
    write_json(paths["timeline"], fixture["timeline"])
    write_json(paths["media"], fixture["media"])
    write_json(paths["captions"], fixture["captions"])
    paths["final_srt"].parent.mkdir(parents=True, exist_ok=True)
    paths["final_srt"].write_text(
        "1\n00:00:01,000 --> 00:00:03,000\nFirst caption\n\n"
        "2\n00:00:11,000 --> 00:00:13,000\nSecond caption\n",
        encoding="utf-8",
    )
    write_json(paths["waveform"], {"artifact_id": "waveform_source_a", "source_id": "source_a"})
    write_json(paths["vad"], {"artifact_id": "vad_source_a", "source_id": "source_a"})
    write_json(paths["stt"], {"artifact_id": "stt_editable_en", "language": "en"})
    write_json(paths["exports"], fixture["exports"]["settings"])
    return paths


def read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def time_string(frame: int, fps: int = 30) -> str:
    if frame == 0:
        return "0s"
    return f"{frame}/{fps}s"


def make_fcpxml(fixture: dict[str, Any]) -> str:
    clips = fixture["timeline"]["clips"]
    sources = {item["source_id"]: item for item in fixture["media"]["sources"]}
    captions = fixture["captions"]["segments"]
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<fcpxml version="1.10">',
        "  <resources>",
        '    <format id="r_format" name="FFVideoFormat1080p30" frameDuration="1/30s" width="1920" height="1080"/>',
    ]
    for index, clip in enumerate(clips, start=1):
        source = sources[clip["source_id"]]
        lines.extend([
            f'    <asset id="r_asset_{index}" name="{source["filename"]}" uid="{source["filename"]}" '
            f'start="0s" duration="{time_string(source["duration_frames"])}" '
            'hasVideo="1" hasAudio="1" format="r_format">',
            f'      <media-rep kind="original-media" src="{source["filename"]}"/>',
            "    </asset>",
        ])
    lines.extend([
        "  </resources>",
        "  <library>",
        '    <event name="Taption Compatibility">',
        '      <project name="nle-compatibility-fixture">',
        '        <sequence duration="600/30s" format="r_format">',
        "          <spine>",
    ])
    for index, clip in enumerate(clips, start=1):
        clip_captions = [
            caption
            for caption in captions
            if caption["start_frame"] >= clip["timeline_start_frame"]
            and caption["end_frame"] <= clip["timeline_end_frame"]
        ]
        lines.append(
            f'            <asset-clip ref="r_asset_{index}" name="{clip["clip_id"]}" '
            f'offset="{time_string(clip["timeline_start_frame"])}" '
            f'start="{time_string(clip["source_in_frame"])}" '
            f'duration="{time_string(clip["timeline_end_frame"] - clip["timeline_start_frame"])}">'
        )
        for caption in clip_captions:
            local_offset = caption["start_frame"] - clip["timeline_start_frame"]
            duration = caption["end_frame"] - caption["start_frame"]
            text = caption["text"]
            lines.extend([
                f'              <title lane="1" offset="{time_string(local_offset)}" '
                f'duration="{time_string(duration)}" name="{text}">',
                f"                <text>{text}</text>",
                "              </title>",
            ])
        lines.append("            </asset-clip>")
    lines.extend([
        "          </spine>",
        "        </sequence>",
        "      </project>",
        "    </event>",
        "  </library>",
        "</fcpxml>",
    ])
    return "\n".join(lines) + "\n"


def validate_taption_package(fixture: dict[str, Any], paths: dict[str, Path]) -> dict[str, Any]:
    loaded = {
        "manifest": read_json(paths["manifest"]),
        "timeline": read_json(paths["timeline"]),
        "media": read_json(paths["media"]),
        "captions": read_json(paths["captions"]),
        "exports": read_json(paths["exports"]),
    }
    source_hash = sha256_bytes(canonical_json(fixture))
    loaded_hash = sha256_bytes(canonical_json({**loaded, "artifacts": fixture["artifacts"]}))
    clips = loaded["timeline"]["clips"]
    expected_clips = fixture["timeline"]["clips"]
    captions = loaded["captions"]["segments"]
    expected_captions = fixture["captions"]["segments"]
    loss_report: list[dict[str, str]] = []
    checks = {
        "media_relink_status": "passed" if loaded["manifest"]["media_reference_policy"] == "external_reference" else "failed",
        "clip_order_status": "passed" if [c["clip_id"] for c in clips] == [c["clip_id"] for c in expected_clips] else "failed",
        "clip_boundary_status": "passed" if clips == expected_clips else "failed",
        "timeline_timebase_status": "passed" if loaded["manifest"]["timeline_timebase"] == "30fps" else "failed",
        "caption_text_status": "passed" if [c["text"] for c in captions] == [c["text"] for c in expected_captions] else "failed",
        "caption_timing_status": "passed" if [
            (c["start_frame"], c["end_frame"]) for c in captions
        ] == [(c["start_frame"], c["end_frame"]) for c in expected_captions] else "failed",
    }
    for field, status in checks.items():
        if status != "passed":
            loss_report.append({"field": field, "reason": status})
    return {
        "format": "taption_native_package",
        "format_version": "TaptionProjectPackage.v0",
        "source_document_sha256": source_hash,
        "generated_document_sha256": loaded_hash,
        **checks,
        "round_trip_loss_count": len(loss_report),
        "loss_report": loss_report,
        "validator_status": "passed" if not loss_report else "failed",
        "manual_app_import_status": "not_required_local_taption_fixture",
        "package_root": str(paths["manifest"].parents[1]),
    }


def validate_fcpxml(fixture: dict[str, Any], output_dir: Path) -> dict[str, Any]:
    xml = make_fcpxml(fixture)
    xml_path = output_dir / "TaptionProject/compatibility/taption_multiclip.fcpxml"
    xml_path.parent.mkdir(parents=True, exist_ok=True)
    xml_path.write_text(xml, encoding="utf-8")
    root = ET.fromstring(xml)
    asset_clips = root.findall(".//asset-clip")
    media_reps = root.findall(".//media-rep")
    titles = root.findall(".//title")
    parsed_clip_ids = [clip.attrib.get("name") for clip in asset_clips]
    expected_clip_ids = [clip["clip_id"] for clip in fixture["timeline"]["clips"]]
    parsed_boundaries = [
        (
            clip.attrib.get("offset"),
            clip.attrib.get("duration"),
        )
        for clip in asset_clips
    ]
    expected_boundaries = [
        (
            time_string(clip["timeline_start_frame"]),
            time_string(clip["timeline_end_frame"] - clip["timeline_start_frame"]),
        )
        for clip in fixture["timeline"]["clips"]
    ]
    parsed_caption_text = [title.findtext("text") for title in titles]
    expected_caption_text = [caption["text"] for caption in fixture["captions"]["segments"]]
    parsed_caption_timing = [
        (
            title.attrib.get("offset"),
            title.attrib.get("duration"),
        )
        for title in titles
    ]
    expected_caption_timing = []
    clips_by_id = {clip["clip_id"]: clip for clip in fixture["timeline"]["clips"]}
    for caption in fixture["captions"]["segments"]:
        clip = clips_by_id[caption["clip_id"]]
        expected_caption_timing.append((
            time_string(caption["start_frame"] - clip["timeline_start_frame"]),
            time_string(caption["end_frame"] - caption["start_frame"]),
        ))
    checks = {
        "media_relink_status": "passed"
        if [rep.attrib.get("src") for rep in media_reps] == ["clip-a.mov", "clip-b.mov"]
        else "failed",
        "clip_order_status": "passed" if parsed_clip_ids == expected_clip_ids else "failed",
        "clip_boundary_status": "passed" if parsed_boundaries == expected_boundaries else "failed",
        "timeline_timebase_status": "passed"
        if root.find(".//format").attrib.get("frameDuration") == "1/30s"
        else "failed",
        "caption_text_status": "passed" if parsed_caption_text == expected_caption_text else "failed",
        "caption_timing_status": "passed" if parsed_caption_timing == expected_caption_timing else "failed",
    }
    loss_report = [
        {"field": field, "reason": status}
        for field, status in checks.items()
        if status != "passed"
    ]
    xml_hash = sha256_bytes(xml.encode("utf-8"))
    return {
        "format": "fcpxml",
        "format_version": root.attrib.get("version", ""),
        "source_document_sha256": sha256_bytes(canonical_json(fixture)),
        "generated_document_sha256": xml_hash,
        **checks,
        "round_trip_loss_count": len(loss_report),
        "loss_report": loss_report,
        "validator_status": "passed" if not loss_report else "failed",
        "manual_app_import_status": "not_run_external_app_required",
        "generated_document_path": str(xml_path),
    }


def build_report(repo_root: Path, work_dir: Path) -> dict[str, Any]:
    fixture = taption_package_fixture()
    paths = write_taption_package(work_dir, fixture)
    package_report = validate_taption_package(fixture, paths)
    fcpxml_report = validate_fcpxml(fixture, work_dir)
    local_reports_passed = (
        package_report["validator_status"] == "passed"
        and package_report["round_trip_loss_count"] == 0
        and fcpxml_report["validator_status"] == "passed"
        and fcpxml_report["round_trip_loss_count"] == 0
    )
    return {
        "schema": "taption.nle_project_compatibility_report.v1",
        "status": "local_reports_passed_device_touch_pending" if local_reports_passed else "failed",
        "repo_root": str(repo_root),
        "design_source": "docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md",
        "taption_native_package": package_report,
        "fcpxml": fcpxml_report,
        "connected_device_multiclip_touch_proof_present": False,
        "blocked_external_gates": ["connected_device_multiclip_touch_proof_missing"],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=Path.cwd())
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--fixture-dir", type=Path)
    parser.add_argument("--keep-fixture", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = args.repo_root.resolve()
    output = args.output if args.output.is_absolute() else repo_root / args.output
    if args.fixture_dir is not None:
        work_dir = args.fixture_dir if args.fixture_dir.is_absolute() else repo_root / args.fixture_dir
        if work_dir.exists() and not args.keep_fixture:
            shutil.rmtree(work_dir)
        work_dir.mkdir(parents=True, exist_ok=True)
        report = build_report(repo_root, work_dir)
    else:
        with tempfile.TemporaryDirectory(prefix="taption-nle-compat-") as temp:
            report = build_report(repo_root, Path(temp))
    write_json(output, report)
    print(output)
    return 0 if report["status"] == "local_reports_passed_device_touch_pending" else 5


if __name__ == "__main__":
    raise SystemExit(main())
