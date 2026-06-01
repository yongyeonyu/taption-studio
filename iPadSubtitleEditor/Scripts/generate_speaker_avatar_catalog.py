#!/usr/bin/env python3

from __future__ import annotations

import math
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SVG_DIR = ROOT / "iPadSubtitleEditor" / "Resources" / "BuiltInAvatars" / "svg"
PNG_DIR = ROOT / "iPadSubtitleEditor" / "Resources" / "BuiltInAvatars" / "png"
SHEET_DIR = ROOT / "iPadSubtitleEditor" / "Resources" / "BuiltInAvatars"
PREVIEW_DIR = SHEET_DIR / "preview"

LINE_COLOR = "#0C1220"
PREVIEW_BOARD = "#070B12"
PREVIEW_CARD = "#10161F"
PREVIEW_STROKE = "#253246"
PREVIEW_SUBTITLE = "#87A2BE"

PIXEL_INDEXES = {5, 10}
CATEGORY_ORDER = ("male", "female", "character", "animal")


@dataclass(frozen=True)
class AvatarPalette:
    line: str
    base: str
    secondary: str
    accent: str
    skin: str
    detail: str


@dataclass(frozen=True)
class AvatarSpec:
    identifier: str
    label: str
    category: str
    aspect: str
    render_style: str
    subject: str
    variant: int
    palette: AvatarPalette


HUMAN_SQUARE_SUBJECTS = ("reader", "producer", "pilot", "maker", "pixel")
HUMAN_WIDE_SUBJECTS = ("designer", "runner", "gamer", "coach", "pixel")
CHARACTER_SQUARE_SUBJECTS = ("bot", "sprite", "ghost", "star", "pixel")
CHARACTER_WIDE_SUBJECTS = ("jelly", "comet", "sprout", "cube", "pixel")
ANIMAL_SQUARE_SUBJECTS = ("cat", "fox", "rabbit", "frog", "pixel")
ANIMAL_WIDE_SUBJECTS = ("bear", "owl", "dog", "otter", "pixel")

MALE_LABELS = [f"Male {index:02d}" for index in range(1, 11)]
FEMALE_LABELS = [f"Female {index:02d}" for index in range(1, 11)]
CHARACTER_LABELS = [f"Character {index:02d}" for index in range(1, 11)]
ANIMAL_LABELS = [f"Animal {index:02d}" for index in range(1, 11)]


def svg_document(width: int, height: int, body: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}" fill="none">{body}</svg>'
    )


def avatar_dimensions(spec: AvatarSpec) -> tuple[int, int]:
    return (512, 256) if spec.aspect == "wide" else (256, 256)


def subject_for(category: str, index: int) -> str:
    if category in {"male", "female"}:
        return (HUMAN_SQUARE_SUBJECTS if index <= 5 else HUMAN_WIDE_SUBJECTS)[(index - 1) % 5]
    if category == "character":
        return (CHARACTER_SQUARE_SUBJECTS if index <= 5 else CHARACTER_WIDE_SUBJECTS)[(index - 1) % 5]
    return (ANIMAL_SQUARE_SUBJECTS if index <= 5 else ANIMAL_WIDE_SUBJECTS)[(index - 1) % 5]


def human_palette_series(offset: int) -> list[AvatarPalette]:
    hair = ["#1A1D25", "#24324B", "#3B2A26", "#5B365E", "#203A53", "#654321", "#1F2937", "#5B2333", "#16425B", "#3D405B"]
    outfit = ["#219EBC", "#4F46E5", "#F97316", "#06B6D4", "#F43F5E", "#14B8A6", "#F59E0B", "#2563EB", "#10B981", "#A855F7"]
    accent = ["#FF6B6B", "#8B5CF6", "#FFD166", "#22C55E", "#38BDF8", "#FB7185", "#60A5FA", "#2DD4BF", "#F59E0B", "#E879F9"]
    skin = ["#F1C7A6", "#E9B893", "#DFA57F", "#F4D2B8", "#DDA585", "#E7BFA4", "#C98B68", "#F1D3BF", "#D3A081", "#B97857"]
    detail = ["#C7F9FF", "#C4B5FD", "#FFF0B3", "#BBF7D0", "#DBEAFE", "#FBCFE8", "#CCFBF1", "#FDE68A", "#D1FAE5", "#E9D5FF"]
    values: list[AvatarPalette] = []
    for index in range(10):
        slot = (index + offset) % 10
        values.append(
            AvatarPalette(
                line=LINE_COLOR,
                base=hair[slot],
                secondary=outfit[slot],
                accent=accent[slot],
                skin=skin[slot],
                detail=detail[slot],
            )
        )
    return values


