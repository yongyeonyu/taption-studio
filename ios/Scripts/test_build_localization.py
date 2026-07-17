#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import build_localization as bl  # noqa: E402


def write_json(path: Path, namespace: str, language_id: str, entries: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(
            {"schemaVersion": 1, "languageID": language_id, "namespace": namespace, "entries": entries},
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )


class BuildLocalizationTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.lang = self.root / "ios" / "Taption" / "language"
        self.res = self.root / "ios" / "Taption" / "Resources"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write_strings(self, lproj: str, body: str) -> Path:
        p = self.res / f"{lproj}.lproj" / "Localizable.strings"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(body, encoding="utf-8")
        return p

    # --- parsing ---------------------------------------------------------
    def test_parse_strings_ignores_comments_and_blanks(self) -> None:
        p = self.write_strings(
            "ko",
            '/* a comment */\n"File" = "파일";\n\n"menu.file" = "파일";\n',
        )
        self.assertEqual(bl.parse_strings(p), [("File", "파일"), ("menu.file", "파일")])

    def test_parse_strings_handles_escaped_quotes(self) -> None:
        p = self.write_strings("ko", '"say \\"hi\\"" = "\\"안녕\\"";\n')
        self.assertEqual(bl.parse_strings(p), [('say "hi"', '"안녕"')])

    # --- entry emission --------------------------------------------------
    def test_entry_emits_both_key_and_source_lines(self) -> None:
        lines = bl.emit_lines_for_entry({"key": "menu.file", "source": "File", "target": "파일"})
        self.assertEqual(lines, [("menu.file", "파일"), ("File", "파일")])

    def test_entry_without_target_emits_nothing(self) -> None:
        self.assertEqual(bl.emit_lines_for_entry({"key": "menu.file", "source": "File"}), [])

    def test_entry_needs_key_or_source(self) -> None:
        with self.assertRaises(ValueError):
            bl.emit_lines_for_entry({"target": "파일"})

    def test_emit_source_false_emits_key_line_only(self) -> None:
        # 'Move Right' source is shared with another control -> key-only.
        lines = bl.emit_lines_for_entry(
            {"key": "subtitle_style.move_right", "source": "Move Right", "target": "오른쪽으로 이동", "emitSource": False}
        )
        self.assertEqual(lines, [("subtitle_style.move_right", "오른쪽으로 이동")])

    # --- overlay merge ---------------------------------------------------
    def test_overlay_overrides_base_and_preserves_legacy(self) -> None:
        self.write_strings("ko", '"legacy" = "레거시";\n"File" = "OLD";\n"menu.file" = "OLD";\n')
        write_json(
            self.lang / "kor" / "kor_main_menu.json",
            "main.menu", "ko",
            [{"key": "menu.file", "source": "File", "target": "파일"}],
        )
        pairs = dict(bl.merged_pairs(self.root, "kor"))
        self.assertEqual(pairs["legacy"], "레거시")   # untouched legacy preserved
        self.assertEqual(pairs["File"], "파일")        # source line overridden
        self.assertEqual(pairs["menu.file"], "파일")   # key line overridden

    def test_new_json_entry_appends_when_absent_from_base(self) -> None:
        self.write_strings("ko", '"legacy" = "레거시";\n')
        write_json(
            self.lang / "kor" / "kor_extra.json",
            "extra", "ko",
            [{"key": "extra.new", "source": "Brand New", "target": "신규"}],
        )
        pairs = dict(bl.merged_pairs(self.root, "kor"))
        self.assertEqual(pairs["extra.new"], "신규")
        self.assertEqual(pairs["Brand New"], "신규")

    # --- check / write ---------------------------------------------------
    def test_check_detects_drift(self) -> None:
        self.write_strings("ko", '"File" = "앨범";\n"menu.file" = "앨범";\n')  # shipped drifted
        write_json(
            self.lang / "kor" / "kor_main_menu.json",
            "main.menu", "ko",
            [{"key": "menu.file", "source": "File", "target": "파일"}],
        )
        self.assertEqual(bl.cmd_check(self.root), 1)  # json != shipped

    def test_check_passes_when_reconciled(self) -> None:
        self.write_strings("ko", '"File" = "파일";\n"menu.file" = "파일";\n')
        write_json(
            self.lang / "kor" / "kor_main_menu.json",
            "main.menu", "ko",
            [{"key": "menu.file", "source": "File", "target": "파일"}],
        )
        self.assertEqual(bl.cmd_check(self.root), 0)

    def test_write_preserves_comments_and_updates_in_place(self) -> None:
        self.write_strings(
            "ko",
            '/* section A */\n"File" = "OLD";\n\n/* keep me */\n"Move Right" = "오른쪽 이동";\n',
        )
        write_json(
            self.lang / "kor" / "kor_a.json", "a", "ko",
            [
                {"key": "menu.file", "source": "File", "target": "파일"},  # updates "File" in place
                {"key": "s.move_right", "source": "Move Right", "target": "오른쪽으로 이동", "emitSource": False},
            ],
        )
        bl.cmd_write(self.root, "kor")
        text = (self.res / "ko.lproj" / "Localizable.strings").read_text(encoding="utf-8")
        self.assertIn("/* section A */", text)      # comments preserved
        self.assertIn("/* keep me */", text)
        pairs = dict(bl.parse_strings(self.res / "ko.lproj" / "Localizable.strings"))
        self.assertEqual(pairs["File"], "파일")               # in-place value update
        self.assertEqual(pairs["Move Right"], "오른쪽 이동")   # shared source NOT clobbered
        self.assertEqual(pairs["s.move_right"], "오른쪽으로 이동")  # keyed line appended
        self.assertEqual(pairs["menu.file"], "파일")          # new key appended

    def test_write_is_noop_on_reconciled_pairs(self) -> None:
        self.write_strings("ko", '"File" = "파일";\n"menu.file" = "파일";\n')
        write_json(
            self.lang / "kor" / "kor_main_menu.json",
            "main.menu", "ko",
            [{"key": "menu.file", "source": "File", "target": "파일"}],
        )
        before = dict(bl.parse_strings(self.res / "ko.lproj" / "Localizable.strings"))
        bl.cmd_write(self.root, "kor")
        after = dict(bl.parse_strings(self.res / "ko.lproj" / "Localizable.strings"))
        self.assertEqual(before, after)

    # --- coverage report -------------------------------------------------
    def test_report_counts_missing_against_english_master(self) -> None:
        write_json(
            self.lang / "eng" / "eng_main.json",
            "main.menu", "en",
            [
                {"key": "menu.file", "source": "File", "target": "File"},
                {"key": "menu.exit", "source": "Exit", "target": "Exit"},
            ],
        )
        write_json(
            self.lang / "kor" / "kor_main.json",
            "main.menu", "ko",
            [{"key": "menu.file", "source": "File", "target": "파일"}],  # Exit missing
        )
        self.write_strings("ko", '"File" = "파일";\n"menu.file" = "파일";\n')
        # report returns 0 and does not raise; drift/gap surfaced via stdout
        self.assertEqual(bl.cmd_report(self.root), 0)

    # --- language discovery ---------------------------------------------
    def test_authored_languages_only_lists_known_nonempty_folders(self) -> None:
        write_json(self.lang / "kor" / "a.json", "n", "ko", [{"key": "x", "target": "y"}])
        (self.lang / "xxx").mkdir(parents=True)  # unknown code -> ignored
        (self.lang / "jpn").mkdir(parents=True)  # empty -> ignored
        self.assertEqual(bl.authored_languages(self.root), ["kor"])

    def test_lang_folder_maps_to_lproj(self) -> None:
        self.assertEqual(bl.LANG_FOLDER_TO_LPROJ["kor"], "ko")
        self.assertEqual(bl.LANG_FOLDER_TO_LPROJ["jpn"], "ja")
        self.assertEqual(bl.LANG_FOLDER_TO_LPROJ["zho"], "zh-Hans")


if __name__ == "__main__":
    unittest.main()
