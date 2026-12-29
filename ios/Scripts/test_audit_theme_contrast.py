#!/usr/bin/env python3
from __future__ import annotations

import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audit_theme_contrast as audit  # noqa: E402

SCRIPT = Path(__file__).with_name("audit_theme_contrast.py")


def shipped_catalog() -> dict:
    return json.loads(audit.PALETTE_JSON.read_text())


def shipped_roles() -> dict:
    return audit.load_text_roles(json.loads(audit.TOKENS_JSON.read_text()))


class ContrastMathTests(unittest.TestCase):
    def test_reference_ratios_match_wcag(self):
        black, white = audit.hex_rgba("#000000"), audit.hex_rgba("#FFFFFF")
        self.assertEqual(audit.contrast(black, white), 21.0)
        self.assertEqual(audit.contrast(white, white), 1.0)
        # #767676 is the classic lightest grey that passes 4.5:1 on white.
        self.assertGreaterEqual(audit.contrast(audit.hex_rgba("#767676"), white), 4.5)
        self.assertLess(audit.contrast(audit.hex_rgba("#777777"), white), 4.5)

    def test_alpha_is_composited_over_the_actual_background(self):
        half_white = audit.white(1, 0.5)
        dark = audit.hex_rgba("#000000")
        self.assertEqual(audit.composite(half_white, dark)[:3], (128, 128, 128))
        self.assertEqual(audit.contrast(half_white, dark),
                         audit.contrast(audit.hex_rgba("#808080"), dark))

    def test_layer_stack_flattens_bottom_to_top(self):
        stack = [audit.hex_rgba("#FFFFFF"), (0, 0, 0, 500), (255, 0, 0, 1000)]
        self.assertEqual(audit.flatten(stack), (255, 0, 0, 1000))
        with self.assertRaises(ValueError):
            audit.flatten([(0, 0, 0, 500)])


class ThresholdTests(unittest.TestCase):
    def test_every_shipped_text_role_uses_the_normal_text_bar(self):
        for role in shipped_roles().values():
            self.assertLessEqual(role.size, 18)
            self.assertEqual(audit.text_threshold(role), 4.5, role)

    def test_large_text_is_measured_in_css_px(self):
        regular24 = audit.TextRole("x", "t", "regular", 24)
        semibold18 = audit.TextRole("x", "t", "semibold", 18)
        bold19 = audit.TextRole("x", "t", "bold", 19)
        self.assertTrue(audit.is_large_text(regular24))
        self.assertFalse(audit.is_large_text(semibold18))
        self.assertTrue(audit.is_large_text(bold19))
        # The literal-pt comparison applies WCAG's numbers to iOS points.
        self.assertTrue(audit.is_large_text(semibold18, literal_pt=True))


class ShippedCatalogTests(unittest.TestCase):
    def test_selected_row_wash_and_normal_transport_use_local_accents(self):
        by_id = {t.theme_id: audit.Palette(t) for t in audit.load_themes(shipped_catalog())}
        for name, palette in by_id.items():
            with self.subTest(name=name):
                self.assertEqual(palette.subtitle_editor_selection_fill,
                                 audit.with_alpha(palette.accent(), 0.10))
                expected = {"neon-pulse-dark": "#04BFD9", "electric-lime-dark": "#33D673"}.get(name)
                self.assertEqual(palette.transport_mode("normal"),
                                 audit.hex_rgba(expected) if expected else palette.accent(palette.C))


    def test_row_text_uses_the_same_selected_surface_as_the_subtitle_editor(self):
        results = audit.evaluate(audit.load_themes(shipped_catalog()), shipped_roles())
        backgrounds = {(r.theme, r.check.check_id): r.bg_hex for r in results}
        for theme in {r.theme for r in results}:
            with self.subTest(theme=theme):
                self.assertEqual(backgrounds[theme, "selected.rowText@rowSelectionFill/panel"],
                                 backgrounds[theme, "selected.subtitleEditorRowText@subtitleEditorSelectionFill/panel"])

    def test_every_shipped_theme_and_role_clears_its_bar(self):
        themes = audit.load_themes(shipped_catalog())
        self.assertEqual(len(themes), 37)  # 36 bundled + shipped custom default
        results = audit.evaluate(themes, shipped_roles())
        failures = [
            f"{r.theme} {r.check.check_id} {r.ratio}<{r.threshold}"
            for r in results if not r.passed and r.check.kind != "state-fill"
        ]
        self.assertEqual(failures, [])
        kinds = {r.check.kind for r in results}
        self.assertTrue({"text", "non-text", "inactive"} <= kinds)

    def test_adapter_literals_are_still_present_in_swift(self):
        self.assertEqual(audit.check_adapter_literals(audit.ADAPTER_SWIFT.read_text()), [])

    def test_adapter_drift_is_detected(self):
        source = audit.ADAPTER_SWIFT.read_text().replace("Color.white.opacity(0.48)", "Color.white.opacity(0.30)")
        self.assertIn("border.dark", audit.check_adapter_literals(source))