def character_palette_series(offset: int) -> list[AvatarPalette]:
    body = ["#4F46E5", "#14B8A6", "#F97316", "#EC4899", "#0EA5E9", "#8B5CF6", "#22C55E", "#F43F5E", "#F59E0B", "#06B6D4"]
    secondary = ["#C4B5FD", "#99F6E4", "#FDBA74", "#FBCFE8", "#BAE6FD", "#E9D5FF", "#BBF7D0", "#FDA4AF", "#FDE68A", "#A5F3FC"]
    accent = ["#FFFFFF", "#FEF3C7", "#E0F2FE", "#DCFCE7", "#F5D0FE", "#F9A8D4", "#F8FAFC", "#E2E8F0", "#FFF7ED", "#ECFEFF"]
    detail = ["#D8B4FE", "#22D3EE", "#FCD34D", "#F472B6", "#60A5FA", "#34D399", "#FB7185", "#A78BFA", "#38BDF8", "#4ADE80"]
    values: list[AvatarPalette] = []
    for index in range(10):
        slot = (index + offset) % 10
        values.append(
            AvatarPalette(
                line=LINE_COLOR,
                base=body[slot],
                secondary=secondary[slot],
                accent=accent[slot],
                skin=secondary[slot],
                detail=detail[slot],
            )
        )
    return values


def animal_palette_series(offset: int) -> list[AvatarPalette]:
    fur = ["#F59E0B", "#8B5CF6", "#22C55E", "#06B6D4", "#FB7185", "#A16207", "#475569", "#7C3AED", "#0F766E", "#2563EB"]
    secondary = ["#FFF7ED", "#F3E8FF", "#ECFCCB", "#ECFEFF", "#FFE4E6", "#FEF3C7", "#E2E8F0", "#DDD6FE", "#CCFBF1", "#DBEAFE"]
    accent = ["#EF4444", "#F97316", "#14B8A6", "#84CC16", "#8B5CF6", "#0EA5E9", "#F43F5E", "#F59E0B", "#22C55E", "#E879F9"]
    detail = ["#FFEFD5", "#E9D5FF", "#FEF08A", "#BAE6FD", "#FBCFE8", "#FFEDD5", "#CBD5E1", "#C4B5FD", "#99F6E4", "#BFDBFE"]
    values: list[AvatarPalette] = []
    for index in range(10):
        slot = (index + offset) % 10
        values.append(
            AvatarPalette(
                line=LINE_COLOR,
                base=fur[slot],
                secondary=secondary[slot],
                accent=accent[slot],
                skin=secondary[slot],
                detail=detail[slot],
            )
        )
    return values


def build_specs() -> list[AvatarSpec]:
    specs: list[AvatarSpec] = []
    category_map = (
        ("male", MALE_LABELS, human_palette_series(0)),
        ("female", FEMALE_LABELS, human_palette_series(3)),
        ("character", CHARACTER_LABELS, character_palette_series(1)),
        ("animal", ANIMAL_LABELS, animal_palette_series(2)),
    )
    for category, labels, palettes in category_map:
        for index, label in enumerate(labels, start=1):
            aspect = "square" if index <= 5 else "wide"
            render_style = "pixel" if index in PIXEL_INDEXES else "flat"
            specs.append(
                AvatarSpec(
                    identifier=f"{category}_{index:02d}_{aspect}",
                    label=label,
                    category=category,
                    aspect=aspect,
                    render_style=render_style,
                    subject=subject_for(category, index),
                    variant=index - 1,
                    palette=palettes[index - 1],
                )
            )
    return specs


def circle(cx: float, cy: float, radius: float, fill: str, stroke: str | None = None, stroke_width: float = 0) -> str:
    stroke_attr = f' stroke="{stroke}" stroke-width="{stroke_width}"' if stroke else ""
    return f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{radius:.1f}" fill="{fill}"{stroke_attr}/>'


def rect(x: float, y: float, width: float, height: float, radius: float, fill: str, stroke: str | None = None, stroke_width: float = 0) -> str:
    stroke_attr = f' stroke="{stroke}" stroke-width="{stroke_width}"' if stroke else ""
    return (
        f'<rect x="{x:.1f}" y="{y:.1f}" width="{width:.1f}" height="{height:.1f}" '
        f'rx="{radius:.1f}" fill="{fill}"{stroke_attr}/>'
    )


def path(commands: str, fill: str, stroke: str | None = None, stroke_width: float = 0, linecap: str = "round", linejoin: str = "round") -> str:
    stroke_attr = f' stroke="{stroke}" stroke-width="{stroke_width}" stroke-linecap="{linecap}" stroke-linejoin="{linejoin}"' if stroke else ""
    return f'<path d="{commands}" fill="{fill}"{stroke_attr}/>'


def add_human_hair(spec: AvatarSpec, cx: float, head_y: float, head_r: float, left: float, right: float, top: float) -> str:
    hair = spec.palette.base
    subject = spec.subject
    if subject == "reader":
        return path(
            f"M {left} {head_y - 10} Q {cx - 4} {top - 14} {right} {head_y - 8} "
            f"L {right - 12} {head_y - 30} Q {cx - 12} {top + 6} {left + 12} {head_y - 26} Z",
            hair,
        )
    if subject == "producer":
        return path(
            f"M {left - 6} {head_y - 14} Q {cx} {top - 24} {right + 6} {head_y - 12} "
            f"L {right - 14} {head_y - 40} Q {cx} {top + 2} {left + 20} {head_y - 28} Z",
            hair,
        )
    if subject == "pilot":
        return path(
            f"M {left - 2} {head_y - 8} Q {cx} {top - 8} {right + 4} {head_y - 6} "
            f"L {right - 8} {head_y - 46} Q {cx + 4} {top - 10} {left + 16} {head_y - 38} Z",
            hair,
        )
    if subject == "maker":
        return path(
            f"M {left - 8} {head_y - 8} Q {cx - 12} {top - 18} {cx + 4} {top - 4} "
            f"Q {right + 8} {top - 24} {right + 2} {head_y - 6} "
            f"L {right - 18} {head_y - 24} Q {cx} {top + 8} {left + 18} {head_y - 22} Z",
            hair,
        )
    return path(
        f"M {left - 4} {head_y - 10} Q {cx} {top - 22} {right + 4} {head_y - 12} "
        f"L {right - 10} {head_y - 28} Q {cx} {top - 2} {left + 10} {head_y - 28} Z",
        hair,
    )


