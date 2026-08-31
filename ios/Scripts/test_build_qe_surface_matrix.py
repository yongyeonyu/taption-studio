import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/build_qe_surface_matrix.py"
sys.path.insert(0, str(SCRIPT.parent))

from build_qe_surface_matrix import (  # noqa: E402
    GROUPS,
    REQUEST_ID,
    build_inventory,
    enum_cases,
    ipad_menu_identifier,
    markdown_report,
    phone_action_identifier,
    special_button_identifier,
    swift_catalogs,
)


class BuildQESurfaceMatrixTests(unittest.TestCase):
    def test_current_source_catalogs_have_expected_partition(self) -> None:
        catalogs = swift_catalogs(REPO_ROOT)
        self.assertEqual(len(catalogs["special_button_cases"]), 16)
        self.assertEqual(len(set(catalogs["special_button_cases"])), 16)
        self.assertEqual(
            len(catalogs["pad_left_item_cases"]),
            6,
        )
        self.assertEqual(
            len(catalogs["pad_right_item_cases"]),
            6,
        )
        self.assertEqual(
            set(catalogs["pad_left_item_cases"] + catalogs["pad_right_item_cases"]),
            {"exit", "openFiles", "openVideo", "openProject", "save", "subtitleExport", "voice", "youTubeChapters", "style", "stt", "settings", "help"},
        )
        self.assertEqual(len(catalogs["phone_tab_item_cases"]), 5)
        self.assertEqual(len(catalogs["phone_more_item_cases"]), 13)

    def test_catalog_identifiers_are_stable_and_distinct_by_surface(self) -> None:
        catalogs = swift_catalogs(REPO_ROOT)
        special_ids = [special_button_identifier(case) for case in catalogs["special_button_cases"]]
        ipad_ids = [ipad_menu_identifier(case) for case in catalogs["pad_left_item_cases"] + catalogs["pad_right_item_cases"]]
        phone_ids = [phone_action_identifier(case) for case in catalogs["phone_tab_item_cases"] + catalogs["phone_more_item_cases"]]
        self.assertEqual(len(set(special_ids)), 16)
        self.assertEqual(len(set(ipad_ids)), 12)
        self.assertEqual(len(set(phone_ids)), 18)
        self.assertIn("button.special.cut_subtitle", special_ids)
        self.assertIn("button.project_menu", ipad_ids)
        self.assertIn("File", phone_ids)
        self.assertIn("button.phone_more_menu.fcpxml_ipad", phone_ids)

    def test_inventory_is_mechanically_reconciled_and_fail_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        summary = payload["summary"]
        self.assertEqual(payload["request_id"], REQUEST_ID)
        self.assertEqual(summary["source_integrity_status"], "PASS")
        self.assertGreaterEqual(summary["source_literal_identifier_count"], 300)
        self.assertEqual(summary["catalog_action_counts"]["special_buttons"], 16)
        self.assertGreater(summary["actionable_rows"], 100)
        self.assertGreater(summary["actionable_without_named_test_case_count"], 0)
        self.assertEqual(summary["rendered_ipad_hierarchy_status"], "UNVERIFIED")
        self.assertEqual(summary["physical_execution_status"], "NOT_RUN")
        identifiers = [row["control_identifier"] for row in payload["inventory"]]
        self.assertEqual(len(identifiers), len(set(identifiers)))
        self.assertTrue(any(row["control_identifier"] == "button.phone_more_menu.fcpxml_ipad" and row["conditional_route"] for row in payload["inventory"]))
        self.assertTrue(any(row["control_identifier"] == "button.special.cut_subtitle" and row["conditional_route"] for row in payload["inventory"]))
        self.assertTrue(any(row["source_test_status"] == "covered_by_named_test" for row in payload["inventory"]))

    def test_category_reconciliation_is_stable_and_fail_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        groups = payload["group_reconciliation"]

        self.assertEqual([item["group"] for item in groups], list(GROUPS))
        self.assertEqual(
            sum(item["inventory_rows"] for item in groups),
            payload["summary"]["total_inventory_rows"],
        )
        self.assertEqual(
            sum(item["actionable_rows"] for item in groups),
            payload["summary"]["actionable_rows"],
        )
        self.assertEqual(
            payload["summary"]["group_reconciliation_status"],
            "OPEN",
        )
        self.assertEqual(
            payload["summary"]["group_reconciliation_blocked_group_count"],
            len(groups),
        )
        for item in groups:
            self.assertEqual(item["reconciliation_status"], "OPEN")
            self.assertFalse(item["release_ready"])
            self.assertEqual(item["rendered_ipad_hierarchy_status"], "UNVERIFIED")
            self.assertEqual(item["execution_status"], "NOT_RUN")
            self.assertTrue(item["blocking_reasons"])
            self.assertEqual(
                item["named_xcuitest_case_count"],
                len(item["named_xcuitest_cases"]),
            )

        for item in groups:
            mappings = item["named_xcuitest_cases"]
            self.assertEqual(
                len(mappings),
                len({(mapping["file"], mapping["test"]) for mapping in mappings}),
            )
        named_mappings = [
            mapping
            for item in groups
            for mapping in item["named_xcuitest_cases"]
        ]
        self.assertTrue(named_mappings)
        self.assertTrue(
            any(
                mapping["test"] == "testHelpButtonOpensHelpScreen"
                for mapping in named_mappings
            )
        )

    def test_markdown_report_contains_category_gate_and_named_mapping_counts(self) -> None:
        payload = build_inventory(REPO_ROOT)
        report = markdown_report(payload)

        self.assertIn("## Category reconciliation", report)
        self.assertIn("| Group | Rows | Actionable | Named rows |", report)
        self.assertIn("fail-closed", report)
        self.assertIn("| app_shell_home_project_lifecycle |", report)

    def test_optional_rendered_hierarchy_marks_presence_without_promoting_execution(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            hierarchy = Path(directory) / "ipad.debugDescription.txt"
            hierarchy.write_text(
                "button.special.cut_subtitle\nbutton.phone_more_menu.fcpxml_ipad\n",
                encoding="utf-8",
            )
            payload = build_inventory(REPO_ROOT, hierarchy)

        statuses = {
            row["control_identifier"]: row["rendered_ipad_hierarchy_status"]
            for row in payload["inventory"]
        }
        self.assertEqual(statuses["button.special.cut_subtitle"], "present")
        self.assertEqual(statuses["button.phone_more_menu.fcpxml_ipad"], "present")
        self.assertIn("missing", set(statuses.values()))
        self.assertEqual(payload["summary"]["physical_execution_status"], "NOT_RUN")

    def test_cli_writes_json_and_markdown_without_mutating_source(self) -> None:
        before = subprocess.run(["git", "status", "--short"], cwd=REPO_ROOT, text=True, capture_output=True, check=True).stdout
        with tempfile.TemporaryDirectory() as directory:
            completed = subprocess.run(
                [sys.executable, str(SCRIPT), "--repo-root", str(REPO_ROOT), "--output-dir", directory],
                cwd=REPO_ROOT,
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            payload = json.loads((Path(directory) / "inventory.json").read_text(encoding="utf-8"))
            self.assertEqual(payload["schema"], "taption.qe_surface_matrix.v1")
            self.assertTrue((Path(directory) / "inventory.md").is_file())
        after = subprocess.run(["git", "status", "--short"], cwd=REPO_ROOT, text=True, capture_output=True, check=True).stdout
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
