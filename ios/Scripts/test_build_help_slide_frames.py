#!/usr/bin/env python3
"""Contract tests for Scripts/build_help_slide_frames.sh.

The runtime contract these protect is `HelpRecordedEditorPlaybackPolicy`:
`availableFrameCount(in:)` counts `frame-%03d.jpg` contiguously from 000, so a
short or non-contiguous sequence silently degrades the Help animation, and a
stale tail from a previous longer run keeps the old frame count alive.
"""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

IOS_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = IOS_ROOT / "Scripts" / "build_help_slide_frames.sh"
FFMPEG = shutil.which("ffmpeg")


def is_jpeg(path: Path) -> bool:
    try:
        return path.read_bytes()[:2] == b"\xff\xd8"
    except OSError:
        return False


@unittest.skipIf(FFMPEG is None, "ffmpeg is not installed")
class BuildHelpSlideFramesTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="help-frames-")
        self.clip = os.path.join(self.tmp, "clip.mp4")
        subprocess.run(
            [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
             "-f", "lavfi", "-i", "testsrc=size=640x480:rate=30:duration=2",
             "-pix_fmt", "yuv420p", self.clip],
            check=True,
        )
        self.resource_dir = os.path.join(self.tmp, "resources")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_script(self, *args):
        return subprocess.run(
            ["/bin/bash", str(SCRIPT), *args],
            capture_output=True, text=True,
        )

    def frames_dir(self, bundle="HelpNatureBlue", slide="help-touch-widget-slide-1"):
        return Path(self.resource_dir) / f"{bundle}.bundle" / "Slides" / slide

    def frames(self, **kwargs):
        directory = self.frames_dir(**kwargs)
        if not directory.is_dir():
            return []
        return sorted(directory.glob("frame-*.jpg"))

    def build(self, *extra):
        return self.run_script(
            "--clip", self.clip,
            "--slide-id", "help-touch-widget-slide-1",
            "--resource-dir", self.resource_dir,
            *extra,
        )

    def test_writes_twelve_contiguous_frames_from_zero(self):
        result = self.build("--frames", "12")
        self.assertEqual(result.returncode, 0, result.stderr)
        names = [p.name for p in self.frames()]
        self.assertEqual(
            names, [f"frame-{i:03d}.jpg" for i in range(12)],
            "sequence must be contiguous from frame-000.jpg",
        )
        self.assertTrue(all(is_jpeg(p) for p in self.frames()))

    def test_frames_are_not_identical(self):
        self.build("--frames", "12")
        written = self.frames()
        self.assertTrue(written)
        self.assertNotEqual(
            written[0].read_bytes(), written[-1].read_bytes(),
            "a real capture must actually move between the first and last frame",
        )

    def test_rerun_with_fewer_frames_drops_the_stale_tail(self):
        self.assertEqual(self.build("--frames", "12").returncode, 0)
        self.assertEqual(len(self.frames()), 12)
        result = self.build("--frames", "4")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            [p.name for p in self.frames()],
            [f"frame-{i:03d}.jpg" for i in range(4)],
            "availableFrameCount(in:) would otherwise keep counting the old tail",
        )

    def test_dry_run_writes_nothing(self):
        result = self.build("--frames", "12", "--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.frames(), [])

    def test_korean_bundle_is_supported(self):
        result = self.build("--frames", "12", "--bundle", "HelpNatureBlueKO")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.frames(bundle="HelpNatureBlueKO")), 12)

    def test_missing_clip_fails_without_creating_frames(self):
        result = self.run_script(
            "--clip", os.path.join(self.tmp, "nope.mp4"),
            "--slide-id", "help-touch-widget-slide-1",
            "--resource-dir", self.resource_dir,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.frames(), [])

    def test_unknown_bundle_is_rejected(self):
        result = self.build("--bundle", "HelpNatureGreen")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.frames(), [])


if __name__ == "__main__":
    unittest.main()