def add_female_hair(spec: AvatarSpec, cx: float, head_y: float, head_r: float, left: float, right: float, top: float) -> str:
    hair = spec.palette.base
    subject = spec.subject
    if subject == "reader":
        return path(
            f"M {left - 6} {head_y - 10} Q {cx} {top - 20} {right + 6} {head_y - 10} "
            f"L {right + 10} {head_y + 54} Q {cx} {head_y + 24} {left - 10} {head_y + 54} Z",
            hair,
        )
    if subject == "producer":
        return path(
            f"M {left - 8} {head_y - 8} Q {cx - 2} {top - 26} {right + 8} {head_y - 6} "
            f"L {right + 6} {head_y + 62} Q {cx + 28} {head_y + 28} {cx + 12} {head_y - 2} "
            f"Q {cx - 8} {head_y + 22} {left - 8} {head_y + 56} Z",
            hair,
        )
    if subject == "pilot":
        return path(
            f"M {left - 10} {head_y - 6} Q {cx} {top - 18} {right + 10} {head_y - 4} "
            f"L {right + 2} {head_y + 44} Q {cx + 10} {head_y + 22} {cx} {head_y + 8} "
            f"Q {cx - 16} {head_y + 26} {left - 4} {head_y + 48} Z",
            hair,
        )
    if subject == "maker":
        return path(
            f"M {left - 4} {head_y - 10} Q {cx} {top - 22} {right + 4} {head_y - 10} "
            f"L {right + 14} {head_y + 34} Q {cx + 34} {head_y + 46} {cx + 10} {head_y + 54} "
            f"Q {cx - 6} {head_y + 32} {left - 10} {head_y + 36} Z",
            hair,
        )
    return path(
        f"M {left - 10} {head_y - 4} Q {cx - 6} {top - 18} {cx + 10} {top - 2} "
        f"Q {right + 8} {top - 20} {right + 4} {head_y - 4} "
        f"L {right + 10} {head_y + 58} Q {cx} {head_y + 32} {left - 10} {head_y + 58} Z",
        hair,
    )


def human_accessory(spec: AvatarSpec, cx: float, head_y: float, head_r: float, shoulders_y: float, feminine: bool) -> str:
    accent = spec.palette.accent
    detail = spec.palette.detail
    line = spec.palette.line
    subject = spec.subject
    if subject == "reader":
        return (
            rect(cx - 40, head_y - 22, 30, 18, 9, "none", detail, 5)
            + rect(cx + 10, head_y - 22, 30, 18, 9, "none", detail, 5)
            + rect(cx - 8, head_y - 16, 16, 4, 2, detail)
        )
    if subject == "producer":
        return path(
            f"M {cx - 54} {head_y - 72} Q {cx} {head_y - 96} {cx + 54} {head_y - 72} "
            f"L {cx + 44} {head_y - 56} Q {cx} {head_y - 76} {cx - 44} {head_y - 56} Z",
            accent,
            line,
            4,
        )
    if subject == "pilot":
        return path(
            f"M {cx - 62} {head_y - 12} A 62 62 0 0 1 {cx + 62} {head_y - 12}",
            "none",
            accent,
            10,
        ) + circle(cx - 64, head_y + 4, 12, accent) + circle(cx + 64, head_y + 4, 12, accent)
    if subject == "maker":
        return rect(cx - 44, shoulders_y + 10, 88, 18, 9, accent)
    if feminine:
        return circle(cx - head_r - 6, head_y + 12, 5, accent) + circle(cx + head_r + 6, head_y + 12, 5, accent)
    return rect(cx - 8, head_y - 88, 16, 18, 8, accent) + circle(cx, head_y - 94, 10, detail, line, 3)


