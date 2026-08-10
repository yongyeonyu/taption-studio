#!/usr/bin/env python3
"""Build a 63-boundary 4K flow ladder from a continuous real camera take.

The source is never modified.  Sixty-four 90-frame spans are selected from a
known cut-free part of the source and joined after progressively smaller source
gaps.  The three boundaries assigned to each level share one gap size, from a
600-frame removal at -10 down to a one-frame removal at +10.
"""

from __future__ import annotations

import argparse
import dataclasses
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path
from typing import Callable, Iterable, Sequence


SCHEMA = "taption_real_car_4k_flow_ladder_v1"
SOURCE_PATH = Path(
    "/Users/u_mo_c/Documents/테스트영상/Taption 컷 분석/"
    "내 프로젝트 (5).MP4"
)
SOURCE_FILENAME = "내 프로젝트 (5).MP4"
SOURCE_SHA256 = "8554618c4c0238f78f495bf5539f448f7228f65cb450ac6ed746a95a4ffb82fc"
SOURCE_WIDTH = 3840
SOURCE_HEIGHT = 2160
SOURCE_FRAME_RATE = Fraction(60_000, 1_001)
SOURCE_FRAME_COUNT = 44_712
SOURCE_TRUE_CUTS = (3_533, 11_204, 28_879, 40_708)
SAFE_SOURCE_START_FRAME = 12_200
SAFE_SOURCE_END_FRAME_EXCLUSIVE = 28_000

SHOT_FRAMES = 90
SHOT_COUNT = 64
BOUNDARY_COUNT = SHOT_COUNT - 1
OUTPUT_FRAME_COUNT = SHOT_COUNT * SHOT_FRAMES
LEVELS = tuple(range(-10, 11))
REMOVED_FRAMES_BY_LEVEL = {
    level: removed
    for level, removed in zip(
        LEVELS,
        (600, 480, 360, 300, 240, 180, 120, 90, 60, 45, 30,
         24, 18, 15, 12, 10, 8, 6, 4, 2, 1),
    )
}

VIDEO_FILENAME = "taption-real-car-4k-flow-ladder-v1.mp4"
GROUND_TRUTH_FILENAME = "taption-real-car-4k-flow-ladder-v1.ground-truth.json"
CONTACT_SHEET_FILENAME = "taption-real-car-4k-flow-ladder-v1.contact-sheet.png"
DEFAULT_OUTPUT_DIR = Path("/Users/u_mo_c/Documents/테스트영상/Taption 컷 분석")


@dataclass(frozen=True)
class SourceSpan:
    shot_index: int
    source_start_frame: int
    source_end_frame_exclusive: int
    output_start_frame: int
    output_end_frame_exclusive: int

    def as_json(self) -> dict[str, object]:
        return dataclasses.asdict(self)


@dataclass(frozen=True)
class Boundary:
    boundary_index: int
    minimum_level: int
    removed_frames: int
    output_frame: int
    source_before_frame: int
    source_after_frame: int
    removed_source_start_frame: int
    removed_source_end_frame_exclusive: int

    @property
    def output_time(self) -> Fraction:
        return Fraction(self.output_frame, 1) / SOURCE_FRAME_RATE

    def as_json(self) -> dict[str, object]:
        time = self.output_time
        return {
            **dataclasses.asdict(self),
            "output_time_seconds": float(time),
            "output_time_rational": f"{time.numerator}/{time.denominator}",
            "output_timecode": format_seconds(time),
        }


@dataclass(frozen=True)
class FixturePlan:
    spans: tuple[SourceSpan, ...]
    boundaries: tuple[Boundary, ...]


def format_seconds(value: Fraction) -> str:
    total_microseconds = round(float(value) * 1_000_000)
    hours, remainder = divmod(total_microseconds, 3_600_000_000)
    minutes, remainder = divmod(remainder, 60_000_000)
    seconds, microseconds = divmod(remainder, 1_000_000)
    return f"{hours:02d}:{minutes:02d}:{seconds:02d}.{microseconds:06d}"


