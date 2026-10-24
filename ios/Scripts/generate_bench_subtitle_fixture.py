#!/usr/bin/env python3
"""Generate the reproducible dense-subtitle benchmark fixture.

Decision (2026-10-24, Q11 = A): the 1,000-subtitle / 180 s benchmark fixture is
produced by a script and the resulting SRT is committed, so every run measures
the same document. SRT is text, so the committed cost is small; the media is
pinned separately (see --print-media-command) because a 180 s video does not
belong in the repository.

Why the numbers below are what they are
---------------------------------------
`interaction_performance` asserts `sourceSubtitleCount == 1_000` on the *parsed*
paired SRT (`BetaDeviceTestRunner+InteractionPerformance.swift`), and the count
excludes gap rows. `SRTParser.parse` emits exactly one segment per blank-line
separated block and applies no minimum-duration filter, so 1,000 well-formed
blocks always yield 1,000 non-gap subtitles.

1,000 cues across 180 s is a 0.18 s stride. The runner's own dense generator
refuses a stride below 0.10 s ("fewer than ~3 frames at 30 fps"), and 0.18 s
clears that. This script reproduces the runner's arithmetic exactly
(`ios/Scripts/run_beta_device_test.sh`, DENSE_STRIDE_SECONDS = 0.45,
DENSE_SPAN_SECONDS = 0.32, MINIMUM_STRIDE_SECONDS = 0.10) so the committed file
and an on-the-fly `DENSE_SUBTITLE_COUNT` run describe the identical document.

Usage
-----
    # regenerate the committed fixture
    python3 ios/Scripts/generate_bench_subtitle_fixture.py \
        --count 1000 --duration 180 \
        --output ios/Fixtures/bench/taption-bench-180s-1000.srt

    # fail if the committed fixture drifted from the generator
    python3 ios/Scripts/generate_bench_subtitle_fixture.py --check \
        ios/Fixtures/bench/taption-bench-180s-1000.srt

    # deterministic 180 s media (run once, then stage the mp4 by hand)
    python3 ios/Scripts/generate_bench_subtitle_fixture.py --print-media-command
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

# Mirrors run_beta_device_test.sh. Do not tune these here alone.
DENSE_STRIDE_SECONDS = 0.45
DENSE_SPAN_SECONDS = 0.32
MINIMUM_STRIDE_SECONDS = 0.10

DEFAULT_COUNT = 1000
DEFAULT_DURATION_SECONDS = 180.0
TEXT_TEMPLATE = "Dense real device validation subtitle {index}"


class FixtureError(RuntimeError):
    """Raised when the requested count/duration pair cannot form a valid fixture."""


def timestamp(seconds: float) -> str:
    """SRT timestamp, rounded to the millisecond like the runner does."""
    millis = int(round(seconds * 1000))
    hours, remainder = divmod(millis, 3_600_000)
    minutes, remainder = divmod(remainder, 60_000)
    secs, ms = divmod(remainder, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{ms:03d}"


def resolve_stride(count: int, duration: float) -> tuple[float, float]:
    """Return (stride, span) using the runner's compression rule."""
    if count < 1:
        raise FixtureError(f"count must be >= 1; got {count}")
    if not duration > 0:
        raise FixtureError(f"duration must be positive; got {duration}")

    required = count * DENSE_STRIDE_SECONDS
    if required <= duration:
        return DENSE_STRIDE_SECONDS, DENSE_SPAN_SECONDS

    stride = duration / count
    if stride < MINIMUM_STRIDE_SECONDS:
        maximum = int(duration / MINIMUM_STRIDE_SECONDS)
        raise FixtureError(
            "fixture is internally inconsistent: "
            f"count={count} needs {required:g}s at {DENSE_STRIDE_SECONDS}s stride, "
            f"but duration={duration:g}s gives {stride:.4f}s < "
            f"{MINIMUM_STRIDE_SECONDS}s. Use count<={maximum} or a longer duration."
        )
    span = min(stride * 0.72, DENSE_SPAN_SECONDS)
    return stride, span


def build_srt(count: int, duration: float) -> str:
    """Return the full SRT document. Pure function of (count, duration)."""
    stride, span = resolve_stride(count, duration)
    rows: list[str] = []
    for index in range(count):
        start = index * stride
        end = min(start + span, duration)
        rows.append(
            f"{index + 1}\n"
            f"{timestamp(start)} --> {timestamp(end)}\n"
            f"{TEXT_TEMPLATE.format(index=index + 1)}\n"
        )
    return "\n".join(rows)