def render_human(spec: AvatarSpec, feminine: bool) -> str:
    width, height = avatar_dimensions(spec)
    cx = width / 2
    head_shift = (-16, 0, 10, -8, 6)[spec.variant % 5]
    if spec.aspect == "wide":
        head_shift += (-22, -8, 8, 18, 0)[spec.variant % 5]
    cx += head_shift
    head_r = 66 if spec.aspect == "square" else 58
    head_y = 104 if spec.aspect == "square" else 102
    shoulders_y = head_y + head_r + 24
    torso_w = 162 if spec.aspect == "square" else 232
    torso_h = 110 if spec.aspect == "square" else 118
    shoulder_l = cx - torso_w / 2
    shoulder_r = cx + torso_w / 2
    left = cx - head_r
    right = cx + head_r
    top = head_y - head_r

    torso = path(
        f"M {shoulder_l} {shoulders_y + 10} Q {cx - 86} {shoulders_y - 10} {cx - 34} {shoulders_y - 10} "
        f"Q {cx} {shoulders_y + 10} {cx + 34} {shoulders_y - 10} "
        f"Q {cx + 86} {shoulders_y - 10} {shoulder_r} {shoulders_y + 10} "
        f"L {shoulder_r - 12} {shoulders_y + torso_h} "
        f"Q {cx} {shoulders_y + torso_h - 14} {shoulder_l + 12} {shoulders_y + torso_h} Z",
        spec.palette.secondary,
    )
    neck = rect(cx - 18, head_y + head_r - 6, 36, 28, 14, spec.palette.skin)
    face = circle(cx, head_y, head_r, spec.palette.skin)
    shadow = path(
        f"M {cx - 60} {head_y + 22} Q {cx - 8} {head_y + 12} {cx + 40} {head_y + 34} "
        f"L {cx + 20} {head_y + 66} Q {cx - 24} {head_y + 54} {cx - 52} {head_y + 38} Z",
        "#FFFFFF12",
    )

    eyes_y = head_y - 10
    eyes = circle(cx - 20, eyes_y, 4.5, LINE_COLOR) + circle(cx + 20, eyes_y, 4.5, LINE_COLOR)
    brows = (
        path(f"M {cx - 34} {eyes_y - 14} Q {cx - 20} {eyes_y - 22} {cx - 6} {eyes_y - 14}", "none", LINE_COLOR, 4)
        + path(f"M {cx + 6} {eyes_y - 14} Q {cx + 20} {eyes_y - 22} {cx + 34} {eyes_y - 14}", "none", LINE_COLOR, 4)
    )
    mouth = path(
        f"M {cx - 18} {head_y + 26} Q {cx} {head_y + 38} {cx + 18} {head_y + 26}",
        "none",
        "#8A4A42",
        4,
    )

    hair = add_female_hair(spec, cx, head_y, head_r, left, right, top) if feminine else add_human_hair(spec, cx, head_y, head_r, left, right, top)
    accessory = human_accessory(spec, cx, head_y, head_r, shoulders_y, feminine)

    return svg_document(
        width,
        height,
        "".join([torso, neck, shadow, face, hair, brows, eyes, mouth, accessory]),
    )


def character_face(cx: float, cy: float, palette: AvatarPalette, mood: int) -> str:
    eyes = circle(cx - 20, cy - 8, 6, palette.line) + circle(cx + 20, cy - 8, 6, palette.line)
    if mood == 0:
        mouth = rect(cx - 18, cy + 20, 36, 10, 5, palette.accent)
    elif mood == 1:
        mouth = path(f"M {cx - 18} {cy + 24} Q {cx} {cy + 38} {cx + 18} {cy + 24}", "none", palette.line, 5)
    elif mood == 2:
        mouth = circle(cx, cy + 24, 8, palette.accent)
    else:
        mouth = path(f"M {cx - 20} {cy + 26} Q {cx} {cy + 12} {cx + 20} {cy + 26}", "none", palette.accent, 5)
    return eyes + mouth


