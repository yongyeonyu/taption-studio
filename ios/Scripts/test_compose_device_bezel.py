#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

try:
    from PIL import Image, ImageDraw
except ImportError:  # pragma: no cover
    Image = None  # type: ignore[assignment]

sys.path.insert(0, str(Path(__file__).parent))
import compose_device_bezel as bezel_tool  # noqa: E402

SCRIPT = Path(__file__).with_name("compose_device_bezel.py")

BODY = (40, 40, 44, 255)
SHOT = (10, 200, 90, 255)
# A 1000x760 device with a 40 px body around an 800x600 (4:3) screen.
BEZEL_SIZE = (1100, 860)
DEVICE_BOX = (50, 50, 1049, 809)
SCREEN_BOX = (150, 130, 949, 729)


def make_bezel() -> "Image.Image":
    image = Image.new("RGBA", BEZEL_SIZE, (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(DEVICE_BOX, radius=60, fill=BODY)
    draw.rounded_rectangle(SCREEN_BOX, radius=30, fill=(0, 0, 0, 0))
    return image


@unittest.skipIf(Image is None, "Pillow is not installed")
class ComposeDeviceBezelTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        self.bezel_path = self.tmp / "bezel.png"
        make_bezel().save(self.bezel_path)

    def write_shot(self, name: str, size: tuple[int, int]) -> Path:
        path = self.tmp / name
        Image.new("RGBA", size, SHOT).save(path)
        return path

    def run_tool(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--bezel", str(self.bezel_path), "--output-dir", str(self.tmp / "out"), *args],
            capture_output=True,
            text=True,
        )

    def test_screen_mask_is_the_inner_opening_only(self) -> None:
        mask = bezel_tool.find_screen_mask(make_bezel())
        self.assertEqual(mask.getbbox(), (SCREEN_BOX[0], SCREEN_BOX[1], SCREEN_BOX[2] + 1, SCREEN_BOX[3] + 1))
        self.assertEqual(mask.getpixel((5, 5)), 0, "the area outside the device is not screen")
        self.assertEqual(mask.getpixel((SCREEN_BOX[0] + 1, SCREEN_BOX[1] + 1)), 0, "rounded corner is body")

    def test_screenshot_fills_the_opening_and_bezel_is_untouched(self) -> None:
        result = bezel_tool.compose(make_bezel(), Image.new("RGBA", (1600, 1200), SHOT))
        self.assertEqual(result.size, BEZEL_SIZE)
        self.assertEqual(result.getpixel((550, 430)), SHOT)
        self.assertEqual(result.getpixel((SCREEN_BOX[0] + 40, SCREEN_BOX[1] + 40)), SHOT)
        self.assertEqual(result.getpixel((100, 430)), BODY)
        self.assertEqual(result.getpixel((5, 5))[3], 0, "outside stays transparent")
        self.assertEqual(result.getpixel((DEVICE_BOX[0] + 3, DEVICE_BOX[1] + 3))[3], 0, "outer corner stays clear")

    def test_portrait_screenshot_turns_the_bezel_not_the_screen(self) -> None:
        result = bezel_tool.compose(make_bezel(), Image.new("RGBA", (1200, 1600), SHOT))
        self.assertEqual(result.size, (BEZEL_SIZE[1], BEZEL_SIZE[0]))
        self.assertEqual(result.getpixel((430, 550)), SHOT)

    def test_shape_mismatch_is_refused_unless_crop_allowed(self) -> None:
        wide = self.write_shot("wide.png", (1920, 1080))
        refused = self.run_tool(str(wide))
        self.assertEqual(refused.returncode, 2)
        self.assertIn("does not match the screen opening", refused.stderr)
        self.assertEqual(self.run_tool("--allow-crop", str(wide)).returncode, 0)

    def test_canvas_output_has_exact_size_and_no_alpha(self) -> None:
        shot = self.write_shot("app-store-01-editor.png", (1600, 1200))
        done = self.run_tool("--canvas", "2752x2064", "--background", "#010102", str(shot))
        self.assertEqual(done.returncode, 0, done.stderr)
        output = Image.open(self.tmp / "out" / "app-store-01-editor-bezel.png")
        self.assertEqual(output.size, (2752, 2064))
        self.assertEqual(output.mode, "RGB")
        self.assertEqual(output.getpixel((4, 4)), (1, 1, 2))
        self.assertEqual(output.getpixel((1376, 1032)), SHOT[:3])

    def test_suffix_names_the_output_without_a_leading_hyphen(self) -> None:
        shot = self.write_shot("shot.png", (1600, 1200))
        self.assertEqual(self.run_tool("--suffix", "silver", str(shot)).returncode, 0)
        self.assertTrue((self.tmp / "out" / "shot-silver.png").exists())

    def test_opaque_screen_needs_screen_rect(self) -> None:
        opaque = make_bezel()
        ImageDraw.Draw(opaque).rectangle(SCREEN_BOX, fill=(0, 0, 0, 255))
        opaque.save(self.bezel_path)
        shot = self.write_shot("shot.png", (1600, 1200))
        missing = self.run_tool(str(shot))
        self.assertEqual(missing.returncode, 2)
        self.assertIn("--screen-rect", missing.stderr)
        self.assertEqual(self.run_tool("--screen-rect", "150,130,800,600", str(shot)).returncode, 0)
        output = Image.open(self.tmp / "out" / "shot-bezel.png")
        self.assertEqual(output.getpixel((550, 430)), SHOT)


if __name__ == "__main__":
    unittest.main()
