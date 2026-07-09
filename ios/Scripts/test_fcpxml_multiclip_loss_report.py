#!/usr/bin/env python3
"""Unit tests for fcpxml_multiclip_loss_report (pure parse + loss report)."""

import unittest

from fcpxml_multiclip_loss_report import (
    evaluate_round_trip,
    parse_rational_seconds,
    parse_spine,
)


def make_fcpxml(spine_body: str, frame_duration: str = "1/30s") -> str:
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        "<!DOCTYPE fcpxml>\n"
        '<fcpxml version="1.10">\n'
        "  <resources>\n"
        f'    <format id="r1" name="FFVideoFormat" frameDuration="{frame_duration}" width="1920" height="1080"/>\n'
        '    <effect id="r3" name="Basic Title" uid="x"/>\n'
        "  </resources>\n"
        "  <library>\n"
        '    <event name="taption">\n'
        '      <project name="p">\n'
        '        <sequence duration="6s" format="r1">\n'
        "          <spine>\n"
        f"{spine_body}\n"
        "          </spine>\n"
        "        </sequence>\n"
        "      </project>\n"
        "    </event>\n"
        "  </library>\n"
        "</fcpxml>\n"
    )


# A → gap → B, with one caption title on clip A.
TWO_CLIP_SPINE = make_fcpxml(
    '            <asset-clip ref="a1" offset="0s" name="A.mov" start="0s" duration="2s">\n'
    '              <title ref="r3" lane="1" offset="0s" duration="1s" name="Hello">\n'
    "                <text><text-style ref=\"ts1\">Hello</text-style></text>\n"
    "              </title>\n"
    "            </asset-clip>\n"
    '            <gap name="taption Timeline" offset="2s" start="0s" duration="1s"></gap>\n'
    '            <asset-clip ref="a2" offset="3s" name="B.mov" start="0.5s" duration="3s"></asset-clip>'
)

EXPECTED_TWO_CLIPS = [
    {"name": "A.mov", "offset": 0, "start": 0, "duration": 2},
    {"name": "B.mov", "offset": 3, "start": 0.5, "duration": 3},
]


class RationalTimeTests(unittest.TestCase):
    def test_parses_fractional_and_integer_and_zero(self):
        self.assertAlmostEqual(parse_rational_seconds("1001/30000s"), 1001 / 30000)
        self.assertEqual(parse_rational_seconds("2s"), 2.0)
        self.assertEqual(parse_rational_seconds("0s"), 0.0)
        self.assertEqual(parse_rational_seconds(None), 0.0)


class ParseSpineTests(unittest.TestCase):
    def test_gaps_are_not_counted_as_clips(self):
        parsed = parse_spine(TWO_CLIP_SPINE)
        real = [c for c in parsed["clips"] if c["kind"] == "clip"]
        self.assertEqual(len(real), 2)
        self.assertEqual([c["name"] for c in real], ["A.mov", "B.mov"])
        self.assertEqual(len(parsed["captions"]), 1)
        self.assertEqual(parsed["captions"][0]["text"], "Hello")

    def test_doctype_is_tolerated(self):
        # Real exports carry <!DOCTYPE fcpxml>; parsing must not choke on it.
        parsed = parse_spine(TWO_CLIP_SPINE)
        self.assertGreater(parsed["frame_duration"], 0)


class EvaluateRoundTripTests(unittest.TestCase):
    def test_clean_round_trip_passes(self):
        report = evaluate_round_trip(
            TWO_CLIP_SPINE, EXPECTED_TWO_CLIPS, expected_caption_count=1
        )
        self.assertTrue(report["passed"])
        self.assertEqual(report["clip_order_status"], "ok")
        self.assertEqual(report["clip_boundary_status"], "ok")
        self.assertEqual(report["caption_timing_status"], "ok")
        self.assertEqual(report["round_trip_loss_count"], 0)
        self.assertEqual(report["parsed_clip_count"], 2)

    def test_order_mismatch_fails(self):
        swapped = [EXPECTED_TWO_CLIPS[1], EXPECTED_TWO_CLIPS[0]]
        report = evaluate_round_trip(TWO_CLIP_SPINE, swapped)
        self.assertFalse(report["passed"])
        self.assertEqual(report["clip_order_status"], "mismatch")
        self.assertGreaterEqual(report["round_trip_loss_count"], 1)

    def test_boundary_mismatch_fails(self):
        wrong = [
            {"name": "A.mov", "offset": 0, "start": 0, "duration": 2},
            {"name": "B.mov", "offset": 3, "start": 0.5, "duration": 5},  # was 3
        ]
        report = evaluate_round_trip(TWO_CLIP_SPINE, wrong)
        self.assertFalse(report["passed"])
        self.assertEqual(report["clip_boundary_status"], "mismatch")

    def test_clip_count_mismatch_fails(self):
        three = EXPECTED_TWO_CLIPS + [{"name": "C.mov", "offset": 6, "start": 0, "duration": 1}]
        report = evaluate_round_trip(TWO_CLIP_SPINE, three)
        self.assertFalse(report["passed"])
        self.assertFalse(
            next(c for c in report["checks"] if c["check"] == "clip_count")["passed"]
        )

    def test_caption_count_skipped_when_not_requested(self):
        report = evaluate_round_trip(TWO_CLIP_SPINE, EXPECTED_TWO_CLIPS)
        self.assertEqual(report["caption_timing_status"], "skipped")
        self.assertTrue(report["passed"])

    def test_one_frame_tolerance_absorbs_rounding(self):
        # Offset off by well under a frame (1/30 ≈ 0.033s) still matches.
        nudged = [
            {"name": "A.mov", "offset": 0.01, "start": 0, "duration": 2},
            {"name": "B.mov", "offset": 3, "start": 0.5, "duration": 3},
        ]
        report = evaluate_round_trip(TWO_CLIP_SPINE, nudged)
        self.assertEqual(report["clip_boundary_status"], "ok")


if __name__ == "__main__":
    unittest.main()