def render_character(spec: AvatarSpec) -> str:
    width, height = avatar_dimensions(spec)
    cx = width / 2
    if spec.aspect == "wide":
        cx += (-24, 8, -10, 18, 0)[spec.variant % 5]
    cy = 126 if spec.aspect == "square" else 122
    body_w = 162 if spec.aspect == "square" else 230
    body_h = 156 if spec.aspect == "square" else 150
    palette = spec.palette
    subject = spec.subject

    if subject == "bot":
        shell = rect(cx - body_w / 2, cy - body_h / 2, body_w, body_h, 42, palette.base, palette.line, 6)
        panel = rect(cx - body_w / 2 + 18, cy - body_h / 2 + 18, body_w - 36, body_h - 54, 28, palette.secondary)
        antenna = rect(cx - 8, cy - body_h / 2 - 28, 16, 32, 8, palette.line) + circle(cx, cy - body_h / 2 - 34, 13, palette.accent)
        details = rect(cx - 40, cy + 36, 80, 16, 8, palette.detail)
        face = character_face(cx, cy - 8, palette, 0)
        return svg_document(width, height, "".join([shell, panel, antenna, details, face]))

    if subject == "sprite":
        body = path(
            f"M {cx - 72} {cy + 12} Q {cx - 78} {cy - 72} {cx} {cy - 74} "
            f"Q {cx + 82} {cy - 72} {cx + 76} {cy + 12} "
            f"Q {cx + 48} {cy + 74} {cx} {cy + 74} Q {cx - 48} {cy + 74} {cx - 72} {cy + 12} Z",
            palette.base,
        )
        belly = circle(cx, cy + 10, 46, palette.secondary)
        sparkle = path(
            f"M {cx - 8} {cy - 90} L {cx} {cy - 66} L {cx + 8} {cy - 90} L {cx + 32} {cy - 98} "
            f"L {cx + 14} {cy - 54} L {cx + 28} {cy - 26} L {cx} {cy - 44} L {cx - 28} {cy - 26} "
            f"L {cx - 14} {cy - 54} L {cx - 32} {cy - 98} Z",
            palette.accent,
        )
        face = character_face(cx, cy - 10, palette, 1)
        return svg_document(width, height, "".join([body, belly, sparkle, face]))

    if subject == "ghost":
        body = path(
            f"M {cx - 74} {cy + 54} L {cx - 74} {cy - 8} Q {cx - 70} {cy - 78} {cx} {cy - 84} "
            f"Q {cx + 70} {cy - 78} {cx + 74} {cy - 8} L {cx + 74} {cy + 54} "
            f"Q {cx + 56} {cy + 42} {cx + 40} {cy + 56} Q {cx + 18} {cy + 40} {cx} {cy + 58} "
            f"Q {cx - 20} {cy + 40} {cx - 42} {cy + 56} Q {cx - 58} {cy + 40} {cx - 74} {cy + 54} Z",
            palette.base,
        )
        face = character_face(cx, cy - 8, palette, 2)
        blush = circle(cx - 44, cy + 12, 10, "#FFFFFF30") + circle(cx + 44, cy + 12, 10, "#FFFFFF30")
        return svg_document(width, height, "".join([body, blush, face]))

    if subject == "star":
        body = path(
            f"M {cx} {cy - 92} L {cx + 26} {cy - 26} L {cx + 92} {cy - 12} L {cx + 42} {cy + 28} "
            f"L {cx + 56} {cy + 94} L {cx} {cy + 56} L {cx - 56} {cy + 94} L {cx - 42} {cy + 28} "
            f"L {cx - 92} {cy - 12} L {cx - 26} {cy - 26} Z",
            palette.base,
        )
        belly = circle(cx, cy + 8, 38, palette.secondary)
        face = character_face(cx, cy - 2, palette, 3)
        return svg_document(width, height, "".join([body, belly, face]))

    if subject == "jelly":
        body = path(
            f"M {cx - 86} {cy + 36} Q {cx - 82} {cy - 74} {cx} {cy - 78} "
            f"Q {cx + 82} {cy - 74} {cx + 86} {cy + 36} "
            f"Q {cx + 68} {cy + 16} {cx + 38} {cy + 38} Q {cx + 14} {cy + 20} {cx} {cy + 46} "
            f"Q {cx - 20} {cy + 22} {cx - 42} {cy + 38} Q {cx - 70} {cy + 18} {cx - 86} {cy + 36} Z",
            palette.base,
        )
        shine = path(
            f"M {cx - 42} {cy - 22} Q {cx - 22} {cy - 56} {cx - 2} {cy - 34}",
            "none",
            "#FFFFFF66",
            10,
        )
        face = character_face(cx, cy - 10, palette, 1)
        return svg_document(width, height, "".join([body, shine, face]))

    if subject == "comet":
        tail = path(
            f"M {cx - 118} {cy + 24} Q {cx - 64} {cy - 6} {cx - 26} {cy - 12} "
            f"Q {cx - 70} {cy + 34} {cx - 112} {cy + 54} Z",
            palette.detail,
        )
        body = circle(cx + 12, cy - 4, 74, palette.base)
        ring = path(
            f"M {cx - 60} {cy + 16} Q {cx + 14} {cy + 52} {cx + 90} {cy + 14}",
            "none",
            palette.accent,
            14,
        )
        face = character_face(cx + 12, cy - 6, palette, 0)
        return svg_document(width, height, "".join([tail, body, ring, face]))

    if subject == "sprout":
        pot = rect(cx - 62, cy + 24, 124, 44, 22, palette.base, palette.line, 6)
        stem = rect(cx - 12, cy - 28, 24, 60, 12, palette.detail)
        left_leaf = path(
            f"M {cx - 8} {cy - 10} Q {cx - 78} {cy - 56} {cx - 18} {cy - 96} Q {cx + 8} {cy - 46} {cx - 8} {cy - 10} Z",
            palette.secondary,
        )
        right_leaf = path(
            f"M {cx + 8} {cy - 10} Q {cx + 78} {cy - 56} {cx + 18} {cy - 96} Q {cx - 8} {cy - 46} {cx + 8} {cy - 10} Z",
            palette.secondary,
        )
        face = character_face(cx, cy + 46, palette, 3)
        return svg_document(width, height, "".join([pot, stem, left_leaf, right_leaf, face]))

    body = rect(cx - body_w / 2, cy - body_h / 2, body_w, body_h, 36, palette.base, palette.line, 6)
    detail = rect(cx - body_w / 2 + 16, cy - body_h / 2 + 16, body_w - 32, body_h - 32, 26, palette.secondary)
    star = path(
        f"M {cx} {cy - 40} L {cx + 10} {cy - 14} L {cx + 38} {cy - 12} L {cx + 18} {cy + 6} "
        f"L {cx + 24} {cy + 34} L {cx} {cy + 18} L {cx - 24} {cy + 34} L {cx - 18} {cy + 6} "
        f"L {cx - 38} {cy - 12} L {cx - 10} {cy - 14} Z",
        palette.accent,
    )
    face = character_face(cx, cy + 36, palette, 2)
    return svg_document(width, height, "".join([body, detail, star, face]))