def build_fixture_plan() -> FixturePlan:
    gaps = [REMOVED_FRAMES_BY_LEVEL[level] for level in LEVELS]
    if any(left <= right for left, right in zip(gaps, gaps[1:])):
        raise ValueError("removed-frame counts must strictly decrease by level")

    source_cursor = SAFE_SOURCE_START_FRAME
    spans: list[SourceSpan] = []
    boundaries: list[Boundary] = []
    for shot_index in range(SHOT_COUNT):
        output_start = shot_index * SHOT_FRAMES
        span = SourceSpan(
            shot_index=shot_index,
            source_start_frame=source_cursor,
            source_end_frame_exclusive=source_cursor + SHOT_FRAMES,
            output_start_frame=output_start,
            output_end_frame_exclusive=output_start + SHOT_FRAMES,
        )
        spans.append(span)
        source_cursor = span.source_end_frame_exclusive

        if shot_index == BOUNDARY_COUNT:
            continue
        level = -10 + shot_index // 3
        removed = REMOVED_FRAMES_BY_LEVEL[level]
        boundary = Boundary(
            boundary_index=shot_index,
            minimum_level=level,
            removed_frames=removed,
            output_frame=(shot_index + 1) * SHOT_FRAMES,
            source_before_frame=source_cursor - 1,
            source_after_frame=source_cursor + removed,
            removed_source_start_frame=source_cursor,
            removed_source_end_frame_exclusive=source_cursor + removed,
        )
        boundaries.append(boundary)
        source_cursor += removed

    plan = FixturePlan(tuple(spans), tuple(boundaries))
    validate_fixture_plan(plan)
    return plan


def span_crosses_cut(span: SourceSpan, cut_frame: int) -> bool:
    return span.source_start_frame < cut_frame < span.source_end_frame_exclusive


def validate_fixture_plan(plan: FixturePlan) -> None:
    if len(plan.spans) != SHOT_COUNT:
        raise ValueError(f"expected {SHOT_COUNT} spans, got {len(plan.spans)}")
    if len(plan.boundaries) != BOUNDARY_COUNT:
        raise ValueError(f"expected {BOUNDARY_COUNT} boundaries, got {len(plan.boundaries)}")
    if plan.spans[0].source_start_frame != SAFE_SOURCE_START_FRAME:
        raise ValueError("the first source span does not start at the safe-range start")
    if plan.spans[-1].source_end_frame_exclusive > SAFE_SOURCE_END_FRAME_EXCLUSIVE:
        raise ValueError("the fixture plan does not fit in the cut-free source range")

    expected_output_cursor = 0
    for index, span in enumerate(plan.spans):
        if span.shot_index != index:
            raise ValueError("source span indexes are not contiguous")
        if span.source_end_frame_exclusive - span.source_start_frame != SHOT_FRAMES:
            raise ValueError("every source span must contain exactly 90 frames")
        if span.output_start_frame != expected_output_cursor:
            raise ValueError("output spans are not contiguous")
        if span.output_end_frame_exclusive - span.output_start_frame != SHOT_FRAMES:
            raise ValueError("every output span must contain exactly 90 frames")
        if any(span_crosses_cut(span, cut) for cut in SOURCE_TRUE_CUTS):
            raise ValueError(f"source span {index} crosses a true source cut")
        expected_output_cursor = span.output_end_frame_exclusive
    if expected_output_cursor != OUTPUT_FRAME_COUNT:
        raise ValueError("fixture output frame count is inconsistent")

    for index, boundary in enumerate(plan.boundaries):
        before = plan.spans[index]
        after = plan.spans[index + 1]
        expected_level = -10 + index // 3
        if boundary.minimum_level != expected_level:
            raise ValueError("boundary levels are not assigned three at a time")
        if boundary.output_frame != after.output_start_frame:
            raise ValueError("boundary output frame does not match the next span")
        if boundary.source_before_frame != before.source_end_frame_exclusive - 1:
            raise ValueError("boundary before-frame does not match its source span")
        if boundary.source_after_frame != after.source_start_frame:
            raise ValueError("boundary after-frame does not match its source span")
        if boundary.removed_source_start_frame != before.source_end_frame_exclusive:
            raise ValueError("removed source range does not start after the prior span")
        if boundary.removed_source_end_frame_exclusive != after.source_start_frame:
            raise ValueError("removed source range does not end at the next span")
        if (
            boundary.removed_source_end_frame_exclusive
            - boundary.removed_source_start_frame
            != boundary.removed_frames
        ):
            raise ValueError("removed source range length is inconsistent")
        if boundary.removed_frames != REMOVED_FRAMES_BY_LEVEL[expected_level]:
            raise ValueError("boundary removed-frame count does not match its level")

    for level in LEVELS:
        owned = [row for row in plan.boundaries if row.minimum_level == level]
        if len(owned) != 3:
            raise ValueError(f"level {level:+d} must own exactly three boundaries")


