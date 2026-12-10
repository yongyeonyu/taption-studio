#!/usr/bin/env python3
"""Put app screenshots inside an Apple product bezel for store and promo images.

The bezel PNGs come from Apple Design Resources
(https://developer.apple.com/design/resources/ -> Product Bezels). They are
Apple's files under Apple's marketing guidelines, so they are NOT committed:
download the .dmg, copy the PNG you need to a local folder (for example
`ios/Reports/BEZELS1208/bezels/`, which .gitignore already covers) and pass its
path with --bezel.

The screen opening is found from the bezel's own transparency (the transparent
area that does not touch the image border), so no per-device coordinates are
kept here. Use --screen-rect when a bezel has an opaque screen.

Apple's guidelines: show the real app screen, and do not stretch, tilt or
recolor the device. This tool therefore refuses a screenshot whose shape does
not match the screen opening (exit 2) unless --allow-crop is given, and it
never changes the bezel pixels.

Examples:
  # transparent PNG, one per screenshot
  python3 ios/Scripts/compose_device_bezel.py \
      --bezel bezels/iPad-Pro-13-Landscape.png \
      --output-dir out shots/app-store-01-editor.png

  # App Store size (13-inch iPad, landscape) on a solid background
  python3 ios/Scripts/compose_device_bezel.py \
      --bezel bezels/iPad-Pro-13-Landscape.png --output-dir out \
      --canvas 2752x2064 --background '#010102' shots/*.png

Needs Pillow (`python3 -m pip install pillow`).

Exit codes:
  0 -> every screenshot was composed
  2 -> usage error, unreadable file, no screen opening, or shape mismatch
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
except ImportError:  # pragma: no cover - exercised only on hosts without Pillow
    Image = None  # type: ignore[assignment]

ALPHA_CLEAR_MAX = 8  # alpha at or below this counts as transparent
DETECT_MAX_SIDE = 400  # the outside flood fill runs on a copy this small
ASPECT_TOLERANCE = 0.02  # screenshot vs opening, relative difference
TUCK_PIXELS = 2  # the screenshot reaches this far under the bezel edge


class BezelError(Exception):
    pass


def parse_size(text: str) -> tuple[int, int]:
    try:
        width, height = (int(part) for part in text.lower().split("x"))
    except ValueError as error:
        raise argparse.ArgumentTypeError(f"expected WIDTHxHEIGHT, got {text!r}") from error
    if width <= 0 or height <= 0:
        raise argparse.ArgumentTypeError(f"size must be positive, got {text!r}")
    return width, height


def parse_rect(text: str) -> tuple[int, int, int, int]:
    try:
        x, y, width, height = (int(part) for part in text.split(","))
    except ValueError as error:
        raise argparse.ArgumentTypeError(f"expected X,Y,WIDTH,HEIGHT, got {text!r}") from error
    if width <= 0 or height <= 0 or x < 0 or y < 0:
        raise argparse.ArgumentTypeError(f"rect must be inside the image, got {text!r}")
    return x, y, x + width, y + height


def parse_color(text: str) -> tuple[int, int, int, int]:
    value = text.lstrip("#")
    if len(value) not in (6, 8):
        raise argparse.ArgumentTypeError(f"expected #RRGGBB or #RRGGBBAA, got {text!r}")
    try:
        channels = [int(value[index : index + 2], 16) for index in range(0, len(value), 2)]
    except ValueError as error:
        raise argparse.ArgumentTypeError(f"expected hex color, got {text!r}") from error
    if len(channels) == 3:
        channels.append(255)
    return channels[0], channels[1], channels[2], channels[3]


def find_screen_mask(bezel: "Image.Image") -> "Image.Image":
    """Returns an L mask (255 = screen opening) the size of the bezel.

    The opening is the transparent area that is not connected to the border.
    The border-connected area is found on a small copy and grown a little, so
    the full-size test stays fast; the device body between the two transparent
    areas is far thicker than that growth.
    """
    clear = bezel.getchannel("A").point(lambda alpha: 255 if alpha <= ALPHA_CLEAR_MAX else 0)
    scale = max(1, -(-max(bezel.size) // DETECT_MAX_SIDE))
    # Pad by one transparent pixel so every outside area joins up at the border.
    small_size = (max(1, bezel.width // scale), max(1, bezel.height // scale))
    small = Image.new("L", (small_size[0] + 2, small_size[1] + 2), 255)
    # MIN keeps thin device edges opaque while shrinking.
    small.paste(clear.resize(small_size, Image.Resampling.BOX).point(lambda v: 255 if v == 255 else 0), (1, 1))
    ImageDraw.floodfill(small, (0, 0), 128)
    outside_small = small.crop((1, 1, small_size[0] + 1, small_size[1] + 1)).point(
        lambda value: 255 if value == 128 else 0
    )
    outside = outside_small.resize(bezel.size, Image.Resampling.NEAREST)
    outside = outside.filter(ImageFilter.MaxFilter(2 * scale + 1))
    return ImageChops.subtract(clear, outside)


def screen_mask_for(bezel: "Image.Image", screen_rect: tuple[int, int, int, int] | None) -> "Image.Image":
    if screen_rect is not None:
        if screen_rect[2] > bezel.width or screen_rect[3] > bezel.height:
            raise BezelError("--screen-rect reaches outside the bezel image")
        mask = Image.new("L", bezel.size, 0)
        ImageDraw.Draw(mask).rectangle(
            (screen_rect[0], screen_rect[1], screen_rect[2] - 1, screen_rect[3] - 1), fill=255
        )
        return mask
    mask = find_screen_mask(bezel)
    if mask.getbbox() is None:
        raise BezelError(
            "no transparent screen opening found in the bezel; pass --screen-rect X,Y,WIDTH,HEIGHT"
        )
    return mask


def is_landscape(size: tuple[int, int]) -> bool:
    return size[0] >= size[1]


def compose(
    bezel: "Image.Image",
    screenshot: "Image.Image",
    *,
    screen_rect: tuple[int, int, int, int] | None = None,
    allow_crop: bool = False,
) -> "Image.Image":
    """Returns the bezel with the screenshot behind its screen opening (RGBA)."""
    bezel = bezel.convert("RGBA")
    screenshot = screenshot.convert("RGBA")
    mask = screen_mask_for(bezel, screen_rect)
    box = mask.getbbox()
    if is_landscape(screenshot.size) != is_landscape((box[2] - box[0], box[3] - box[1])):
        if screen_rect is not None:
            raise BezelError("screenshot and --screen-rect have different orientations")
        # Same device turned a quarter: turn the bezel, never the app screen.
        bezel = bezel.rotate(90, expand=True)
        mask = mask.rotate(90, expand=True)
        box = mask.getbbox()
    hole = (box[2] - box[0], box[3] - box[1])

    shot_aspect = screenshot.width / screenshot.height
    hole_aspect = hole[0] / hole[1]
    if abs(shot_aspect - hole_aspect) / hole_aspect > ASPECT_TOLERANCE and not allow_crop:
        raise BezelError(
            f"screenshot {screenshot.width}x{screenshot.height} does not match the screen opening "
            f"{hole[0]}x{hole[1]}; use the bezel for the device that took it, or pass --allow-crop"
        )

    # Cover the opening plus the tuck margin, cropping evenly if shapes differ.
    target = (hole[0] + 2 * TUCK_PIXELS, hole[1] + 2 * TUCK_PIXELS)
    factor = max(target[0] / screenshot.width, target[1] / screenshot.height)
    scaled_size = (max(target[0], round(screenshot.width * factor)), max(target[1], round(screenshot.height * factor)))
    scaled = screenshot.resize(scaled_size, Image.Resampling.LANCZOS)
    left = (scaled.width - target[0]) // 2
    top = (scaled.height - target[1]) // 2
    scaled = scaled.crop((left, top, left + target[0], top + target[1]))

    under = Image.new("RGBA", bezel.size, (0, 0, 0, 0))
    under.paste(scaled, (box[0] - TUCK_PIXELS, box[1] - TUCK_PIXELS))
    # Let the screenshot sit slightly under the bezel's soft inner edge so no
    # see-through seam is left between them.
    tucked = mask.filter(ImageFilter.MaxFilter(2 * TUCK_PIXELS + 1))
    under.putalpha(ImageChops.multiply(under.getchannel("A"), tucked))
    if screen_rect is not None:
        # An opaque screen would hide the screenshot, so it goes on top here.
        under.putalpha(ImageChops.multiply(under.getchannel("A"), mask))
        return Image.alpha_composite(bezel, under)
    return Image.alpha_composite(under, bezel)


def place_on_canvas(
    device: "Image.Image",
    canvas_size: tuple[int, int],
    background: tuple[int, int, int, int],
    padding: float,
) -> "Image.Image":
    """Centers the device on a canvas, scaled down evenly to fit the padding."""
    canvas = Image.new("RGBA", canvas_size, background)
    room = (canvas_size[0] * (1 - 2 * padding), canvas_size[1] * (1 - 2 * padding))
    factor = min(room[0] / device.width, room[1] / device.height)
    size = (max(1, round(device.width * factor)), max(1, round(device.height * factor)))
    fitted = device.resize(size, Image.Resampling.LANCZOS)
    canvas.alpha_composite(fitted, ((canvas_size[0] - size[0]) // 2, (canvas_size[1] - size[1]) // 2))
    return canvas


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("screenshots", nargs="+", type=Path, help="screenshot PNG files")
    parser.add_argument("--bezel", required=True, type=Path, help="Apple product bezel PNG")
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--suffix", default="bezel", help="added to each output file name after a hyphen")
    parser.add_argument("--screen-rect", type=parse_rect, help="X,Y,WIDTH,HEIGHT when the bezel screen is opaque")
    parser.add_argument("--allow-crop", action="store_true", help="crop a screenshot whose shape differs")
    parser.add_argument("--canvas", type=parse_size, help="WIDTHxHEIGHT of the final image, e.g. 2752x2064")
    parser.add_argument("--background", type=parse_color, help="#RRGGBB behind the device (default transparent)")
    parser.add_argument("--padding", type=float, default=0.06, help="empty share of the canvas on each side")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if Image is None:
        print("error: Pillow is required: python3 -m pip install pillow", file=sys.stderr)
        return 2
    if not 0 <= args.padding < 0.5:
        print("error: --padding must be at least 0 and below 0.5", file=sys.stderr)
        return 2
    try:
        bezel = Image.open(args.bezel).convert("RGBA")
    except OSError as error:
        print(f"error: cannot read bezel {args.bezel}: {error}", file=sys.stderr)
        return 2

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for path in args.screenshots:
        try:
            screenshot = Image.open(path)
            result = compose(bezel, screenshot, screen_rect=args.screen_rect, allow_crop=args.allow_crop)
        except (OSError, BezelError) as error:
            print(f"error: {path}: {error}", file=sys.stderr)
            return 2
        if args.canvas is not None:
            result = place_on_canvas(result, args.canvas, args.background or (0, 0, 0, 0), args.padding)
        elif args.background is not None:
            backdrop = Image.new("RGBA", result.size, args.background)
            backdrop.alpha_composite(result)
            result = backdrop
        if args.background is not None and args.background[3] == 255:
            # App Store Connect rejects screenshots that carry an alpha channel.
            result = result.convert("RGB")
        output = args.output_dir / f"{path.stem}-{args.suffix.lstrip('-')}.png"
        result.save(output)
        print(f"{output} {result.width}x{result.height}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
