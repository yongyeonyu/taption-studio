#!/usr/bin/env python3
"""Contract tests for the committed dense-subtitle benchmark fixture (Q11 = A).

Run:
    python3 -m unittest ios/Scripts/test_generate_bench_subtitle_fixture.py
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import generate_bench_subtitle_fixture as fixture  # noqa: E402

COMMITTED = SCRIPT_DIR.parent / "Fixtures" / "bench" / "taption-bench-180s-1000.srt"


class BenchmarkFixtureContractTests(unittest.TestCase):
    def test_committed_fixture_has_exactly_one_thousand_cues(self) -> None:
        # interaction_performance asserts sourceSubtitleCount == 1_000, and the
        # count excludes gap rows. One blank-line separated block == one segment.
        text = COMMITTED.read_text(encoding="utf-8")
        blocks = [b for b in text.split("\n\n") if b.strip()]
        self.assertEqual(len(blocks), 1_000)

    def test_committed_fixture_matches_the_generator(self) -> None:
        # Drift guard: a hand-edited fixture would silently change every
        # measurement taken against it.
        expected = fixture.build_srt(1_000, 180.0)
        self.assertEqual(COMMITTED.read_text(encoding="utf-8"), expected)

    def test_committed_fixture_satisfies_all_invariants(self) -> None:
        text = COMMITTED.read_text(encoding="utf-8")
        self.assertEqual(fixture.validate(text, 1_000, 180.0), [])

    def test_fixture_starts_at_zero_and_stays_inside_the_media(self) -> None:
        text = COMMITTED.read_text(encoding="utf-8")
        blocks = [b for b in text.split("\n\n") if b.strip()]
        first = blocks[0].split("\n")[1].split("-->")
        last = blocks[-1].split("\n")[1].split("-->")
        self.assertEqual(fixture.parse_timestamp(first[0].strip()), 0.0)
        self.assertLessEqual(fixture.parse_timestamp(last[1].strip()), 180.0)

    def test_stride_matches_the_runner_arithmetic(self) -> None:
        # 1000 * 0.45 = 450s does not fit 180s, so the runner compresses to
        # 180/1000 = 0.18s (above the 0.10s floor) with span 0.18 * 0.72.
        stride, span = fixture.resolve_stride(1_000, 180.0)
        self.assertAlmostEqual(stride, 0.18, places=9)
        self.assertAlmostEqual(span, 0.18 * 0.72, places=9)

    def test_existing_small_probes_keep_the_dense_clustering(self) -> None:
        # The 48- and 320-subtitle probes must not shift because of this change.
        for count in (48, 320):
            stride, span = fixture.resolve_stride(count, 180.0)
            self.assertAlmostEqual(stride, fixture.DENSE_STRIDE_SECONDS, places=9)
            self.assertAlmostEqual(span, fixture.DENSE_SPAN_SECONDS, places=9)

    def test_generation_is_deterministic(self) -> None:
        self.assertEqual(
            fixture.build_srt(1_000, 180.0),
            fixture.build_srt(1_000, 180.0),
        )

    def test_impossible_count_is_rejected(self) -> None:
        # 5000 cues in 180s is a 0.036s stride, below the 3-frame floor.
        with self.assertRaises(fixture.FixtureError):
            fixture.resolve_stride(5_000, 180.0)

    def test_non_positive_inputs_are_rejected(self) -> None:
        with self.assertRaises(fixture.FixtureError):
            fixture.resolve_stride(0, 180.0)
        with self.assertRaises(fixture.FixtureError):
            fixture.resolve_stride(10, 0.0)

    def test_span_never_exceeds_the_declared_duration(self) -> None:
        text = fixture.build_srt(1_000, 180.0)
        self.assertEqual(fixture.validate(text, 1_000, 180.0), [])

    def test_timestamps_round_to_milliseconds(self) -> None:
        self.assertEqual(fixture.timestamp(0.0), "00:00:00,000")
        self.assertEqual(fixture.timestamp(179.9496), "00:02:59,950")
        self.assertEqual(fixture.timestamp(180.0), "00:03:00,000")

    def test_media_command_is_180_seconds(self) -> None:
        command = fixture.media_command(180.0)
        self.assertIn("duration=180", command)
        self.assertIn("testsrc2", command)


if __name__ == "__main__":
    unittest.main()