class NegativeControlTests(unittest.TestCase):
    """A deliberately low-contrast palette must be caught and correctable."""

    def broken_catalog(self) -> dict:
        catalog = copy.deepcopy(shipped_catalog())
        blue = next(t for t in catalog["themes"] if t["id"] == "blue")
        blue["colorGroups"]["ink"]["muted"] = "#2A2C32"   # ~1.3:1 on the dark panel
        blue["colorGroups"]["state"]["destructive"]["onDark"] = "#5A2420"
        catalog["themes"] = [blue]
        catalog.pop("customThemeDefault", None)
        return catalog

    def test_checker_flags_the_broken_palette(self):
        themes = audit.load_themes(self.broken_catalog())
        failing = {r.check.check_id.split("@")[0]
                   for r in audit.evaluate(themes, shipped_roles()) if not r.passed}
        self.assertIn("caption.mutedText", failing)
        self.assertIn("status.destructive", failing)

    def test_correction_keeps_hue_and_clears_every_bar(self):
        catalog = self.broken_catalog()
        themes = audit.load_themes(catalog)
        results = audit.evaluate(themes, shipped_roles())
        proposals = audit.propose_corrections(themes, results, shipped_roles())
        destructive = proposals["blue"]["state.destructive.onDark"]
        self.assertIsNotNone(destructive["new"])
        old_hue = audit.rgb_to_oklch(audit.hex_rgba(destructive["old"]))[2]
        new_hue = audit.rgb_to_oklch(audit.hex_rgba(destructive["new"]))[2]
        self.assertLess(audit.hue_distance(old_hue, new_hue), 3.0)

        text = json.dumps(catalog, indent=2)
        patched, applied = audit.apply_corrections(text, proposals)
        self.assertEqual(applied, sum(1 for leaves in proposals.values()
                                      for info in leaves.values() if info["new"]))
        self.assertEqual(len(patched), len(text))  # same-length substitution
        rerun = audit.evaluate(audit.load_themes(json.loads(patched)), shipped_roles())
        self.assertEqual([r.check.check_id for r in rerun
                          if not r.passed and r.check.kind != "state-fill"], [])

    def test_correction_is_minimal(self):
        panel = audit.hex_rgba("#24272E")  # blue surface.elevated
        original = audit.hex_rgba("#E2644F")  # 4.39:1 on it before UXD015H
        self.assertLess(audit.contrast(original, panel), 4.5)
        corrected = audit.correct_color(original, [(panel, 1.0, 4.5)])
        self.assertGreaterEqual(audit.contrast(corrected, panel), 4.5)
        self.assertLessEqual(max(abs(a - b) for a, b in zip(corrected[:3], original[:3])), 8)

    def test_apply_refuses_a_stale_proposal(self):
        text = json.dumps(self.broken_catalog(), indent=2)
        stale = {"blue": {"ink.muted": {"old": "#000000", "new": "#FFFFFF"}}}
        with self.assertRaises(ValueError):
            audit.apply_corrections(text, stale)


class CommandLineTests(unittest.TestCase):
    def test_cli_writes_matrix_summary_and_passes_check(self):
        with tempfile.TemporaryDirectory() as directory:
            completed = subprocess.run(
                [sys.executable, str(SCRIPT), "--out-dir", directory, "--check"],
                capture_output=True, text=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
            out = Path(directory)
            self.assertTrue((out / "contrast-matrix.csv").exists())
            self.assertIn("Documented exceptions", (out / "summary.md").read_text())
            counts = json.loads((out / "failure-counts.json").read_text())
            self.assertEqual(sum(v["fail"] for v in counts.values()), 0)


if __name__ == "__main__":
    unittest.main()