def select_expression(spans: Sequence[SourceSpan]) -> str:
    ranges = [
        f"between(n\\,{span.source_start_frame}\\,{span.source_end_frame_exclusive - 1})"
        for span in spans
    ]
    return "+".join(ranges)


def contact_sheet_frame_indexes(boundaries: Sequence[Boundary]) -> list[int]:
    selected: list[int] = []
    for boundary in boundaries:
        selected.extend((boundary.output_frame - 1, boundary.output_frame))
    return selected


def contact_sheet_select_expression(boundaries: Sequence[Boundary]) -> str:
    if not boundaries:
        raise ValueError("contact sheet requires at least one boundary")
    first_frame = boundaries[0].output_frame - 1
    last_frame = boundaries[-1].output_frame
    return (
        f"gte(n\\,{first_frame})*lte(n\\,{last_frame})*"
        f"(eq(mod(n\\,{SHOT_FRAMES})\\,{SHOT_FRAMES - 1})+"
        f"eq(mod(n\\,{SHOT_FRAMES})\\,0))"
    )


def require_tool(name_or_path: str) -> str:
    resolved = shutil.which(name_or_path)
    if resolved is None:
        raise RuntimeError(f"required tool not found: {name_or_path}")
    return resolved


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(8 * 1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_checked(command: Sequence[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, check=True, capture_output=True, text=True)


def probe_media(path: Path, ffprobe: str) -> dict[str, object]:
    completed = run_checked(
        [
            ffprobe,
            "-v", "error",
            "-show_entries",
            (
                "stream=index,codec_type,codec_name,profile,width,height,pix_fmt,"
                "r_frame_rate,avg_frame_rate,nb_frames,duration,color_space,"
                "color_transfer,color_primaries:format=duration,size"
            ),
            "-of", "json",
            str(path),
        ]
    )
    return json.loads(completed.stdout)


def validate_source(path: Path, ffprobe: str) -> dict[str, object]:
    if not path.is_file():
        raise FileNotFoundError(f"source video does not exist: {path}")
    actual_hash = sha256_file(path)
    if actual_hash != SOURCE_SHA256:
        raise RuntimeError(
            f"source SHA-256 mismatch: expected {SOURCE_SHA256}, got {actual_hash}"
        )
    payload = probe_media(path, ffprobe)
    video_streams = [row for row in payload.get("streams", []) if row.get("codec_type") == "video"]
    if len(video_streams) != 1:
        raise RuntimeError("source must contain exactly one video stream")
    stream = video_streams[0]
    expected_fields = {
        "codec_name": "hevc",
        "width": SOURCE_WIDTH,
        "height": SOURCE_HEIGHT,
        "nb_frames": str(SOURCE_FRAME_COUNT),
    }
    for key, expected in expected_fields.items():
        if stream.get(key) != expected:
            raise RuntimeError(
                f"source {key} mismatch: expected {expected}, got {stream.get(key)}"
            )
    for rate_name in ("r_frame_rate", "avg_frame_rate"):
        if Fraction(str(stream.get(rate_name))) != SOURCE_FRAME_RATE:
            raise RuntimeError(
                f"source {rate_name} mismatch: expected {SOURCE_FRAME_RATE}, "
                f"got {stream.get(rate_name)}"
            )
    return {
        "filename": SOURCE_FILENAME,
        "path": str(path),
        "sha256": actual_hash,
        "codec": stream["codec_name"],
        "profile": stream.get("profile"),
        "pixel_format": stream.get("pix_fmt"),
        "width": int(stream["width"]),
        "height": int(stream["height"]),
        "frame_rate": f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "fps": float(SOURCE_FRAME_RATE),
        "frame_count": int(stream["nb_frames"]),
        "true_cut_frames": list(SOURCE_TRUE_CUTS),
    }


def encoder_arguments(encoder: str) -> list[str]:
    if encoder == "hevc_videotoolbox":
        return [
            "-c:v", encoder,
            "-profile:v", "main10",
            "-pix_fmt", "p010le",
            "-b:v", "80M",
            "-maxrate", "120M",
            "-bufsize", "160M",
            "-realtime", "0",
            "-allow_sw", "0",
            "-g", "120",
            "-tag:v", "hvc1",
        ]
    if encoder == "h264_videotoolbox":
        return [
            "-c:v", encoder,
            "-profile:v", "high",
            "-pix_fmt", "yuv420p",
            "-b:v", "100M",
            "-maxrate", "140M",
            "-bufsize", "200M",
            "-realtime", "0",
            "-allow_sw", "0",
            "-g", "120",
        ]
    if encoder == "libx265":
        return [
            "-c:v", encoder,
            "-preset", "medium",
            "-crf", "16",
            "-pix_fmt", "yuv420p10le",
            "-x265-params", "keyint=120:min-keyint=120:scenecut=0:open-gop=0",
            "-tag:v", "hvc1",
        ]
    if encoder == "libx264":
        return [
            "-c:v", encoder,
            "-preset", "medium",
            "-crf", "16",
            "-pix_fmt", "yuv420p",
            "-x264-params", "keyint=120:min-keyint=120:scenecut=0:open-gop=0",
        ]
    raise ValueError(f"unsupported encoder: {encoder}")


def build_encode_command(
    source_path: Path,
    output_path: Path,
    ffmpeg: str,
    plan: FixturePlan,
    encoder: str,
) -> list[str]:
    video_filter = (
        f"select='{select_expression(plan.spans)}',"
        "setpts=N*1001/(60000*TB)"
    )
    return [
        ffmpeg,
        "-hide_banner",
        "-loglevel", "warning",
        "-y",
        "-i", str(source_path),
        "-map", "0:v:0",
        "-an",
        "-vf", video_filter,
        "-frames:v", str(OUTPUT_FRAME_COUNT),
        "-r", f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "-fps_mode:v", "cfr",
        *encoder_arguments(encoder),
        "-color_primaries", "bt709",
        "-color_trc", "bt709",
        "-colorspace", "bt709",
        "-map_metadata", "-1",
        "-metadata", "creation_time=1970-01-01T00:00:00Z",
        "-movflags", "+faststart",
        str(output_path),
    ]


def encode_video(
    source_path: Path,
    output_path: Path,
    ffmpeg: str,
    plan: FixturePlan,
    encoder: str,
) -> None:
    command = build_encode_command(source_path, output_path, ffmpeg, plan, encoder)
    process = subprocess.run(command)
    if process.returncode != 0:
        raise RuntimeError(f"ffmpeg video encode failed with exit code {process.returncode}")


def validate_output_video(path: Path, ffprobe: str) -> dict[str, object]:
    payload = probe_media(path, ffprobe)
    streams = payload.get("streams", [])
    video_streams = [row for row in streams if row.get("codec_type") == "video"]
    audio_streams = [row for row in streams if row.get("codec_type") == "audio"]
    if len(video_streams) != 1:
        raise RuntimeError("fixture must contain exactly one video stream")
    if audio_streams:
        raise RuntimeError("fixture must not contain an audio stream")
    stream = video_streams[0]
    if (int(stream["width"]), int(stream["height"])) != (SOURCE_WIDTH, SOURCE_HEIGHT):
        raise RuntimeError("fixture output resolution is not 3840x2160")
    if Fraction(stream["r_frame_rate"]) != SOURCE_FRAME_RATE:
        raise RuntimeError("fixture nominal frame rate does not match the source")
    if Fraction(stream["avg_frame_rate"]) != SOURCE_FRAME_RATE:
        raise RuntimeError("fixture average frame rate does not match the source")
    if int(stream["nb_frames"]) != OUTPUT_FRAME_COUNT:
        raise RuntimeError(
            f"fixture frame count mismatch: expected {OUTPUT_FRAME_COUNT}, "
            f"got {stream['nb_frames']}"
        )
    expected_duration = Fraction(OUTPUT_FRAME_COUNT, 1) / SOURCE_FRAME_RATE
    actual_duration = Fraction(str(stream.get("duration", payload["format"]["duration"])))
    if abs(actual_duration - expected_duration) > Fraction(1, 1) / SOURCE_FRAME_RATE:
        raise RuntimeError(
            f"fixture duration mismatch: expected {float(expected_duration)}, "
            f"got {float(actual_duration)}"
        )
    return {
        "filename": path.name,
        "sha256": sha256_file(path),
        "codec": stream["codec_name"],
        "profile": stream.get("profile"),
        "pixel_format": stream.get("pix_fmt"),
        "width": int(stream["width"]),
        "height": int(stream["height"]),
        "frame_rate": f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "fps": float(SOURCE_FRAME_RATE),
        "frame_count": int(stream["nb_frames"]),
        "duration_seconds": float(actual_duration),
        "duration_rational": (
            f"{expected_duration.numerator}/{expected_duration.denominator}"
        ),
        "audio_stream_count": 0,
        "size_bytes": int(payload["format"]["size"]),
    }


def build_contact_sheet(
    video_path: Path,
    output_path: Path,
    ffmpeg: str,
    plan: FixturePlan,
) -> None:
    expression = contact_sheet_select_expression(plan.boundaries)
    video_filter = (
        f"select='{expression}',"
        "scale=320:180:flags=lanczos,"
        "tile=14x9:padding=2:margin=4:color=black"
    )
    command = [
        ffmpeg,
        "-hide_banner",
        "-loglevel", "warning",
        "-y",
        "-i", str(video_path),
        "-vf", video_filter,
        "-frames:v", "1",
        "-update", "1",
        str(output_path),
    ]
    process = subprocess.run(command)
    if process.returncode != 0:
        raise RuntimeError(f"ffmpeg contact sheet failed with exit code {process.returncode}")


def validate_contact_sheet(path: Path, ffprobe: str) -> dict[str, object]:
    payload = probe_media(path, ffprobe)
    streams = [row for row in payload.get("streams", []) if row.get("codec_type") == "video"]
    if len(streams) != 1 or streams[0].get("codec_name") != "png":
        raise RuntimeError("contact sheet is not a single PNG image")
    return {
        "filename": path.name,
        "sha256": sha256_file(path),
        "width": int(streams[0]["width"]),
        "height": int(streams[0]["height"]),
        "tile_count": len(contact_sheet_frame_indexes(build_fixture_plan().boundaries)),
        "layout": {"columns": 14, "rows": 9, "pair_order": "before_then_after"},
    }


def build_ground_truth(
    plan: FixturePlan,
    source: dict[str, object],
    video: dict[str, object],
    contact_sheet: dict[str, object],
    encoder: str,
) -> dict[str, object]:
    expected_by_level = {
        str(level): [
            boundary.output_frame
            for boundary in plan.boundaries
            if boundary.minimum_level <= level
        ]
        for level in LEVELS
    }
    last_source_frame = plan.spans[-1].source_end_frame_exclusive
    return {
        "schema": SCHEMA,
        "source": source,
        "video": video,
        "contact_sheet": contact_sheet,
        "contract": {
            "levels": {"minimum": -10, "maximum": 10, "count": 21},
            "new_boundaries_per_level": 3,
            "expected_count_formula": "3 * (level + 11)",
            "monotonic_detection_required": True,
            "plus_10_requires": {"matched": 63, "missed": 0, "extra": 0},
            "boundary_match_tolerance_frames": 0,
        },
        "generation": {
            "method": "real_source_frame_removal",
            "source_safe_range": [
                SAFE_SOURCE_START_FRAME,
                SAFE_SOURCE_END_FRAME_EXCLUSIVE,
            ],
            "used_source_envelope": [SAFE_SOURCE_START_FRAME, last_source_frame],
            "source_spans_crossing_true_cuts": 0,
            "shot_count": SHOT_COUNT,
            "shot_frames": SHOT_FRAMES,
            "output_frame_count": OUTPUT_FRAME_COUNT,
            "output_duration_rational": video["duration_rational"],
            "encoder": encoder,
            "audio": "removed",
            "contact_sheet_tiles": 126,
        },
        "removed_frames_by_level": {
            str(level): REMOVED_FRAMES_BY_LEVEL[level] for level in LEVELS
        },
        "source_spans": [span.as_json() for span in plan.spans],
        "boundaries": [boundary.as_json() for boundary in plan.boundaries],
        "expected_frames_by_level": expected_by_level,
    }


def write_json(path: Path, payload: dict[str, object]) -> None:
    with path.open("x", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")
        handle.flush()
        os.fsync(handle.fileno())


def destination_paths(output_dir: Path) -> tuple[Path, Path, Path]:
    return (
        output_dir / VIDEO_FILENAME,
        output_dir / GROUND_TRUTH_FILENAME,
        output_dir / CONTACT_SHEET_FILENAME,
    )


def ensure_destinations_absent(destinations: Iterable[Path]) -> None:
    existing = [path for path in destinations if path.exists()]
    if existing:
        joined = ", ".join(str(path) for path in existing)
        raise FileExistsError(f"refusing to overwrite existing fixture output: {joined}")


def publish_staged(
    staged_and_destination: Sequence[tuple[Path, Path]],
    link: Callable[[Path, Path], None] = os.link,
) -> None:
    """Publish without overwrite and roll back only links created by this call."""
    published: list[tuple[Path, Path]] = []
    try:
        for staged, destination in staged_and_destination:
            link(staged, destination)
            published.append((staged, destination))
    except BaseException:
        for staged, destination in reversed(published):
            try:
                if destination.exists() and os.path.samefile(staged, destination):
                    destination.unlink()
            except FileNotFoundError:
                pass
        raise


def build_fixture(
    source_path: Path,
    output_dir: Path,
    ffmpeg_name: str,
    ffprobe_name: str,
    encoder: str,
) -> dict[str, object]:
    output_dir.mkdir(parents=True, exist_ok=True)
    destinations = destination_paths(output_dir)
    ensure_destinations_absent(destinations)
    ffmpeg = require_tool(ffmpeg_name)
    ffprobe = require_tool(ffprobe_name)
    plan = build_fixture_plan()
    source = validate_source(source_path, ffprobe)

    with tempfile.TemporaryDirectory(
        prefix=".taption-real-car-4k-flow-ladder-v1-",
        dir=output_dir,
    ) as temporary_directory:
        staging = Path(temporary_directory)
        staged_video = staging / VIDEO_FILENAME
        staged_ground_truth = staging / GROUND_TRUTH_FILENAME
        staged_contact_sheet = staging / CONTACT_SHEET_FILENAME

        encode_video(source_path, staged_video, ffmpeg, plan, encoder)
        video = validate_output_video(staged_video, ffprobe)
        build_contact_sheet(staged_video, staged_contact_sheet, ffmpeg, plan)
        contact_sheet = validate_contact_sheet(staged_contact_sheet, ffprobe)
        ground_truth = build_ground_truth(plan, source, video, contact_sheet, encoder)
        write_json(staged_ground_truth, ground_truth)

        ensure_destinations_absent(destinations)
        publish_staged(
            (
                (staged_video, destinations[0]),
                (staged_ground_truth, destinations[1]),
                (staged_contact_sheet, destinations[2]),
            )
        )

    return {
        "video": str(destinations[0]),
        "ground_truth": str(destinations[1]),
        "contact_sheet": str(destinations[2]),
        "video_metadata": video,
        "contact_sheet_metadata": contact_sheet,
    }


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE_PATH)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    parser.add_argument(
        "--encoder",
        choices=("hevc_videotoolbox", "h264_videotoolbox", "libx265", "libx264"),
        default="hevc_videotoolbox",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        result = build_fixture(
            source_path=args.source,
            output_dir=args.output_dir,
            ffmpeg_name=args.ffmpeg,
            ffprobe_name=args.ffprobe,
            encoder=args.encoder,
        )
    except (FileNotFoundError, FileExistsError, RuntimeError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
