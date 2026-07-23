#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import build_localization as bl  # noqa: E402


def entry(
    variable: str = "openFilesMenuTitle",
    source: str = "File",
    **overrides: str,
) -> dict:
    result = {
        "variable": variable,
        "source": source,
        "screen": "home",
        "eng": source,
        "kor": "파일",
        "jpn": "N/A",
        "spa": "N/A",
        "fra": "N/A",
        "deu": "N/A",
        "por": "N/A",
        "hin": "N/A",
        "zho": "N/A",
    }
    result.update(overrides)
    return result


def write_screen(root: Path, screen: str, entries: list[dict]) -> Path:
    path = root / "Language" / "screens" / f"{screen}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(
            {"schemaVersion": 2, "screen": screen, "entries": entries},
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    return path


class BuildLocalizationTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_language_prefixes_match_owner_contract(self) -> None:
        self.assertEqual(
            bl.LANGUAGE_FIELDS,
            ("eng", "kor", "jpn", "spa", "fra", "deu", "por", "hin", "zho"),
        )
        self.assertEqual(bl.LANG_FIELD_TO_LPROJ["jpn"], "ja")
        self.assertEqual(bl.LANG_FIELD_TO_LPROJ["zho"], "zh-Hans")

    def test_catalog_requires_every_language_field(self) -> None:
        invalid = entry()
        invalid.pop("por")
        write_screen(self.root, "home", [invalid])
        with self.assertRaisesRegex(ValueError, "needs por"):
            bl.load_catalog(self.root)

    def test_english_base_cannot_be_na(self) -> None:
        write_screen(self.root, "home", [entry(eng="N/A")])
        with self.assertRaisesRegex(ValueError, "English base cannot be N/A"):
            bl.load_catalog(self.root)

    def test_na_is_not_emitted_as_visible_text(self) -> None:
        entries = [entry()]
        self.assertIn('"File" = "File";', bl.render_strings(entries, "eng"))
        self.assertIn('"File" = "파일";', bl.render_strings(entries, "kor"))
        self.assertNotIn('"File"', bl.render_strings(entries, "jpn"))
        self.assertNotIn("N/A", bl.render_strings(entries, "jpn"))

    def test_key_source_and_variable_are_generated(self) -> None:
        entries = [entry(key="menu.file")]
        rendered = bl.render_strings(entries, "kor")
        self.assertIn('"openFilesMenuTitle" = "파일";', rendered)
        self.assertIn('"menu.file" = "파일";', rendered)
        self.assertIn('"File" = "파일";', rendered)

    def test_emit_source_false_prevents_source_collision(self) -> None:
        entries = [
            entry(
                variable="subtitleStyleMoveRightTitle",
                source="Move Right",
                key="subtitle_style.move_right",
                emitSource=False,
                kor="오른쪽으로 이동",
            )
        ]
        rendered = bl.render_strings(entries, "kor")
        self.assertIn('"subtitle_style.move_right" = "오른쪽으로 이동";', rendered)
        self.assertNotIn('"Move Right"', rendered)

    def test_runtime_payload_has_stable_signature(self) -> None:
        entries = [entry()]
        first = bl.runtime_payload(entries)
        second = bl.runtime_payload(entries)
        self.assertEqual(first["signature"], second["signature"])
        self.assertEqual(first["entries"][0]["eng"], "File")

    def test_write_and_check_cover_all_languages_and_manifest(self) -> None:
        write_screen(self.root, "home", [entry()])
        self.assertEqual(bl.cmd_write(self.root), 0)
        self.assertEqual(bl.cmd_check(self.root), 0)
        for lproj in bl.LANG_FIELD_TO_LPROJ.values():
            self.assertTrue(
                (
                    self.root
                    / "ios"
                    / "Taption"
                    / "Resources"
                    / f"{lproj}.lproj"
                    / "Localizable.strings"
                ).exists()
            )
        self.assertTrue(
            (
                self.root
                / "ios"
                / "Taption"
                / "Resources"
                / "LanguageCatalog.json"
            ).exists()
        )

    def test_check_detects_stale_generated_resource(self) -> None:
        write_screen(self.root, "home", [entry()])
        bl.cmd_write(self.root)
        path = (
            self.root
            / "ios"
            / "Taption"
            / "Resources"
            / "ko.lproj"
            / "Localizable.strings"
        )
        path.write_text('"File" = "오래된 값";\n', encoding="utf-8")
        self.assertEqual(bl.cmd_check(self.root), 1)

    def test_duplicate_variables_fail_closed(self) -> None:
        write_screen(self.root, "home", [entry()])
        write_screen(self.root, "settings", [entry()])
        with self.assertRaisesRegex(ValueError, "duplicate variable"):
            bl.load_catalog(self.root)


if __name__ == "__main__":
    unittest.main()