def animal_ears(subject: str, cx: float, cy: float, palette: AvatarPalette) -> str:
    fur = palette.base
    detail = palette.secondary
    if subject in {"cat", "fox"}:
        return (
            path(f"M {cx - 44} {cy - 22} L {cx - 78} {cy - 88} L {cx - 18} {cy - 72} Z", fur)
            + path(f"M {cx + 44} {cy - 22} L {cx + 78} {cy - 88} L {cx + 18} {cy - 72} Z", fur)
            + path(f"M {cx - 44} {cy - 36} L {cx - 66} {cy - 74} L {cx - 32} {cy - 62} Z", detail)
            + path(f"M {cx + 44} {cy - 36} L {cx + 66} {cy - 74} L {cx + 32} {cy - 62} Z", detail)
        )
    if subject in {"rabbit", "owl"}:
        return (
            rect(cx - 64, cy - 96, 24, 72, 12, fur) +
            rect(cx + 40, cy - 96, 24, 72, 12, fur) +
            rect(cx - 58, cy - 88, 12, 54, 6, detail) +
            rect(cx + 46, cy - 88, 12, 54, 6, detail)
        )
    if subject in {"bear", "frog"}:
        return circle(cx - 56, cy - 58, 26, fur) + circle(cx + 56, cy - 58, 26, fur) + circle(cx - 56, cy - 58, 12, detail) + circle(cx + 56, cy - 58, 12, detail)
    return (
        path(f"M {cx - 50} {cy - 26} Q {cx - 72} {cy - 98} {cx - 12} {cy - 86} Z", fur)
        + path(f"M {cx + 50} {cy - 26} Q {cx + 72} {cy - 98} {cx + 12} {cy - 86} Z", fur)
    )


def render_animal(spec: AvatarSpec) -> str:
    width, height = avatar_dimensions(spec)
    cx = width / 2
    if spec.aspect == "wide":
        cx += (-24, 10, -4, 18, 0)[spec.variant % 5]
    cy = 130 if spec.aspect == "square" else 122
    head_r = 72 if spec.aspect == "square" else 66
    palette = spec.palette
    subject = spec.subject

    head = circle(cx, cy, head_r, palette.base)
    cheeks = circle(cx - 54, cy + 8, 14, "#FFFFFF22") + circle(cx + 54, cy + 8, 14, "#FFFFFF22")
    muzzle = ellipse(cx, cy + 28, 42, 28, palette.secondary)
    nose = circle(cx, cy + 18, 10, palette.accent)
    mouth = path(f"M {cx - 18} {cy + 38} Q {cx} {cy + 56} {cx + 18} {cy + 38}", "none", "#7C3F35", 5)
    eyes = circle(cx - 22, cy - 4, 6, LINE_COLOR) + circle(cx + 22, cy - 4, 6, LINE_COLOR)
    ears = animal_ears(subject, cx, cy, palette)

    extras = ""
    if subject == "dog":
        extras = rect(cx - 76, cy - 26, 20, 76, 10, palette.base) + rect(cx + 56, cy - 26, 20, 76, 10, palette.base)
    elif subject == "frog":
        extras = circle(cx - 40, cy - 54, 18, palette.secondary, LINE_COLOR, 4) + circle(cx + 40, cy - 54, 18, palette.secondary, LINE_COLOR, 4)
    elif subject == "otter":
        extras = rect(cx - 58, cy + 76, 116, 36, 18, palette.detail)
    elif subject == "owl":
        extras = circle(cx - 26, cy - 6, 22, palette.secondary, LINE_COLOR, 5) + circle(cx + 26, cy - 6, 22, palette.secondary, LINE_COLOR, 5)

    return svg_document(width, height, "".join([ears, head, cheeks, muzzle, nose, mouth, eyes, extras]))


def ellipse(cx: float, cy: float, rx: float, ry: float, fill: str, stroke: str | None = None, stroke_width: float = 0) -> str:
    stroke_attr = f' stroke="{stroke}" stroke-width="{stroke_width}"' if stroke else ""
    return f'<ellipse cx="{cx:.1f}" cy="{cy:.1f}" rx="{rx:.1f}" ry="{ry:.1f}" fill="{fill}"{stroke_attr}/>'


