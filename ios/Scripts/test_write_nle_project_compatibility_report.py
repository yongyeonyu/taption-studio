#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_nle_project_compatibility_report.py"


class NLEProjectCompatibilityReportWriterTests(unittest.TestCase):
    def test_writer_emits_local_package_and_fcpxml_pass_report(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "nle-compatibility.json"
            fixture_dir = Path(temp) / "fixture"
            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(REPO_ROOT),
                    "--fixture-dir",
                    str(fixture_dir),
                    "--keep-fixture",
                    "--output",
                    str(output),
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            payload = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(payload["schema"], "taption.nle_project_compatibility_report.v1")
        self.assertEqual(payload["status"], "local_reports_passed_device_touch_pending")
        self.assertFalse(payload["connected_device_multiclip_touch_proof_present"])
        self.assertEqual(
            payload["blocked_external_gates"],
            ["connected_device_multiclip_touch_proof_missing"],
        )
        for section_name in ["taption_native_package", "fcpxml"]:
            section = payload[section_name]
            self.assertEqual(section["validator_status"], "passed")
            self.assertEqual(section["round_trip_loss_count"], 0)
            self.assertEqual(section["media_relink_status"], "passed")
            self.assertEqual(section["clip_order_status"], "passed")
            self.assertEqual(section["clip_boundary_status"], "passed")
            self.assertEqual(section["timeline_timebase_status"], "passed")
            self.assertEqual(section["caption_text_status"], "passed")
            self.assertEqual(section["caption_timing_status"], "passed")
            self.assertRegex(section["source_document_sha256"], r"^[0-9a-f]{64}$")
            self.assertRegex(section["generated_document_sha256"], r"^[0-9a-f]{64}$")
        self.assertEqual(payload["fcpxml"]["format_version"], "1.10")
        self.assertEqual(
            payload["fcpxml"]["manual_app_import_status"],
            "not_run_external_app_required",
        )
        production = payload["production_fcpxml_exporter_contract"]
        self.assertEqual(production["validator_status"], "passed")
        self.assertEqual(production["round_trip_loss_count"], 0)
        self.assertEqual(
            production["manual_app_import_status"],
            "not_run_external_app_required",
        )
        self.assertTrue(production["contract_checks"]["swift_exporter_make_xml_present"])
        self.assertTrue(production["contract_checks"]["xctest_relative_media_reference_present"])
        self.assertTrue(production["contract_checks"]["xctest_source_timecode_present"])
        self.assertTrue(production["contract_checks"]["xctest_uhd_format_present"])
        format_gates = payload["undocumented_project_format_gates"]
        for gate_name in ["lumafusion_lfpackage", "vllo_project"]:
            gate = format_gates[gate_name]
            self.assertEqual(gate["status"], "blocked_undocumented_project_format")
            self.assertFalse(gate["native_project_compatibility_claimed"])
            self.assertFalse(gate["private_bundle_synthesis_allowed"])
            self.assertEqual(gate["allowed_workflows"], ["rendered_video", "srt_sidecar", "fcpxml_sidecar"])
            self.assertEqual(
                gate["required_to_unblock"],
                [
                    "documented_schema",
                    "vendor_permission",
                    "accepted_user_owned_export_samples",
                ],
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