def validate(text: str, count: int, duration: float) -> list[str]:
    """Return a list of invariant violations (empty when the document is sound)."""
    problems: list[str] = []

    # Blocks are blank-line separated, exactly as SRTParser.blocks() splits them.
    blocks = [b for b in text.split("\n\n") if b.strip()]
    if len(blocks) != count:
        problems.append(f"expected {count} blocks, found {len(blocks)}")

    previous_end = -1.0
    for offset, block in enumerate(blocks):
        lines = [line for line in block.split("\n") if line.strip()]
        if len(lines) < 3:
            problems.append(f"block {offset + 1}: expected >= 3 lines, found {len(lines)}")
            continue
        if lines[0].strip() != str(offset + 1):
            problems.append(f"block {offset + 1}: index line is {lines[0]!r}")
        if "-->" not in lines[1]:
            problems.append(f"block {offset + 1}: no timing line")
            continue
        raw_start, raw_end = lines[1].split("-->")
        start = parse_timestamp(raw_start.strip())
        end = parse_timestamp(raw_end.strip())
        if start is None or end is None:
            problems.append(f"block {offset + 1}: unparseable timing {lines[1]!r}")
            continue
        if end <= start:
            problems.append(f"block {offset + 1}: end {end} <= start {start}")
        if start < previous_end:
            problems.append(f"block {offset + 1}: overlaps the previous block")
        if start < 0:
            problems.append(f"block {offset + 1}: negative start")
        if end > duration + 1e-9:
            problems.append(f"block {offset + 1}: end {end} exceeds duration {duration}")
        if not lines[2].strip():
            problems.append(f"block {offset + 1}: empty text")
        previous_end = max(previous_end, end)

    return problems


def parse_timestamp(value: str) -> float | None:
    try:
        clock, millis = value.split(",")
        hours, minutes, seconds = clock.split(":")
        return (
            int(hours) * 3600
            + int(minutes) * 60
            + int(seconds)
            + int(millis) / 1000.0
        )
    except (ValueError, AttributeError):
        return None


def media_command(duration: float) -> str:
    """A deterministic, dependency-light ffmpeg command for the paired media."""
    return (
        "ffmpeg -y -f lavfi -i "
        f'"testsrc2=size=1920x1080:rate=30:duration={duration:g}" '
        "-f lavfi -i "
        f'"sine=frequency=440:sample_rate=48000:duration={duration:g}" '
        "-c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "
        "-c:a aac -b:a 128k -shortest "
        f"taption-bench-{duration:g}s.mp4"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate the dense-subtitle benchmark fixture (Q11 = A)."
    )
    parser.add_argument("--count", type=int, default=DEFAULT_COUNT)
    parser.add_argument("--duration", type=float, default=DEFAULT_DURATION_SECONDS)
    parser.add_argument("--output", type=Path, help="write the SRT here")
    parser.add_argument(
        "--check",
        type=Path,
        metavar="PATH",
        help="verify PATH is byte-identical to the generated document",
    )
    parser.add_argument(
        "--print-media-command",
        action="store_true",
        help="print the ffmpeg command that produces the paired media, then exit",
    )
    args = parser.parse_args(argv)

    if args.print_media_command:
        print(media_command(args.duration))
        return 0

    try:
        text = build_srt(args.count, args.duration)
    except FixtureError as error:
        print(f"generate_bench_subtitle_fixture: {error}", file=sys.stderr)
        return 2

    problems = validate(text, args.count, args.duration)
    if problems:
        print("generate_bench_subtitle_fixture: generated document is invalid:", file=sys.stderr)
        for problem in problems[:20]:
            print(f"  - {problem}", file=sys.stderr)
        return 3

    if args.check is not None:
        if not args.check.is_file():
            print(f"generate_bench_subtitle_fixture: missing {args.check}", file=sys.stderr)
            return 4
        existing = args.check.read_text(encoding="utf-8")
        if existing != text:
            print(
                f"generate_bench_subtitle_fixture: {args.check} drifted from the generator.",
                file=sys.stderr,
            )
            print(
                "  regenerate with --output and commit the result.",
                file=sys.stderr,
            )
            return 5
        print(f"ok: {args.check} matches the generator ({args.count} cues)")
        return 0

    if args.output is None:
        print(
            "generate_bench_subtitle_fixture: pass --output, --check or "
            "--print-media-command",
            file=sys.stderr,
        )
        return 2

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(text, encoding="utf-8")
    print(
        f"wrote {args.output} ({args.count} cues, {args.duration:g}s, "
        f"{len(text.encode('utf-8'))} bytes)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