def pixel_art_rows(spec: AvatarSpec) -> tuple[list[str], dict[str, str]]:
    if spec.category == "male":
        if spec.aspect == "square":
            rows = [
                "................",
                ".....bbbbbb.....",
                "....bbbbbbbb....",
                "...bbssssssbb...",
                "...bssssssssb...",
                "..bssllllllssb..",
                "..bsleeeeelssb..",
                "..bsleeeeelssb..",
                "..bsslAAsslssb..",
                "..bssssssssssb..",
                "..bbssssssssbb..",
                "...boooooooo...",
                "..oooooooooooo..",
                ".oooooooooooooo.",
                ".oooooo..oooooo.",
                "................",
            ]
        else:
            rows = [
                "................................",
                "..........bbbbbbbb..............",
                ".........bbbbbbbbbb.............",
                "........bbssssssssbb............",
                "........bssssssssssb............",
                ".......bsslllleeellssb..........",
                ".......bssleeeeeeelssb..........",
                ".......bssssAAAAssssb..........",
                ".......bbssssssssssbb..........",
                "......ooooobbbbbbbooooo........",
                ".....ooooooooooooooooooo.......",
                "....ooooooooooooooooooooo......",
                "...oooooooooo....ooooooooo.....",
                "..oooooooooo......oooooooo.....",
                "................................",
                "................................",
            ]
    elif spec.category == "female":
        if spec.aspect == "square":
            rows = [
                "................",
                "....hhhhhhhh....",
                "...hhhhhhhhhh...",
                "..hhsssssssshh..",
                "..hssssssssssh..",
                ".hhssleeeelsshh.",
                ".hhssleeeelsshh.",
                ".hhsssAaaAssshh.",
                ".hhsssssssssshh.",
                "..hhsssssssshh..",
                "...hooooooooh...",
                "..oooooooooooo..",
                ".oooooooooooooo.",
                ".ooooooo..ooooo.",
                ".....a......a...",
                "................",
            ]
        else:
            rows = [
                "................................",
                ".........hhhhhhhhhh.............",
                "........hhhhhhhhhhhh............",
                ".......hhsssssssssshh...........",
                ".......hssssssssssssh...........",
                "......hhssleeeeeelsshh..........",
                "......hhssleeeeeelsshh..........",
                "......hhsssAaaaaAssshh..........",
                "......hhsssssssssssshh..........",
                ".......hhoooooooohhh...........",
                "......oooooooooooooooo.........",
                ".....oooooooooooooooooo........",
                "....oooooooo....oooooooo.......",
                "...oooooooo......oooooooo......",
                "......a..............a.........",
                "................................",
            ]
    elif spec.category == "character":
        if spec.aspect == "square":
            rows = [
                "................",
                "......cccc......",
                "....cccccccc....",
                "...ccCCCCCCCCc...",
                "..ccCCeeCCeeCC..",
                "..cCCeeeeeeeeCc.",
                "..cCCeeAAAAeeCc.",
                "..cCCeeeeeeeeCc.",
                "..ccCCeeeeeeCC..",
                "...ccCCCCCCCC...",
                "....ccddddcc....",
                "...cddddddddc...",
                "..cddddddddddc..",
                "...cdd....ddc...",
                "................",
                "................",
            ]
        else:
            rows = [
                "................................",
                "..........cccccccc..............",
                "........ccccCCCCcccc............",
                ".......ccCCeeeeeeCCcc...........",
                "......ccCCeeCCCCeeCCcc..........",
                "......cCCeeeeeeeeeeCCc..........",
                "......cCCeeAAaaAAeeCCc..........",
                "......ccCCeeeeeeeeCCcc..........",
                ".......ccCCCCCCCCCCcc...........",
                ".....ddddddccccccdddddd.........",
                "....dddddddddddddddddddd........",
                "...dddddddddddddddddddddd.......",
                "....ddddddd....ddddddddd........",
                ".....ddddd......ddddd...........",
                "................................",
                "................................",
            ]
    else:
        if spec.aspect == "square":
            rows = [
                "................",
                "....ffff..ffff..",
                "...fffff..fffff..",
                "..ffggggggggggff.",
                "..fgggFFFFFgggf..",
                ".fggFFeeeeeFFggf.",
                ".fggFeeeAeeeFggf.",
                ".fggFeeeeeeeFggf.",
                "..fggFFgggFFggf..",
                "..ffgggggggggff..",
                "...ffgggmmggff...",
                "..ooogggggggooo..",
                ".ooooogggggooooo.",
                "..ooo......ooo...",
                "................",
                "................",
            ]
        else:
            rows = [
                "................................",
                "......fffff......fffff..........",
                ".....ffffff......ffffff.........",
                "....ffggggggggggggggggff........",
                "...ffgggFFFFggggFFFFgggff.......",
                "...fggFFeeeeFFFFeeeeFFggf.......",
                "..fggFFeeeAeeeeeeAeeeFFggf......",
                "..fggFFeeeeeeeeeeeeeeFFggf......",
                "...fgggFFggggggggggFFgggf.......",
                "....ffgggggmmmmmmgggggff........",
                "...oooooggggggggggggooooo.......",
                "..oooooooggggggggggooooooo......",
                "...oooooo....gg....oooooo.......",
                "....oooo...... ....oooo........",
                "................................",
                "................................",
            ]

    target_width = 16 if spec.aspect == "square" else 32
    normalized_rows = [row.replace(" ", ".")[:target_width] for row in rows]

    palette = {
        ".": "transparent",
        "b": spec.palette.base,
        "h": spec.palette.base,
        "s": spec.palette.skin,
        "o": spec.palette.secondary,
        "l": spec.palette.line,
        "e": spec.palette.detail,
        "A": spec.palette.accent,
        "a": spec.palette.accent,
        "c": spec.palette.base,
        "C": spec.palette.secondary,
        "d": spec.palette.detail,
        "f": spec.palette.base,
        "g": spec.palette.secondary,
        "F": spec.palette.detail,
        "m": spec.palette.accent,
    }
    return [row.ljust(target_width, ".") for row in normalized_rows], palette


def render_pixel_avatar(spec: AvatarSpec) -> str:
    rows, palette = pixel_art_rows(spec)
    pixel_size = 16 if spec.aspect == "square" else 14
    width = len(rows[0]) * pixel_size
    height = len(rows) * pixel_size
    fragments: list[str] = []
    for row_index, row in enumerate(rows):
        for col_index, cell in enumerate(row):
            fill = palette.get(cell, "transparent")
            if fill == "transparent":
                continue
            fragments.append(
                rect(col_index * pixel_size, row_index * pixel_size, pixel_size, pixel_size, 0, fill)
            )
    return svg_document(width, height, "".join(fragments))


