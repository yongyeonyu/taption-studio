import copy
import hashlib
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
    ai_settings_tab_identifier,
    build_inventory,
    build_run_manifest,
    enum_cases,
    ipad_menu_identifier,
    markdown_report,
    parse_accessibility_identifiers,
    phone_action_identifier,
    special_button_identifier,
    swift_catalogs,
    serialize_inventory,
    validate_qe_manifest,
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
        self.assertEqual(
            catalogs["ai_settings_tab_cases"],
            ["apiKeys", "agentConnection", "apiConnection", "subtitleLearning", "correctionNotes"],
        )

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
        self.assertEqual(
            [
                ai_settings_tab_identifier(case)
                for case in swift_catalogs(REPO_ROOT)["ai_settings_tab_cases"]
            ],
            [
                "button.settings.ai.tab.api_keys",
                "button.settings.ai.tab.providers",
                "button.settings.ai.tab.api_connection",
                "button.settings.ai.tab.subtitleLearning",
                "button.settings.ai.tab.correctionNotes",
            ],
        )

    def test_templated_identifiers_reconcile_through_stable_prefix_selectors(self) -> None:
        payload = build_inventory(REPO_ROOT)
        templated_rows = [
            row
            for row in payload["inventory"]
            if "\\(" in row["control_identifier"]
        ]
        self.assertTrue(templated_rows)
        prefix_covered = [
            row
            for row in templated_rows
            if row["named_xcuitest_selectors"]
        ]
        self.assertTrue(prefix_covered)
        self.assertTrue(
            any(
                row["control_identifier"] == "button.nle_clip.\\(block.id)"
                and row["source_test_status"] == "covered_by_named_test"
                for row in prefix_covered
            )
        )
        for row in prefix_covered:
            prefix = row["control_identifier"].split("\\(", 1)[0]
            self.assertTrue(prefix)
            self.assertTrue(
                any(
                    selector["file"].startswith("ios/TaptionUITests/")
                    and selector["test"].startswith("test")
                    for selector in row["named_xcuitest_selectors"]
                )
            )

    def test_inventory_reads_uikit_setter_and_swiftui_but_not_comparisons(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "ios/Taption/Input.swift"
            source.parent.mkdir(parents=True)
            source.write_text(
                'view.accessibilityIdentifier = "field.decor.text"\n'
                'Text("x").accessibilityIdentifier("label.demo")\n'
                'if view.accessibilityIdentifier == "ignored" {}\n'
            )
            found, _ = parse_accessibility_identifiers(root)
            self.assertEqual(set(found), {"field.decor.text", "label.demo"})

    def test_inventory_is_mechanically_reconciled_and_fail_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        summary = payload["summary"]
        self.assertEqual(payload["request_id"], REQUEST_ID)
        self.assertEqual(summary["source_integrity_status"], "PASS")
        self.assertEqual(summary["total_inventory_rows"], len(payload["inventory"]))
        self.assertEqual(
            summary["actionable_rows"],
            sum(row["actionable"] for row in payload["inventory"]),
        )
        self.assertEqual(
            summary["actionable_named_test_case_count"],
            sum(
                row["actionable"] and row["source_test_status"] == "covered_by_named_test"
                for row in payload["inventory"]
            ),
        )
        self.assertGreaterEqual(summary["source_literal_identifier_count"], 300)
        self.assertEqual(summary["catalog_action_counts"]["special_buttons"], 16)
        self.assertEqual(summary["catalog_action_counts"]["ai_settings_tabs"], 5)
        self.assertGreater(summary["actionable_rows"], 100)
        # The source inventory reports uncovered controls separately from executed tests.
        # Reject any new gap, including loss of an existing named UI selector.
        checks = json.loads(Path(__file__).with_name("qe_device_checks.json").read_text())
        reviewed = {}
        for check in checks:
            self.assertTrue(check["check"].strip())
            for identifier, route in check["controls"].items():
                self.assertNotIn(identifier, reviewed)
                self.assertIn(route, {"manual", "external"})
                reviewed[identifier] = route
        gaps = {row["control_identifier"]: row["execution_classification"]
                for row in payload["inventory"] if row["actionable"] and not row["named_xcuitest_selectors"]}
        self.assertEqual(summary["actionable_without_named_test_case_count"], len(gaps))
        self.assertEqual(payload["gates"]["named_xcuitest_reconciliation"], "PARTIAL" if gaps else "PASS")
        self.assertEqual({k: v for k, v in gaps.items() if reviewed.get(k) != v}, {})
        self.assertEqual(summary["rendered_ipad_hierarchy_status"], "UNVERIFIED")
        self.assertEqual(summary["physical_execution_status"], "NOT_RUN")
        identifiers = [row["control_identifier"] for row in payload["inventory"]]
        self.assertEqual(len(identifiers), len(set(identifiers)))
        self.assertTrue(any(row["control_identifier"] == "button.phone_more_menu.fcpxml_ipad" and row["conditional_route"] for row in payload["inventory"]))
        self.assertTrue(any(row["control_identifier"] == "button.special.cut_subtitle" and row["conditional_route"] for row in payload["inventory"]))
        self.assertTrue(any(row["source_test_status"] == "covered_by_named_test" for row in payload["inventory"]))
        self.assertEqual(summary["qe_manifest_validation_status"], "PASS")
        self.assertEqual(summary["qe_manifest_validation_error_count"], 0)

        for row in payload["inventory"]:
            self.assertTrue(row["owner_scope"])
            self.assertEqual(row["owner_scope_status"], "resolved")
            self.assertFalse(row["owner_scope_ambiguous"])
            self.assertTrue(row["resolved_device_scope"])
            self.assertEqual(row["device_scope_status"], "resolved")
            self.assertFalse(row["device_scope_ambiguous"])
            self.assertTrue(row["first_unverified_gate"])
            if row["actionable"]:
                self.assertTrue(
                    row["named_xcuitest_selectors"]
                    or row["execution_classification"]
                    in {"manual", "device", "external", "blocked"}
                )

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
                mapping["test"] == "testHelpIsAPopupWithItsLegalDocuments"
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

    def test_missing_test_selector_fails_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        broken = copy.deepcopy(payload)
        row = next(
            row
            for row in broken["inventory"]
            if row["named_xcuitest_selectors"]
        )
        row["named_xcuitest_selectors"][0]["test"] = "testMissingFromCatalog"

        validation = validate_qe_manifest(broken)

        self.assertEqual(validation["status"], "FAIL")
        self.assertTrue(
            any(error["code"] == "missing_test_selector" for error in validation["errors"])
        )

    def test_duplicate_case_id_fails_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        broken = copy.deepcopy(payload)
        broken["inventory"][1]["case_id"] = broken["inventory"][0]["case_id"]

        validation = validate_qe_manifest(broken)

        self.assertEqual(validation["status"], "FAIL")
        self.assertTrue(
            any(error["code"] == "duplicate_case_id" for error in validation["errors"])
        )

    def test_ambiguous_owner_and_device_scope_fail_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        broken = copy.deepcopy(payload)
        broken["inventory"][0]["owner_scope"] = ["owner:a", "owner:b"]
        broken["inventory"][0]["owner_scope_status"] = "ambiguous"
        broken["inventory"][1]["device_scope"] = ["iPad", "Mac"]

        validation = validate_qe_manifest(broken)

        self.assertEqual(validation["status"], "FAIL")
        codes = {error["code"] for error in validation["errors"]}
        self.assertIn("ambiguous_owner_scope", codes)
        self.assertIn("ambiguous_device_scope", codes)

    def test_actionable_without_classification_fails_closed(self) -> None:
        payload = build_inventory(REPO_ROOT)
        broken = copy.deepcopy(payload)
        row = next(row for row in broken["inventory"] if row["actionable"])
        row["named_xcuitest_selectors"] = []
        row["named_xcuitest_selector"] = None
        row["named_xcuitest_cases"] = []
        row["source_test_status"] = "no_named_test_case"
        row["execution_classification"] = None

        validation = validate_qe_manifest(broken)

        self.assertEqual(validation["status"], "FAIL")
        self.assertTrue(
            any(
                error["code"] == "actionable_row_without_execution_classification"
                for error in validation["errors"]
            )
        )

    def test_run_manifest_is_deterministic_and_binds_inventory_hash(self) -> None:
        payload = build_inventory(REPO_ROOT)
        first = build_run_manifest(payload)
        second = build_run_manifest(payload)

        self.assertEqual(first, second)
        self.assertEqual(first["schema"], "taption.qe_surface_matrix.run_manifest.v1")
        self.assertEqual(
            first["live_readback"]["total_rows"],
            payload["summary"]["total_inventory_rows"],
        )
        self.assertEqual(
            first["live_readback"]["actionable_rows"],
            payload["summary"]["actionable_rows"],
        )
        self.assertEqual(
            first["live_readback"]["named_xcuitest_mapping_rows"],
            payload["summary"]["actionable_named_test_case_count"],
        )
        self.assertEqual(
            first["inventory_artifact"]["sha256"],
            hashlib.sha256(serialize_inventory(payload)).hexdigest(),
        )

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
            run_manifest = json.loads((Path(directory) / "run-manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(run_manifest["status"], "SOURCE_VALIDATED")
            self.assertEqual(run_manifest["validation"]["status"], "PASS")
        after = subprocess.run(["git", "status", "--short"], cwd=REPO_ROOT, text=True, capture_output=True, check=True).stdout
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
