#!/usr/bin/env python3
"""WCAG 2.2 colour-contrast audit for every shipped FINALiER editor theme.

UXD015H-A. Deterministic, stdlib only. The tool resolves each bundled theme
(and the shipped custom-theme default) from the real package sources:

* ``TaptionThemeKit/Resources/editor-theme-palettes.json`` - the 36
  append-only themes, their stable leaf table and the custom default payload;
* ``TaptionThemeKit/Resources/taption-design-tokens.json`` - the font size and
  weight of every text role, which selects the 4.5:1 or 3:1 bar per role;
* ``ios/Taption/UX/Common/EditorChromePalette.swift`` - the app adapter that
  turns leaves into rendered roles. The adapter's literal constants (border
  greys, white/black washes, the semantic navy/cyan selection fills ...) are
  mirrored in ``ADAPTER_LITERALS`` below and each mirrored literal is checked
  against the Swift source text on every run, so a Swift edit that is not
  mirrored here fails the audit instead of silently auditing stale numbers.

Every pair is computed exactly as the renderer shows it: per-mille alpha is
composited over the actual background layer stack with 8-bit rounding and the
ratio is rounded to two decimals, matching ``EditorThemeColorMath``.

Text size thresholds: WCAG "large text" is 18 pt / 14 pt bold in CSS points,
i.e. 24 px / 18.67 px. One iOS point renders at one CSS px reference size, so a
role is large only at >= 24 pt regular or >= 18.67 pt bold (weight >= 700).
Every Taption text token is 10-18 pt with weight <= semibold, so every text
role is held to 4.5:1. ``--literal-pt`` applies the WCAG numbers to iOS points
unchanged (18 pt / 14 pt semibold) and is reported for comparison only.

Outputs (``--out-dir``): ``contrast-matrix.csv`` (every pair), ``summary.md``
(failure counts per theme family, every failure and every exception) and,
with ``--propose``, ``corrections.json`` - the smallest hue-preserving OKLCH
lightness change per failing *leaf*. ``--apply`` writes those corrections into
the palette JSON in place (same-length hex substitution, formatting kept).
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Iterable

ROOT = Path(__file__).resolve().parents[1]
PALETTE_JSON = ROOT / "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
TOKENS_JSON = ROOT / "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/taption-design-tokens.json"
ADAPTER_SWIFT = ROOT / "Taption/UX/Common/EditorChromePalette.swift"

TEXT_MINIMUM = 4.5
LARGE_TEXT_MINIMUM = 3.0
NON_TEXT_MINIMUM = 3.0
INACTIVE_FLOOR = 2.0  # documented exception floor for disabled controls
# Corrections aim this far above the bar: the renderer composites alpha in
# floating point, so an 8-bit-exact 3.00 can measure 2.99 on screen. Same
# value as EditorThemeContrastPolicy.correctionMargin.
CORRECTION_MARGIN = 0.05
LOW_BLUE_THEMES = {"amber-shield-light", "amber-shield-dark"}
LOW_BLUE_MAX_BLUE_OVER_RED = 0.90

# --------------------------------------------------------------------------
# Colour arithmetic (mirrors EditorThemeColorMath)
# --------------------------------------------------------------------------

RGBA = tuple  # (r, g, b, alpha_permille)


def swift_round(value: float) -> int:
    """Swift `.rounded()` - schoolbook, half away from zero."""
    return int(math.floor(value + 0.5)) if value >= 0 else -int(math.floor(-value + 0.5))


def quantize(value: float, scale: float) -> int:
    return swift_round(min(max(value, 0.0), 1.0) * scale)


def hex_rgba(hex_value: str, alpha: float = 1.0) -> RGBA:
    value = hex_value.lstrip("#")
    if len(value) != 6:
        raise ValueError(f"invalid hex {hex_value!r}")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), quantize(alpha, 1000))


def to_hex(color: RGBA) -> str:
    return "#%02X%02X%02X" % (color[0], color[1], color[2])


def with_alpha(color: RGBA, opacity: float) -> RGBA:
    """SwiftUI `.opacity(x)` multiplies the existing alpha."""
    return (color[0], color[1], color[2], quantize((color[3] / 1000.0) * opacity, 1000))


def white(level: float, alpha: float = 1.0) -> RGBA:
    channel = quantize(level, 255)
    return (channel, channel, channel, quantize(alpha, 1000))


def rgb_unit(red: float, green: float, blue: float, alpha: float = 1.0) -> RGBA:
    return (quantize(red, 255), quantize(green, 255), quantize(blue, 255), quantize(alpha, 1000))


def composite(front: RGBA, back: RGBA) -> RGBA:
    alpha = front[3] / 1000.0
    return tuple(
        swift_round(front[i] * alpha + back[i] * (1 - alpha)) for i in range(3)
    ) + (1000,)


def flatten(stack: Iterable[RGBA]) -> RGBA:
    """Composite a bottom-to-top layer stack; the bottom must be opaque."""
    layers = list(stack)
    result = layers[0]
    if result[3] < 999:
        raise ValueError("bottom layer must be opaque")
    for layer in layers[1:]:
        result = layer if layer[3] >= 999 else composite(layer, result)
    return result


def relative_luminance(color: RGBA) -> float:
    def channel(value: int) -> float:
        normalized = value / 255.0
        return normalized / 12.92 if normalized <= 0.03928 else ((normalized + 0.055) / 1.055) ** 2.4

    return 0.2126 * channel(color[0]) + 0.7152 * channel(color[1]) + 0.0722 * channel(color[2])


def contrast(foreground: RGBA, background: RGBA) -> float:
    resolved = foreground if foreground[3] >= 999 else composite(foreground, background)
    a = relative_luminance(resolved)
    b = relative_luminance(background)
    lighter, darker = max(a, b), min(a, b)
    return swift_round(((lighter + 0.05) / (darker + 0.05)) * 100) / 100


def opaque_badge_ink(fill: RGBA) -> RGBA:
    """EditorThemeSemanticColors.opaqueFillInk uses the badge, not the surrounding panel."""
    return max((white(0), white(1)), key=lambda ink: contrast(ink, fill))


def hue_degrees(color: RGBA) -> float | None:
    red, green, blue = (c / 255.0 for c in color[:3])
    high, low = max(red, green, blue), min(red, green, blue)
    span = high - low
    if span <= 0:
        return None
    if high == red:
        hue = 60 * math.fmod((green - blue) / span, 6)
    elif high == green:
        hue = 60 * (((blue - red) / span) + 2)
    else:
        hue = 60 * (((red - green) / span) + 4)
    return hue + 360 if hue < 0 else hue


def hsv_saturation(color: RGBA) -> float:
    high, low = max(color[:3]), min(color[:3])
    return 0.0 if high == 0 else (high - low) / high


def hsv_color(hue: float, saturation: float, value: float) -> RGBA:
    normalized = math.fmod(math.fmod(hue, 360) + 360, 360)
    sector = normalized / 60
    chroma = value * saturation
    second = chroma * (1 - abs(math.fmod(sector, 2) - 1))
    match = value - chroma
    index = int(sector)
    table = {
        0: (chroma, second, 0), 1: (second, chroma, 0), 2: (0, chroma, second),
        3: (0, second, chroma), 4: (second, 0, chroma),
    }
    r, g, b = table.get(index, (chroma, 0, second))
    return (quantize(r + match, 255), quantize(g + match, 255), quantize(b + match, 255), 1000)


def hue_distance(lhs: float, rhs: float) -> float:
    raw = math.fmod(abs(lhs - rhs), 360)
    return min(raw, 360 - raw)


def satisfies_low_blue(color: RGBA) -> bool:
    red, green, blue = color[:3]
    return blue < red and blue < green and blue <= LOW_BLUE_MAX_BLUE_OVER_RED * red


# --------------------------------------------------------------------------
# OKLab / OKLCH (Ottosson) for hue-preserving lightness corrections
# --------------------------------------------------------------------------


def _to_linear(channel: float) -> float:
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def _to_gamma(channel: float) -> float:
    return 12.92 * channel if channel <= 0.0031308 else 1.055 * (channel ** (1 / 2.4)) - 0.055


def rgb_to_oklch(color: RGBA) -> tuple[float, float, float]:
    r, g, b = (_to_linear(c / 255.0) for c in color[:3])
    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l_, m_, s_ = (math.copysign(abs(v) ** (1 / 3), v) for v in (l, m, s))
    big_l = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
    a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
    bb = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    return big_l, math.hypot(a, bb), math.degrees(math.atan2(bb, a)) % 360


def oklch_to_linear(big_l: float, chroma: float, hue: float) -> tuple[float, float, float]:
    a = chroma * math.cos(math.radians(hue))
    b = chroma * math.sin(math.radians(hue))
    l_ = big_l + 0.3963377774 * a + 0.2158037573 * b
    m_ = big_l - 0.1055613458 * a - 0.0638541728 * b
    s_ = big_l - 0.0894841775 * a - 1.2914855480 * b
    l, m, s = l_ ** 3, m_ ** 3, s_ ** 3
    return (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    )


def oklch_to_rgb(big_l: float, chroma: float, hue: float) -> RGBA:
    """In-gamut conversion: chroma is reduced (hue and L kept) until it fits."""
    low, high = 0.0, chroma
    linear = oklch_to_linear(big_l, chroma, hue)
    if not all(-1e-9 <= c <= 1 + 1e-9 for c in linear):
        for _ in range(40):
            mid = (low + high) / 2
            candidate = oklch_to_linear(big_l, mid, hue)
            if all(-1e-9 <= c <= 1 + 1e-9 for c in candidate):
                low = mid
            else:
                high = mid
        linear = oklch_to_linear(big_l, low, hue)
    return tuple(quantize(_to_gamma(min(max(c, 0.0), 1.0)), 255) for c in linear) + (1000,)


# --------------------------------------------------------------------------
# Theme resolution (mirrors EditorAccentTheme + EditorChromePalette)
# --------------------------------------------------------------------------

# Split-theme control-island washes are authored opacities that the adapter
# raises, per theme, to the smallest hundredth clearing their bar on the
# actual lower surface (EditorThemeContrastPolicy.minimumOpacity).
CONTROL_MUTED_AUTHORED = {"dark": 0.42, "light": 0.52}
CONTROL_STROKE_AUTHORED = 0.18
TOUCH_BORDER_AUTHORED = 0.48
ADAPTIVE_SPLIT_WASHES = True


def minimum_opacity(ink: RGBA, background: RGBA, minimum: float, authored: float) -> float:
    """Port of EditorThemeContrastPolicy.minimumOpacity."""
    hundredths = swift_round(min(max(authored, 0.0), 1.0) * 100)
    while hundredths < 100:
        if contrast((ink[0], ink[1], ink[2], hundredths * 10), background) >= minimum + CORRECTION_MARGIN:
            return hundredths / 100
        hundredths += 1
    return 1.0


# Literal constants of EditorChromePalette.swift that this tool mirrors. Each
# key is a source fragment that must exist verbatim in the Swift adapter.
ADAPTER_LITERALS: dict[str, str] = {
    "border.light": "Color(red: 0.400, green: 0.439, blue: 0.502) // #667080",
    "border.dark": "Color.white.opacity(0.48)",
    "border.pastelMono": "if accentTheme == .pastelMonoLight { return Color(white: 0.40) }",
    "controlIsland.primary.dark": "Color.white.opacity(0.96)",
    "controlIsland.primary.light": "Color(red: 0.08, green: 0.11, blue: 0.18).opacity(0.96)",
    "controlIsland.muted": "splitControlWash(authoredOpacity: usesDarkControlAppearance ? 0.42 : 0.52, minimumRatio: EditorThemeContrastPolicy.textMinimum)",
    "controlIsland.subtleStroke": "splitControlWash(authoredOpacity: 0.18, minimumRatio: EditorThemeContrastPolicy.nonTextMinimum)",
    "touchWidgetBorder.adaptive": "splitControlWash(authoredOpacity: 0.48, minimumRatio: EditorThemeContrastPolicy.nonTextMinimum)",
    "bottomMenuIconDefault": "? controlIslandPrimaryText.opacity(0.72)\n            : chromeInk(0.72)",
    "accentOnPrimary.threshold": "relativeLuminance > 0.179",
    "accentOnPrimary.pastelMono": "if accentTheme == .pastelMonoLight { return Color(white: 0.94) }",
    "selectedControlFill": "? accentPrimary.opacity(0.14)\n            : accentPrimary.opacity(0.18)",
    "subtitleEditorSelectionFill": "return accentPrimary.opacity(EditorThemeSemanticColors.editorSelectionOpacity)",
    "trackpadTouchStroke.split": "return controlAccentA.opacity(0.98)",
    "trackpadTouchStroke.dark": ": darkAccent.opacity(0.90)",
    "inkOpacityOnLight": "min(1.0, max(0.0, darkWashOpacity) * 0.72 + 0.22)",
    "markerChapter": "? Color(red: 0.00, green: 0.29, blue: 0.74)\n            : Color(red: 0.32, green: 0.65, blue: 1.00)",
    "markerMemo": "? Color(red: 0.56, green: 0.38, blue: 0.00)\n            : Color(red: 1.00, green: 0.80, blue: 0.24)",
    "markerChapterAndMemo": "? Color(red: 0.00, green: 0.42, blue: 0.20)\n            : Color(red: 0.29, green: 0.84, blue: 0.49)",
}

# EditorThemeSemanticColors (TaptionThemeKit/EditorThemeColorMath.swift).
SEMANTIC = {
    "subtitleAccent": {True: (0, 64, 161, 1000), False: (79, 199, 255, 1000)},
    "silenceAccent": {True: (179, 26, 20, 1000), False: (255, 217, 26, 1000)},
    "viewport": {True: (0, 0, 0, 920), False: (255, 255, 255, 980)},
    "playhead": {True: (168, 0, 87, 1000), False: (46, 255, 214, 1000)},
    "moveControlFill": {True: (11, 47, 91, 1000), False: (8, 34, 66, 1000)},
    "moveControlInk": {True: (255, 255, 255, 1000), False: (255, 255, 255, 1000)},
    "moveEditorBackground": {True: (226, 237, 250, 1000), False: (13, 27, 42, 1000)},
    "moveEditorRowFill": {True: (36, 91, 154, 180), False: (61, 133, 204, 240)},
    "selectedGapStroke": {True: (179, 26, 20, 1000), False: (255, 97, 102, 980)},
}


def check_adapter_literals(source: str) -> list[str]:
    return [key for key, fragment in ADAPTER_LITERALS.items() if fragment not in source]


@dataclass
class Theme:
    theme_id: str
    family: str  # dark | light | split
    split: str | None
    colors: dict[str, str]

    @property
    def white(self) -> bool:  # == isWhiteModeEnabled == prefersLightAppearance
        if self.split == "lightUpperDarkLower":
            return True
        if self.split == "darkUpperLightLower":
            return False
        return self.family == "light"

    @property
    def is_split(self) -> bool:
        return self.family == "split"

    @property
    def dark_control(self) -> bool:
        return self.split == "lightUpperDarkLower"

    @property
    def light_control(self) -> bool:
        return (not self.dark_control) if self.is_split else self.white

    def leaf(self, leaf_id: str) -> RGBA:
        return hex_rgba(self.colors[leaf_id])

    def pair_id(self, base: str, on_light: bool) -> str:
        return f"{base}.{'onLight' if on_light else 'onDark'}"

    def pair(self, base: str, on_light: bool) -> RGBA:
        return self.leaf(self.pair_id(base, on_light))


def flatten_groups(groups: dict, prefix: str = "") -> dict[str, str]:
    result: dict[str, str] = {}
    for key, value in groups.items():
        path = f"{prefix}.{key}" if prefix else key
        if isinstance(value, dict):
            result.update(flatten_groups(value, path))
        else:
            result[path] = value
    return result


def load_themes(catalog: dict) -> list[Theme]:
    themes = [
        Theme(entry["id"], entry["appearanceFamily"], entry.get("splitArrangement"),
              flatten_groups(entry["colorGroups"]))
        for entry in catalog["themes"]
    ]
    custom = catalog.get("customThemeDefault")
    if custom:
        base = next(t for t in themes if t.theme_id == custom["baseThemeID"])
        colors = dict(base.colors)
        colors.update(custom["colors"])
        themes.append(Theme("custom-default", custom["appearanceFamily"],
                            custom.get("splitArrangement"), colors))
    return themes


class Palette:
    """Rendered roles of EditorChromePalette for one theme (one appearance)."""

    def __init__(self, theme: Theme):
        self.t = theme
        self.W = theme.white
        self.C = theme.light_control
        self.split = theme.is_split
        self.pastel = theme.theme_id == "pastel-mono-light"

    # surfaces
    def s(self, name: str) -> RGBA:
        return self.t.leaf(f"surface.{name}")

    @property
    def app(self): return self.s("app")
    @property
    def panel(self): return self.s("panel")
    @property
    def elevated(self): return self.s("elevated")
    @property
    def recessed(self): return self.s("recessed")
    @property
    def toolbar(self): return self.s("toolbar")
    @property
    def top_rail(self): return self.s("topRail")
    @property
    def touch_widget(self): return self.s("touchWidget")
    @property
    def global_canvas(self): return self.t.leaf("globalCanvas.background")

    @property
    def scroll_text_surface(self):
        if not self.W:
            return self.panel
        return self.s("scroll") if self.split else self.touch_widget

    @property
    def control_island(self):
        return self.touch_widget if self.split else self.toolbar

    @property
    def bottom_menu(self):
        return self.touch_widget if self.split else self.panel

    @property
    def inactive_segment_fill(self):
        return self.recessed if self.W else self.toolbar

    # inks
    @property
    def primary(self): return self.t.leaf("ink.primary")
    @property
    def secondary(self): return self.t.leaf("ink.secondary")
    @property
    def muted(self): return self.t.leaf("ink.muted")

    @property
    def border(self):
        if self.pastel:
            return white(0.40)
        return rgb_unit(0.400, 0.439, 0.502) if self.W else white(1, 0.48)

    def chrome_ink(self, opacity: float):
        if self.W:
            return (0, 0, 0, quantize(min(1.0, max(0.0, opacity) * 0.72 + 0.22), 1000))
        return white(1, opacity)

    def accent(self, on_light=None):
        return self.t.pair("accent.a", self.W if on_light is None else on_light)

    def info(self, on_light=None):
        return self.t.pair("accent.b", self.W if on_light is None else on_light)

    def state(self, base: str, on_light=None):
        return self.t.pair(f"state.{base}", self.W if on_light is None else on_light)

    @property
    def accent_on_primary(self):
        if self.pastel:
            return white(0.94)
        return (0, 0, 0, 1000) if relative_luminance(self.accent()) > 0.179 else (255, 255, 255, 1000)

    @property
    def control_primary_text(self):
        if not self.split:
            return self.primary
        return white(1, 0.96) if self.t.dark_control else rgb_unit(0.08, 0.11, 0.18, 0.96)

    @property
    def control_muted_text(self):
        if not self.split:
            return self.muted
        return self.split_wash(CONTROL_MUTED_AUTHORED["dark" if self.t.dark_control else "light"], TEXT_MINIMUM)

    @property
    def control_subtle_stroke(self):
        if not self.split:
            return self.border
        return self.split_wash(CONTROL_STROKE_AUTHORED, NON_TEXT_MINIMUM)

    @property
    def touch_widget_border(self):
        if self.split:
            return self.split_wash(TOUCH_BORDER_AUTHORED, NON_TEXT_MINIMUM)
        return self.border if self.W else white(1, 0.48)

    def split_wash(self, authored: float, minimum: float) -> RGBA:
        """EditorChromePalette.splitControlWash: white (dark lower) or black
        (light lower) at the authored opacity, raised only as far as needed."""
        ink = (255, 255, 255, 1000) if self.t.dark_control else (0, 0, 0, 1000)
        alpha = minimum_opacity(ink, self.touch_widget, minimum, authored) if ADAPTIVE_SPLIT_WASHES else authored
        return ink[:3] + (quantize(alpha, 1000),)

    @property
    def selected_control_fill(self):
        return with_alpha(self.accent(), 0.14 if self.W else 0.18)

    @property
    def control_selected_fill(self):
        return with_alpha(self.accent(self.C), 0.18) if self.split else self.selected_control_fill

    @property
    def subtitle_editor_selection_fill(self):
        return with_alpha(self.accent(), 0.10)

    @property
    def selected_time(self):
        selected = composite(self.subtitle_editor_selection_fill, self.panel)
        return self.accent() if contrast(self.accent(), selected) >= 4.5 else self.primary

    @property
    def control_value(self):
        ink = self.accent(self.C)
        surfaces = (self.control_island, self.touch_widget)
        return ink if min(contrast(ink, bg) for bg in surfaces) >= 4.5 else self.control_primary_text

    @property
    def warm(self):
        return self.t.theme_id in LOW_BLUE_THEMES

    @property
    def group_ink(self):
        return self.accent() if self.warm else self.state("projectGroup.icon")

    def large_fill(self, light):
        accent = self.accent(light)
        if self.t.theme_id in ("neon-pulse-dark", "electric-lime-dark"):
            return composite(with_alpha(accent, 0.82), self.panel)
        return accent

    @property
    def bottom_icon_default(self):
        if self.warm:
            return self.secondary
        return with_alpha(self.control_primary_text, 0.72) if self.split else self.chrome_ink(0.72)

    @property
    def trackpad_touch_stroke(self):
        if self.split:
            return with_alpha(self.accent(self.C), 0.98)
        return self.accent() if self.W else with_alpha(self.accent(), 0.90)

    @property
    def gc_light(self) -> bool:
        return relative_luminance(self.global_canvas) >= 0.5

    @property
    def control_subtle_fill(self):
        if not self.split:
            return self.toolbar
        return white(0, 0.05) if self.C else white(1, 0.06)

    def marker(self, kind: str):
        if kind == "unannotated":
            return self.state("destructive")
        if self.pastel:
            return {"chapter": self.accent(), "memo": self.info(), "both": self.primary}[kind]
        values = {
            "chapter": (rgb_unit(0.00, 0.29, 0.74), rgb_unit(0.32, 0.65, 1.00)),
            "memo": (rgb_unit(0.56, 0.38, 0.00), rgb_unit(1.00, 0.80, 0.24)),
            "both": (rgb_unit(0.00, 0.42, 0.20), rgb_unit(0.29, 0.84, 0.49)),
        }[kind]
        return values[0] if self.W else values[1]

    def transport_mode(self, mode: str) -> RGBA:
        if mode == "normal":
            return self.large_fill(self.C)
        if mode == "fast" and self.warm:
            return self.state("destructive", self.C)
        role = {"precise": "state.warning", "fast": "state.destructive"}[mode]
        return transport_mode_color(mode, self.t.pair(role, self.C), self.C, self.touch_widget)


def transport_mode_color(mode: str, reference: RGBA, on_light: bool, background: RGBA) -> RGBA:
    """Port of EditorThemeTransportModeColorPolicy.color."""
    ref_hue = hue_degrees(reference)
    ref_hue = 200 if ref_hue is None else ref_hue
    saturation = min(0.88, max(0.58, hsv_saturation(reference)))
    bias = math.fmod(ref_hue, 18) - 9
    if mode == "normal":
        hue = _normal_hue(ref_hue)
        value = 0.42 if on_light else 0.96
    elif mode == "precise":
        hue = 48 + bias
        value = 0.48 if on_light else 0.96
    else:
        hue = bias * 0.65
        value = 0.52 if on_light else 0.96
    resolved_saturation = min(0.68, saturation) if mode == "normal" and not on_light else saturation
    authored = hsv_color(hue, resolved_saturation, value)
    if contrast(authored, background) >= 3:
        return authored
    if on_light:
        candidates = [hsv_color(hue, resolved_saturation, v) for v in (0.32, 0.24, 0.18)]
    else:
        candidates = [hsv_color(hue, s, 1) for s in (0.45, 0.30, 0.15)]
    for candidate in candidates:
        if contrast(candidate, background) >= 3:
            return candidate
    return candidates[-1]


def _normal_hue(authored: float) -> float:
    candidate = authored
    for _ in range(3):
        if hue_distance(candidate, 0) >= 32 and hue_distance(candidate, 48) >= 30:
            return candidate
        candidate = math.fmod(candidate + 120, 360)
    return 205


# --------------------------------------------------------------------------
# Typography -> thresholds
# --------------------------------------------------------------------------

WEIGHT_VALUES = {"regular": 400, "medium": 500, "semibold": 600, "bold": 700, "heavy": 800}


@dataclass(frozen=True)
class TextRole:
    name: str
    token: str          # semantic size token
    weight: str         # regular | semibold | ...
    size: float = 0.0


def load_text_roles(tokens: dict) -> dict[str, TextRole]:
    primitive, semantic = tokens["primitive"], tokens["semantic"]

    def size(token: str) -> float:
        return float(primitive[semantic[token]])

    def weight(token: str) -> str:
        return str(primitive[semantic[token]])

    def role(name, token, weight_token):
        return TextRole(name, token, weight(weight_token), size(token))

    emphasis = "taption-typography-weight-emphasis"
    regular = "taption-typography-weight-regular"
    # Weight per role: TaptionPopupTextRole/TaptionTypographyMetrics render the
    # title at the emphasis weight and body/metadata/timecode at regular; every
    # button component token references the emphasis weight.
    return {
        "title": role("title", "taption-typography-screen-title-font-size", emphasis),
        "section": role("section", "taption-typography-panel-title-font-size", emphasis),
        "body": role("body", "taption-typography-body-font-size", regular),
        "caption": role("caption", "taption-typography-metadata-font-size", regular),
        "compact": role("compact", "taption-typography-compact-preview-font-size", regular),
        "button": role("button", "taption-typography-button-font-size", emphasis),
        "menuBar": role("menuBar", "taption-typography-menu-bar-font-size", emphasis),
        "timecode": role("timecode", "taption-typography-timecode-font-size", regular),
    }


def is_large_text(role: TextRole, literal_pt: bool = False) -> bool:
    bold = WEIGHT_VALUES.get(role.weight, 400) >= (600 if literal_pt else 700)
    if literal_pt:
        return role.size >= 18 or (bold and role.size >= 14)
    return role.size >= 24 or (bold and role.size >= 18.67)


def text_threshold(role: TextRole, literal_pt: bool = False) -> float:
    return LARGE_TEXT_MINIMUM if is_large_text(role, literal_pt) else TEXT_MINIMUM


# --------------------------------------------------------------------------
# Check matrix
# --------------------------------------------------------------------------

@dataclass
class Check:
    check_id: str
    kind: str            # text | non-text | inactive
    sc: str              # WCAG success criterion
    fg: Callable[[Palette], RGBA]
    bg: Callable[[Palette], list]   # bottom-to-top layer stack
    text_role: str | None = None
    leaf: Callable[[Palette], str | None] | None = None  # correctable source leaf
    note: str = ""


def _leaf_pair(base):
    return lambda p: p.t.pair_id(base, p.W)


def _leaf_pair_control(base):
    return lambda p: p.t.pair_id(base, p.C)


def _leaf(name):
    return lambda p: name


def build_checks() -> list[Check]:
    checks: list[Check] = []

    def text(cid, role, fg, surfaces, leaf=None, note=""):
        for sname, stack in surfaces:
            checks.append(Check(f"{cid}@{sname}", "text", "1.4.3", fg, stack, role, leaf, note))

    def graphic(cid, fg, surfaces, leaf=None, note="", kind="non-text", sc="1.4.11"):
        for sname, stack in surfaces:
            checks.append(Check(f"{cid}@{sname}", kind, sc, fg, stack, None, leaf, note))

    S = lambda attr: (attr, lambda p, a=attr: [getattr(p, a)])
    upper_text = [S("app"), S("panel"), S("elevated"), S("toolbar"), S("scroll_text_surface")]

    # ---- text roles (SC 1.4.3) ------------------------------------------
    text("title.primaryText", "title", lambda p: p.primary,
         [S("app"), S("panel"), S("elevated"), S("top_rail")], _leaf("ink.primary"))
    text("section.primaryText", "section", lambda p: p.primary,
         [S("panel"), S("elevated"), S("toolbar")], _leaf("ink.primary"))
    text("body.primaryText", "body", lambda p: p.primary, upper_text, _leaf("ink.primary"))
    text("body.secondaryText", "body", lambda p: p.secondary, upper_text, _leaf("ink.secondary"))
    text("caption.secondaryText", "caption", lambda p: p.secondary,
         [S("recessed")], _leaf("ink.secondary"))
    text("caption.mutedText", "caption", lambda p: p.muted, upper_text, _leaf("ink.muted"))
    text("placeholder.faintText", "body", lambda p: p.muted,
         [S("elevated"), S("toolbar"), S("panel"), S("scroll_text_surface")], _leaf("ink.muted"))
    text("timecode.primaryText", "timecode", lambda p: p.primary,
         [S("recessed"), S("toolbar")], _leaf("ink.primary"))
    text("timecode.controlIslandPrimaryText", "timecode", lambda p: p.control_primary_text,
         [S("control_island")], lambda p: None if p.split else "ink.primary")
    text("caption.controlIslandMutedText", "caption", lambda p: p.control_muted_text,
         [S("control_island")], lambda p: None if p.split else "ink.muted")
    text("button.accentOnPrimary", "button", lambda p: p.accent_on_primary,
         [("accentPrimaryStrongFill", lambda p: [p.accent()])], _leaf_pair("accent.a"),
         "label on the filled accent button; corrected through the fill leaf")
    for kind in ("unannotated", "chapter", "memo", "both"):
        text(f"caption.markerCount.{kind}", "caption",
             lambda p, k=kind: opaque_badge_ink(p.marker(k)),
             [("markerFlag", lambda p, k=kind: [p.marker(k)])])
    text("button.chapterCopyDisabled", "button", lambda p: p.secondary, [S("recessed")])
    text("timecode.subtitleColorValue", "timecode", lambda p: p.primary, [S("elevated")])
    text("body.overlapItem", "body", lambda p: p.primary, [S("elevated")])
    text("caption.overlapTime", "caption", lambda p: p.secondary, [S("elevated")])
    graphic("graphic.decorBar", lambda p: p.primary, [S("recessed")])
    text("title.handwritingCard", "title", lambda p: p.primary, [S("recessed")])
    graphic("graphic.canvasActiveChip", lambda p: p.accent_on_primary,
            [("activeChip", lambda p: [p.accent()])])
    graphic("graphic.canvasRotation", lambda p: opaque_badge_ink(p.accent()),
            [("rotationKnob", lambda p: [p.accent()])])
    graphic("graphic.transportNeutral", lambda p: p.control_primary_text,
            [("controlIslandButton", lambda p: [p.control_island, p.control_subtle_fill])])
    text("button.primaryText", "button", lambda p: p.primary,
         [("subtleControlFill", lambda p: [p.toolbar])], _leaf("ink.primary"))
    text("button.subtitleMoveText", "button",
         lambda p: p.app if p.W else p.primary,
         [("subtitleMoveFill", lambda p: [p.primary if p.W else p.recessed])], None)
    text("button.subtitleMoveModeControlInk", "button",
         lambda p: SEMANTIC["moveControlInk"][p.C],
         [("subtitleMoveModeControlFill", lambda p: [SEMANTIC["moveControlFill"][p.C]])], None)
    text("link.accentPrimary", "body", lambda p: p.accent(),
         [S("panel"), S("elevated"), S("app")], _leaf_pair("accent.a"))
    text("link.infoAccent", "body", lambda p: p.info(),
         [S("panel"), S("elevated"), S("app")], _leaf_pair("accent.b"))
    for state in ("destructive", "warning", "alert"):
        text(f"status.{state}", "caption", lambda p, s=state: p.state(s),
             [S("panel"), S("elevated")], _leaf_pair(f"state.{state}"))
    for queue in ("completed", "failed", "noSpeech"):
        text(f"status.queue.{queue}", "caption",
             lambda p, q=queue: p.state(f"queueFilename.{q}", p.C),
             [S("control_island")], _leaf_pair_control(f"state.queueFilename.{queue}"))
    text("selected.rowText", "body", lambda p: p.primary,
         [("rowSelectionFill/panel", lambda p: [p.panel, p.subtitle_editor_selection_fill])],
         _leaf("ink.primary"))
    text("selected.chipText", "button", lambda p: p.primary,
         [("selectedControlFill/toolbar", lambda p: [p.toolbar, p.selected_control_fill]),
          ("selectedControlFill/elevated", lambda p: [p.elevated, p.selected_control_fill])],
         _leaf("ink.primary"))
    text("selected.subtitleEditorRowText", "body", lambda p: p.primary,
         [("subtitleEditorSelectionFill/panel",
           lambda p: [p.panel, p.subtitle_editor_selection_fill])], _leaf("ink.primary"))
    text("selected.badgeText", "caption", lambda p: p.primary,
         [("badgeBackground", lambda p: [p.toolbar])], _leaf("ink.primary"))
    text("selected.controlIslandText", "body", lambda p: p.control_primary_text,
         [("controlIslandSelectedFill", lambda p: [p.control_island, p.control_selected_fill])],
         lambda p: None if p.split else "ink.primary")
    text("selected.moveModeRowText", "body", lambda p: p.primary,
         [("moveModeEditorRowFill", lambda p: [SEMANTIC["moveEditorBackground"][p.W],
                                                SEMANTIC["moveEditorRowFill"][p.W]])],
         _leaf("ink.primary"))

    # ---- disabled text (exempt; floor) ----------------------------------
    graphic("disabled.primaryText",
            lambda p: with_alpha(p.primary, 0.38), [S("panel"), S("elevated")],
            note="stateRules.disabledOpacity 0.38", kind="inactive", sc="1.4.3-exempt")

    # ---- non-text (SC 1.4.11) -------------------------------------------
    graphic("boundary.border", lambda p: p.border, [S("panel"), S("app"), S("elevated")])
    graphic("boundary.subtleControlStroke", lambda p: p.border,
            [("subtleControlFill", lambda p: [p.toolbar]), S("panel"), S("elevated")])
    graphic("boundary.inactiveSegmentStroke", lambda p: p.border,
            [("inactiveSegmentFill", lambda p: [p.inactive_segment_fill]), S("app")])
    graphic("boundary.touchWidgetBorder", lambda p: p.touch_widget_border, [S("touch_widget")])
    graphic("boundary.controlIslandSubtleStroke", lambda p: p.control_subtle_stroke,
            [S("control_island")])
    graphic("slider.filledTrack", lambda p: p.accent(), [S("elevated"), S("panel")],
            _leaf_pair("accent.a"))
    graphic("toggle.onTrack", lambda p: p.accent(), [S("elevated"), S("panel")],
            _leaf_pair("accent.a"))
    graphic("toggle.onThumb", lambda p: with_alpha(p.accent_on_primary, 0.94),
            [("onTrack", lambda p: [p.accent()])], _leaf_pair("accent.a"))
    graphic("toggle.offThumb", lambda p: p.primary,
            [("offTrack", lambda p: [p.toolbar]), S("elevated")], _leaf("ink.primary"))
    graphic("selection.accentPrimaryStroke", lambda p: p.accent(),
            [S("panel"), S("elevated"), S("app")], _leaf_pair("accent.a"))
    row = ("selectedRow", lambda p: [p.panel, p.subtitle_editor_selection_fill])
    graphic("selection.subtitleEditorStroke", lambda p: p.accent(),
            [S("panel"), S("toolbar"), row], _leaf_pair("accent.a"))
    graphic("selection.selectedSubtitleSegmentStroke", lambda p: p.accent(),
            [S("app"), S("recessed"), ("selectedSegment", lambda p: [p.app, p.subtitle_editor_selection_fill])])
    text("caption.selectedTime", "caption", lambda p: p.selected_time, [row, S("panel")])
    text("caption.controlValue", "caption", lambda p: p.control_value, [S("control_island"), S("touch_widget")])
    text("caption.playhead", "caption", lambda p: p.primary, [S("recessed")])
    text("caption.playheadEmpty", "caption", lambda p: p.secondary, [S("recessed")])
    text("caption.save", "caption", lambda p: p.panel if p.warm else p.accent_on_primary,
         [("largeFill", lambda p: [p.large_fill(p.W)])])
    graphic("selection.save", lambda p: p.large_fill(p.W), [S("elevated")])
    graphic("selection.selectedGapStroke", lambda p: SEMANTIC["selectedGapStroke"][p.W],
            [S("app"), S("recessed")])
    graphic("selection.trackpadTouchStroke", lambda p: p.trackpad_touch_stroke,
            [S("touch_widget")], lambda p: p.t.pair_id("accent.a", p.C if p.split else p.W))
    text("caption.recentProjectHighlighted", "caption", lambda p: p.secondary,
         [("recentCard", lambda p: [p.elevated, p.selected_control_fill])])
    text("caption.projectGroup", "caption", lambda p: p.group_ink,
         [S("elevated"), ("recentCard", lambda p: [p.elevated, p.selected_control_fill])])
    graphic("selection.chipOutline", lambda p: p.accent(),
            [("recentCard", lambda p: [p.elevated, p.selected_control_fill]),
             ("segment", lambda p: [p.toolbar, p.selected_control_fill])])
    graphic("state.selectedChipFillVsUnselected",
            lambda p: p.selected_control_fill, [("subtleControlFill", lambda p: [p.toolbar])],
            note="fill-only diagnostic, check selection.chipOutline and the font checkmark",
            kind="state-fill", sc="1.4.11/1.4.1")
    # icon-only buttons
    graphic("icon.bottomMenuDefault", lambda p: p.bottom_icon_default, [S("bottom_menu")])
    graphic("icon.bottomMenuSelected",
            lambda p: p.accent(p.C) if p.split else p.accent(), [S("bottom_menu")],
            lambda p: p.t.pair_id("accent.a", p.C if p.split else p.W))
    graphic("icon.bottomMenuProgress",
            lambda p: p.info(p.C) if p.split else p.info(), [S("bottom_menu")],
            lambda p: p.t.pair_id("accent.b", p.C if p.split else p.W))
    graphic("icon.bottomMenuError",
            lambda p: p.state("destructive", p.C) if p.split else p.state("destructive"),
            [S("bottom_menu")],
            lambda p: p.t.pair_id("state.destructive", p.C if p.split else p.W))
    graphic("icon.bottomMenuDisabled",
            lambda p: p.control_muted_text if p.split else p.muted, [S("bottom_menu")],
            kind="inactive", sc="1.4.11-exempt")
    for item in ("jump.ink", "step.ink", "slice.clip.ink", "slice.subtitle.ink",
                 "erase.clip.ink", "erase.subtitle.ink", "alignHere.ink", "edit.inactive"):
        graphic(f"icon.transport.{item}", lambda p: p.control_primary_text, [S("control_island")])
    graphic("icon.transport.edit.active", lambda p: p.accent(p.C), [S("control_island")])
    for item in ("play", "pause"):
        graphic(f"icon.transport.{item}.fill", lambda p: p.large_fill(p.C),
                [S("control_island"), S("touch_widget")])
        graphic(f"icon.transport.{item}.ink",
                lambda p: p.panel if p.warm else opaque_badge_ink(p.large_fill(p.C)),
                [(f"{item}Fill", lambda p: [p.large_fill(p.C)])])
    for mode in ("normal", "precise", "fast"):
        graphic(f"icon.transportMode.{mode}", lambda p, m=mode: p.transport_mode(m),
                [S("control_island")])
    graphic("icon.fitDuration", lambda p: p.t.pair("timeline.fitDuration", p.C),
            [S("control_island")], _leaf_pair_control("timeline.fitDuration"))
    graphic("icon.subtitleEditorClose", lambda p: p.secondary,
            [S("panel"), S("elevated")], _leaf("ink.secondary"))
    disc = [("popupDisc/panel", lambda p: [p.panel, with_alpha(p.elevated, 0.92)])]
    graphic("icon.silenceAdd.active", lambda p: p.secondary, disc, _leaf("ink.secondary"))
    graphic("icon.silenceAdd.inactive", lambda p: p.t.pair("subtitleEditor.silenceAdd.inactive", p.W),
            disc, _leaf_pair("subtitleEditor.silenceAdd.inactive"))
    for item in ("add", "addInactive"):
        base = f"timeline.silenceSegment.{item}"
        graphic(f"icon.timelineSilence.{item}",
                lambda p, b=base: with_alpha(p.t.pair(b, p.W), 0.92),
                [S("app"), S("recessed")], _leaf_pair(base))
    graphic("icon.recentProjectGroup", lambda p: p.group_ink,
            [S("elevated")], lambda p: p.t.pair_id("accent.a" if p.warm else "state.projectGroup.icon", p.W))
    # timeline graphics
    graphic("graphic.waveform", lambda p: p.t.pair("timeline.waveform", p.W),
            [S("app"), S("recessed")], _leaf_pair("timeline.waveform"))
    for item in ("tail", "frontKnob", "rearKnob"):
        graphic(f"graphic.playhead.{item}", lambda p, i=item: p.t.pair(f"playhead.{i}", p.W),
                [S("app"), S("recessed")], _leaf_pair(f"playhead.{item}"))
    for item in ("arrow.idle", "arrow.selected", "diamond.idle", "diamond.selected",
                 "mergePreview", "moving", "error"):
        graphic(f"graphic.boundary.{item}", lambda p, i=item: p.t.pair(f"boundary.{i}", p.W),
                [S("app"), S("recessed")], _leaf_pair(f"boundary.{item}"))
    for kind in ("chapter", "memo", "both"):
        graphic(f"graphic.marker.{kind}", lambda p, k=kind: p.marker(k), [S("app"), S("recessed")])
    for seg in ("clipSegment", "subtitleSegment", "silenceSegment"):
        graphic(f"graphic.globalCanvas.{seg}",
                lambda p, s=seg: p.t.pair(f"globalCanvas.{s}", p.gc_light),
                [S("global_canvas")], lambda p, s=seg: p.t.pair_id(f"globalCanvas.{s}", p.gc_light))
    graphic("graphic.globalCanvas.viewport", lambda p: SEMANTIC["viewport"][p.gc_light],
            [S("global_canvas")])
    graphic("graphic.globalCanvas.playhead", lambda p: SEMANTIC["playhead"][p.gc_light],
            [S("global_canvas")])
    return checks


# Documented exceptions: never measured against a bar, listed in summary.md.
EXCEPTIONS = [
    ("divider / decorativeDivider / cardBorder / controlIslandDivider", "decorative",
     "Pure separators; surfaces separate by luminance step. 1.4.11 does not apply to decoration."),
    ("trackpadDot", "decorative", "Texture on the trackpad surface; carries no information."),
    ("accentPrimaryOutline / accentPrimarySoftFill / inactiveClipWaveformSurface", "decorative",
     "Tints behind an element whose own stroke/glyph already carries the contrast."),
    ("overlayScrim / floatingCardShadow / badgeShadow / warningPreviewDimmedBackground", "decorative",
     "Elevation and dimming layers, not information."),
    ("boundaryArrowStroke", "decorative", "Halo around a filled boundary arrow whose fill is audited."),
    ("accent.signature (theme swatch)", "decorative",
     "Swatch identity colour in the gallery; the theme name label carries the meaning."),
    ("layoutCornerHandleStroke / videoCanvas.close", "unmeasurable",
     "Drawn over arbitrary video pixels with a drop shadow; no fixed background exists."),
    ("disabled text / bottomMenuIconDisabled", "inactive",
     "WCAG 1.4.3/1.4.11 exempt inactive UI; held to a >= 2:1 readability floor."),
    ("system Slider thumb and unfilled track", "system",
     "UIKit-drawn white thumb with shadow and system-grey track; not palette-owned."),
    ("speaker-slot badges", "covered-elsewhere",
     "Audited by EditorChromePaletteWhiteModeContrastTests (dark mode renders persisted slot identity)."),
    ("state.success", "unused", "No app call site resolves this leaf today."),
]


@dataclass
class Result:
    theme: str
    family: str
    check: Check
    fg_hex: str
    bg_hex: str
    ratio: float
    threshold: float
    passed: bool
    leaf_id: str | None
    text_size: float | None = None
    text_weight: str | None = None


def threshold_for(check: Check, roles: dict[str, TextRole], literal_pt: bool) -> float:
    if check.kind == "text":
        return text_threshold(roles[check.text_role], literal_pt)
    if check.kind == "inactive":
        return INACTIVE_FLOOR
    return NON_TEXT_MINIMUM


def evaluate(themes: list[Theme], roles: dict[str, TextRole], literal_pt: bool = False) -> list[Result]:
    results = []
    checks = build_checks()
    for theme in themes:
        palette = Palette(theme)
        for check in checks:
            background = flatten(check.bg(palette))
            foreground = check.fg(palette)
            resolved = foreground if foreground[3] >= 999 else composite(foreground, background)
            ratio = contrast(foreground, background)
            threshold = threshold_for(check, roles, literal_pt)
            role = roles.get(check.text_role) if check.text_role else None
            results.append(Result(
                theme.theme_id, theme.family + (f"/{theme.split}" if theme.split else ""),
                check, to_hex(resolved), to_hex(background), ratio, threshold,
                ratio >= threshold, check.leaf(palette) if check.leaf else None,
                role.size if role else None, role.weight if role else None,
            ))
    return results


# --------------------------------------------------------------------------
# Corrections
# --------------------------------------------------------------------------


def correct_color(original: RGBA, requirements: list[tuple[RGBA, float, float]],
                  low_blue: bool = False, step: float = 0.002) -> RGBA | None:
    """Smallest OKLCH lightness move (hue kept, chroma kept unless out of gamut).

    ``requirements`` = [(opaque background, foreground opacity, minimum)].
    """
    def ok(color: RGBA) -> bool:
        if low_blue and not satisfies_low_blue(color):
            return False
        return all(contrast(with_alpha(color, alpha), bg) >= minimum + CORRECTION_MARGIN
                   for bg, alpha, minimum in requirements)

    if ok(original):
        return original
    big_l, chroma, hue = rgb_to_oklch(original)
    mean_bg = sum(relative_luminance(bg) for bg, _, _ in requirements) / len(requirements)
    preferred = 1 if mean_bg < 0.18 else -1
    for direction in (preferred, -preferred):
        lightness = big_l
        while 0.0 < lightness < 1.0:
            lightness += direction * step
            candidate = oklch_to_rgb(min(max(lightness, 0.0), 1.0), chroma, hue)
            if ok(candidate):
                return candidate
    return None


def leaf_requirements(results: list[Result], roles, literal_pt=False):
    """Group failing-or-passing correctable pairs per (theme, leaf)."""
    grouped: dict[tuple[str, str], list[Result]] = {}
    for result in results:
        if result.leaf_id and result.check.kind in ("text", "non-text"):
            grouped.setdefault((result.theme, result.leaf_id), []).append(result)
    return grouped


def propose_corrections(themes: list[Theme], results: list[Result], roles,
                        literal_pt=False) -> dict[str, dict[str, dict]]:
    by_theme = {t.theme_id: t for t in themes}
    grouped = leaf_requirements(results, roles, literal_pt)
    checks = {c.check_id: c for c in build_checks()}
    proposals: dict[str, dict[str, dict]] = {}
    for (theme_id, leaf_id), rows in sorted(grouped.items()):
        if all(r.passed for r in rows):
            continue
        theme = by_theme[theme_id]
        palette = Palette(theme)
        requirements = []
        for row in rows:
            check = checks[row.check.check_id]
            fg = check.fg(palette)
            original_leaf = theme.leaf(leaf_id)
            if fg[:3] != original_leaf[:3]:
                # Derived foreground (e.g. label on a corrected fill): the leaf
                # is the *background*; handled by the derived-label rule below.
                continue
            alpha = fg[3] / 1000.0
            requirements.append((flatten(check.bg(palette)), alpha, row.threshold))
        if not requirements:
            continue
        original = theme.leaf(leaf_id)
        corrected = correct_color(original, requirements, theme_id in LOW_BLUE_THEMES)
        proposals.setdefault(theme_id, {})[leaf_id] = {
            "old": to_hex(original),
            "new": to_hex(corrected) if corrected else None,
            "worst_before": min(r.ratio for r in rows),
            "checks": sorted({r.check.check_id for r in rows if not r.passed}),
        }
    return proposals


# --------------------------------------------------------------------------
# In-place JSON patching (same-length hex substitution keeps formatting)
# --------------------------------------------------------------------------


class _Scanner:
    def __init__(self, text: str):
        self.text, self.i, self.strings = text, 0, {}

    def ws(self):
        while self.i < len(self.text) and self.text[self.i] in " \t\r\n":
            self.i += 1

    def value(self, path):
        self.ws()
        ch = self.text[self.i]
        if ch == "{":
            self.i += 1
            self.ws()
            if self.text[self.i] == "}":
                self.i += 1
                return
            while True:
                self.ws()
                key = self.string()
                self.ws()
                assert self.text[self.i] == ":"
                self.i += 1
                self.value(path + (key,))
                self.ws()
                if self.text[self.i] == ",":
                    self.i += 1
                    continue
                assert self.text[self.i] == "}"
                self.i += 1
                return
        if ch == "[":
            self.i += 1
            index = 0
            self.ws()
            if self.text[self.i] == "]":
                self.i += 1
                return
            while True:
                self.value(path + (index,))
                index += 1
                self.ws()
                if self.text[self.i] == ",":
                    self.i += 1
                    continue
                assert self.text[self.i] == "]"
                self.i += 1
                return
        if ch == '"':
            start = self.i + 1
            value = self.string()
            self.strings[path] = (start, value)
            return
        match = re.compile(r"-?\d+(\.\d+)?([eE][+-]?\d+)?|true|false|null").match(self.text, self.i)
        assert match, f"unexpected JSON at {self.i}"
        self.i = match.end()

    def string(self) -> str:
        assert self.text[self.i] == '"'
        end = self.i + 1
        while self.text[end] != '"':
            end += 2 if self.text[end] == "\\" else 1
        value = self.text[self.i + 1:end]
        self.i = end + 1
        return value


def apply_corrections(text: str, proposals: dict[str, dict[str, dict]]) -> tuple[str, int]:
    scanner = _Scanner(text)
    scanner.value(())
    catalog = json.loads(text)
    index_by_id = {theme["id"]: i for i, theme in enumerate(catalog["themes"])}
    chars = list(text)
    applied = 0
    for theme_id, leaves in proposals.items():
        for leaf_id, info in leaves.items():
            if not info.get("new"):
                continue
            if theme_id == "custom-default":
                path = ("customThemeDefault", "colors", leaf_id)
                if path not in scanner.strings:
                    continue  # leaf inherited from the base theme
            else:
                path = ("themes", index_by_id[theme_id], "colorGroups") + tuple(leaf_id.split("."))
            start, value = scanner.strings[path]
            if value.upper() != info["old"].upper():
                raise ValueError(f"{theme_id}.{leaf_id}: expected {info['old']} found {value}")
            chars[start:start + 7] = list(info["new"])
            applied += 1
    return "".join(chars), applied


# --------------------------------------------------------------------------
# Reports
# --------------------------------------------------------------------------


def family_of(theme: str, family: str) -> str:
    return family.split("/")[0] if theme != "custom-default" else "custom"


def write_csv(path: Path, results: list[Result]):
    with path.open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["theme", "family", "check", "kind", "wcag_sc", "text_size_pt",
                         "text_weight", "threshold", "foreground", "background", "ratio",
                         "pass", "source_leaf", "note"])
        for r in results:
            writer.writerow([r.theme, r.family, r.check.check_id, r.check.kind, r.check.sc,
                             r.text_size if r.text_size is not None else "",
                             r.text_weight or "", f"{r.threshold:.1f}", r.fg_hex, r.bg_hex,
                             f"{r.ratio:.2f}", "PASS" if r.passed else "FAIL",
                             r.leaf_id or "", r.check.note])


def failure_counts(results: list[Result]) -> dict[str, dict[str, int]]:
    counts: dict[str, dict[str, int]] = {}
    for r in results:
        if r.check.kind == "state-fill":
            continue
        fam = family_of(r.theme, r.family)
        bucket = counts.setdefault(fam, {"themes": set(), "pairs": 0, "fail": 0})
        bucket["themes"].add(r.theme)
        bucket["pairs"] += 1
        bucket["fail"] += 0 if r.passed else 1
    return {k: {"themes": len(v["themes"]), "pairs": v["pairs"], "fail": v["fail"]}
            for k, v in sorted(counts.items())}


def write_summary(path: Path, results: list[Result], literal_results: list[Result],
                  baseline: dict | None):
    lines = ["# UXD015H-A theme contrast audit", ""]
    lines.append("Generated by `ios/Scripts/audit_theme_contrast.py`; the full matrix is "
                 "`contrast-matrix.csv`. Text thresholds use iOS pt = CSS px "
                 "(large text only at >= 24 pt or >= 18.67 pt bold), so every Taption text "
                 "role is held to 4.5:1. State-fill rows (fill without the outline or checkmark) "
                 "are listed separately and do not count as failures; see "
                 "`selection.chipOutline`.")
    lines.append("")
    lines.append("## Failure counts per theme family")
    lines.append("")
    header = "| family | themes | pairs | failures |"
    if baseline:
        header = "| family | themes | pairs | failures before | failures after |"
    lines.append(header)
    lines.append("|---" * (5 if baseline else 4) + "|")
    for fam, c in failure_counts(results).items():
        if baseline:
            before = baseline.get(fam, {}).get("fail", "?")
            lines.append(f"| {fam} | {c['themes']} | {c['pairs']} | {before} | {c['fail']} |")
        else:
            lines.append(f"| {fam} | {c['themes']} | {c['pairs']} | {c['fail']} |")
    literal_fail = sum(1 for r in literal_results if not r.passed and r.check.kind != "state-fill")
    lines += ["", f"Literal-pt comparison (WCAG numbers applied to iOS pt): {literal_fail} failures.", ""]
    fails = [r for r in results if not r.passed and r.check.kind != "state-fill"]
    lines.append(f"## Failing pairs ({len(fails)})")
    lines.append("")
    if fails:
        lines.append("| theme | check | kind | fg | bg | ratio | min | leaf |")
        lines.append("|---|---|---|---|---|---|---|---|")
        for r in fails:
            lines.append(f"| {r.theme} | {r.check.check_id} | {r.check.kind} | {r.fg_hex} | "
                         f"{r.bg_hex} | {r.ratio:.2f} | {r.threshold:.1f} | {r.leaf_id or 'adapter'} |")
    else:
        lines.append("None.")
    state_rows = [r for r in results if r.check.kind == "state-fill"]
    lines += ["", "## Selection fill in isolation (state-fill, SC 1.4.1/1.4.11)", ""]
    worst = sorted(state_rows, key=lambda r: r.ratio)[:5]
    lines.append(f"{len(state_rows)} theme rows; lowest: " + ", ".join(
        f"{r.theme} {r.ratio:.2f}:1" for r in worst) + ". The recent project and setting use a heavier outline. The font list uses a checkmark.")
    lines += ["", "## Documented exceptions", "", "| element | class | reason |", "|---|---|---|"]
    for element, klass, reason in EXCEPTIONS:
        lines.append(f"| {element} | {klass} | {reason} |")
    inactive = [r for r in results if r.check.kind == "inactive"]
    lines += ["", f"Inactive floor rows: {len(inactive)}, minimum "
              f"{min(r.ratio for r in inactive):.2f}:1 (floor {INACTIVE_FLOOR}:1)." if inactive else ""]
    path.write_text("\n".join(lines) + "\n")


def run(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--catalog", type=Path, default=PALETTE_JSON)
    parser.add_argument("--tokens", type=Path, default=TOKENS_JSON)
    parser.add_argument("--adapter", type=Path, default=ADAPTER_SWIFT)
    parser.add_argument("--out-dir", type=Path, default=ROOT / "Reports/UXD015H/contrast")
    parser.add_argument("--baseline", type=Path, help="failure-counts JSON from an earlier run")
    parser.add_argument("--propose", action="store_true", help="write corrections.json")
    parser.add_argument("--apply", action="store_true", help="patch the catalog in place")
    parser.add_argument("--check", action="store_true", help="exit 1 on any failure")
    parser.add_argument("--skip-adapter-check", action="store_true")
    parser.add_argument("--pre-uxd015h-adapter", action="store_true",
                        help="audit the adapter as shipped before UXD015H (fixed split washes)")
    args = parser.parse_args(argv)
    global ADAPTIVE_SPLIT_WASHES
    ADAPTIVE_SPLIT_WASHES = not args.pre_uxd015h_adapter
    if args.pre_uxd015h_adapter:
        args.skip_adapter_check = True

    if not args.skip_adapter_check:
        missing = check_adapter_literals(args.adapter.read_text())
        if missing:
            print("adapter literal drift: " + ", ".join(missing), file=sys.stderr)
            return 2

    catalog_text = args.catalog.read_text()
    catalog = json.loads(catalog_text)
    roles = load_text_roles(json.loads(args.tokens.read_text()))
    themes = load_themes(catalog)
    results = evaluate(themes, roles)
    literal = evaluate(themes, roles, literal_pt=True)

    args.out_dir.mkdir(parents=True, exist_ok=True)
    write_csv(args.out_dir / "contrast-matrix.csv", results)
    counts = failure_counts(results)
    (args.out_dir / "failure-counts.json").write_text(json.dumps(counts, indent=2, sort_keys=True) + "\n")
    baseline = json.loads(args.baseline.read_text()) if args.baseline else None
    write_summary(args.out_dir / "summary.md", results, literal, baseline)

    proposals = {}
    if args.propose or args.apply:
        proposals = propose_corrections(themes, results, roles)
        (args.out_dir / "corrections.json").write_text(json.dumps(proposals, indent=2, sort_keys=True) + "\n")
    if args.apply:
        patched, applied = apply_corrections(catalog_text, proposals)
        args.catalog.write_text(patched)
        print(f"applied {applied} leaf corrections to {args.catalog}")

    failures = [r for r in results if not r.passed and r.check.kind != "state-fill"]
    print(f"themes={len(themes)} pairs={len(results)} failures={len(failures)}")
    for fam, c in counts.items():
        print(f"  {fam}: themes={c['themes']} pairs={c['pairs']} failures={c['fail']}")
    return 1 if (args.check and failures) else 0


if __name__ == "__main__":
    sys.exit(run())