def render_avatar(spec: AvatarSpec) -> str:
    if spec.render_style == "pixel":
        return render_pixel_avatar(spec)
    if spec.category == "male":
        return render_human(spec, feminine=False)
    if spec.category == "female":
        return render_human(spec, feminine=True)
    if spec.category == "character":
        return render_character(spec)
    return render_animal(spec)


def render_png(svg_path: Path, destination_path: Path, size: int) -> None:
    with tempfile.TemporaryDirectory() as temp_dir:
        subprocess.run(
            ["qlmanage", "-t", "-s", str(size), "-o", temp_dir, str(svg_path)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        rendered_path = Path(temp_dir) / f"{svg_path.name}.png"
        if not rendered_path.exists():
            raise FileNotFoundError(f"Expected rendered PNG for {svg_path.name}")
        shutil.copyfile(rendered_path, destination_path)


def clear_generated_assets() -> None:
    for directory in (SVG_DIR, PNG_DIR, PREVIEW_DIR):
        directory.mkdir(parents=True, exist_ok=True)
    for pattern in ("speaker_avatar_*.svg", "speaker_avatar_*.png"):
        for file_path in SVG_DIR.glob(pattern):
            file_path.unlink()
        for file_path in PNG_DIR.glob(pattern):
            file_path.unlink()
    for file_path in PREVIEW_DIR.glob("avatar_catalog_sheet.*"):
        file_path.unlink()
    sheet_svg = SHEET_DIR / "avatar_catalog_sheet.svg"
    if sheet_svg.exists():
        sheet_svg.unlink()


def generate_assets() -> list[AvatarSpec]:
    clear_generated_assets()
    specs = build_specs()
    for spec in specs:
        width, _ = avatar_dimensions(spec)
        svg_path = SVG_DIR / f"speaker_avatar_{spec.identifier}.svg"
        png_path = PNG_DIR / f"speaker_avatar_{spec.identifier}.png"
        svg_path.write_text(render_avatar(spec), encoding="utf-8")
        render_png(svg_path, png_path, width)
    return specs


def generate_preview_sheet(specs: list[AvatarSpec]) -> None:
    sheet_svg_path = SHEET_DIR / "avatar_catalog_sheet.svg"
    preview_png_path = PREVIEW_DIR / "avatar_catalog_sheet.png"
    card_w = 220
    card_h = 176
    gap = 20
    cols = 4
    rows = math.ceil(len(specs) / cols)
    width = cols * card_w + (cols + 1) * gap
    height = rows * card_h + (rows + 1) * gap + 44
    fragments = [
        rect(0, 0, width, height, 28, PREVIEW_BOARD),
        '<text x="24" y="34" font-family="Helvetica, Arial, sans-serif" font-size="20" font-weight="700" fill="#F7FAFC">Taption Built-in Avatar Pack</text>',
        '<text x="24" y="58" font-family="Helvetica, Arial, sans-serif" font-size="12" fill="#8EA7C0">transparent cutout avatars · pixel art 2 per category · 1:1 / 2:1 mixed</text>',
    ]
    for index, spec in enumerate(specs):
        row = index // cols
        col = index % cols
        x = gap + col * (card_w + gap)
        y = 72 + gap + row * (card_h + gap)
        svg_path = (SVG_DIR / f"speaker_avatar_{spec.identifier}.svg").resolve().as_uri()
        fragments.extend(
            [
                rect(x, y, card_w, card_h, 18, PREVIEW_CARD, PREVIEW_STROKE, 1),
                f'<image x="{x + 10}" y="{y + 10}" width="{card_w - 20}" height="96" href="{svg_path}" preserveAspectRatio="xMidYMid meet"/>',
                f'<text x="{x + 14}" y="{y + 126}" font-family="Helvetica, Arial, sans-serif" font-size="12" font-weight="700" fill="#F8FAFC">{spec.label}</text>',
                f'<text x="{x + 14}" y="{y + 146}" font-family="Helvetica, Arial, sans-serif" font-size="11" fill="{PREVIEW_SUBTITLE}">{spec.category.title()} / {"1:1" if spec.aspect == "square" else "2:1"}</text>',
                f'<text x="{x + 14}" y="{y + 162}" font-family="Helvetica, Arial, sans-serif" font-size="11" fill="{PREVIEW_SUBTITLE}">{spec.render_style.title()} / {spec.subject.title()}</text>',
            ]
        )
    sheet_svg = svg_document(width, height, "".join(fragments))
    sheet_svg_path.write_text(sheet_svg, encoding="utf-8")
    render_png(sheet_svg_path, preview_png_path, width)


def main() -> None:
    specs = generate_assets()
    generate_preview_sheet(specs)
    print(f"Generated {len(specs)} avatars in {SVG_DIR}")
    print(f"Generated PNG assets in {PNG_DIR}")
    print(f"Preview sheet: {PREVIEW_DIR / 'avatar_catalog_sheet.png'}")


if __name__ == "__main__":
    main()
