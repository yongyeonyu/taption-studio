#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("audit_app_store_connect_account_probe.py")


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def write_project_target(root: Path, version: str, build: str) -> None:
    write(
        root / "ios/taption.xcodeproj/project.pbxproj",
        "\n".join([
            "buildSettings = {",
            f"  CURRENT_PROJECT_VERSION = {build};",
            f"  MARKETING_VERSION = {version};",
            "};",
        ]),
    )


def run_audit(root: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(root), *extra],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class AppStoreConnectAccountProbeAuditTests(unittest.TestCase):
    def make_probe(
        self,
        root: Path,
        *,
        version: str = "01.00.55",
        build: str = "112",
        text_created: bool = False,
        all_fields: bool = False,
        build_log_valid: bool = True,
        write_build_log: bool = True,
        project_version: str | None = None,
        project_build: str | None = None,
    ) -> Path:
        write_project_target(root, project_version or version, project_build or build)
        build_log = root / "ios/Reports/Logs/build.log"
        text_log = root / "ios/Reports/Logs/text.log"
        delivery_uuid = "1e2015b1-f9dc-43dd-b762-c4a298afdade"
        if write_build_log and build_log_valid:
            write(
                build_log,
                "\n".join([
                    "=                BUILD-STATUS: VALID",
                    f"=               DELIVERY-UUID: {delivery_uuid}",
                    "=               IMPORT-STATUS: VALID",
                    "=     IS-ON-APP-STORE-CONNECT: true",
                    "altool_build_status_rc=0",
                ]),
            )
        elif write_build_log:
            write(
                build_log,
                "\n".join([
                    "ERROR: Expected delivery ID argument is missing, --delivery-id. (29)",
                    "ERROR: ExitFailure (31)",
                    "altool_build_status_rc=1",
                ]),
            )
        if text_created:
            write(text_log, f"Downloaded App Store Text for appleID 6776651515, version {version} and iOS App.")
        else:
            write(
                text_log,
                f"Failed to get App Store Text for appleID 6776651515, version {version} and iOS App. "
                "Verify that App Store Text for this version has been created.",
            )
        proof = root / "docs/validation_evidence/account_probe.json"
        fields = {
            "metadata_verified": all_fields,
            "privacy_answers_verified": all_fields,
            "screenshots_verified": all_fields,
            "review_notes_verified": all_fields,
            "paid_pricing_tier_verified": all_fields,
        }
        write(
            proof,
            json.dumps({
                "probe_mode": "read_only",
                "apple_id": "6776651515",
                "bundle_id": "com.taption.app",
                "version": version,
                "build": build,
                "delivery_uuid": delivery_uuid,
                "build_status": {
                    "status": "VALID",
                    "import_status": "VALID",
                    "is_on_app_store_connect": True,
                    "log_path": "ios/Reports/Logs/build.log",
                    "summary_excerpt": (
                        f"BUILD-STATUS: VALID; DELIVERY-UUID: {delivery_uuid}; "
                        "IMPORT-STATUS: VALID; IS-ON-APP-STORE-CONNECT: true"
                    ),
                },
                "app_store_text_download": {
                    "version_text_created": text_created,
                    "log_path": "ios/Reports/Logs/text.log",
                    "failure_excerpt": (
                        "" if text_created else
                        f"Failed to get App Store Text for appleID 6776651515, version {version} and iOS App. "
                        "Verify that App Store Text for this version has been created."
                    ),
                },
                "account_side_fields": fields,
                "account_side_closeout_ready": text_created and all_fields,
            }),
        )
        return proof

    def test_current_probe_fails_closed_when_account_probe_targets_stale_version(self) -> None:
        completed = run_audit(Path(__file__).resolve().parents[2])

        self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertFalse(payload["safely_blocked"])
        self.assertEqual(payload["facts"]["version"], "01.00.56")
        self.assertEqual(payload["facts"]["build"], "113")
        self.assertEqual(payload["facts"]["current_version"], "01.00.63")
        self.assertEqual(payload["facts"]["current_build"], "120")
        self.assertFalse(payload["gates"]["proof_matches_current_version_target"])
        self.assertEqual(
            payload["findings"],
            [{
                "gate": "proof_matches_current_version_target",
                "expected": {"version": "01.00.63", "build": "120"},
                "actual": {"version": "01.00.56", "build": "113"},
            }],
        )
        self.assertFalse(payload["gates"]["app_store_text_version_created"])
        self.assertTrue(payload["gates"]["build_status_tracked_evidence_confirms_valid"])

    def test_missing_version_text_blocks_even_when_build_is_valid(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof = self.make_probe(root)
            completed = run_audit(root, "--proof", str(proof), "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertIn("metadata_verified", payload["facts"]["missing_account_fields"])
        self.assertTrue(payload["gates"]["proof_matches_current_version_target"])

    def test_stale_version_text_probe_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof = self.make_probe(
                root,
                version="01.00.56",
                build="113",
                project_version="01.00.63",
                project_build="120",
            )
            completed = run_audit(root, "--proof", str(proof))

        self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertFalse(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["proof_matches_current_version_target"])
        self.assertEqual(payload["facts"]["current_version"], "01.00.63")
        self.assertEqual(payload["facts"]["current_build"], "120")
        self.assertIn(
            {
                "gate": "proof_matches_current_version_target",
                "expected": {"version": "01.00.63", "build": "120"},
                "actual": {"version": "01.00.56", "build": "113"},
            },
            payload["findings"],
        )

    def test_missing_ignored_build_log_uses_tracked_summary_excerpt(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof = self.make_probe(root, write_build_log=False)
            completed = run_audit(root, "--proof", str(proof), "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["build_status_log_confirms_valid"])
        self.assertTrue(payload["gates"]["build_status_summary_confirms_valid"])
        self.assertTrue(payload["gates"]["build_status_tracked_evidence_confirms_valid"])
        self.assertFalse(payload["facts"]["build_log_present"])

    def test_failed_build_status_log_is_not_accepted_from_summary_excerpt(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof = self.make_probe(root, build_log_valid=False)
            completed = run_audit(root, "--proof", str(proof), "--require-blocked")

        self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertFalse(payload["gates"]["build_status_log_confirms_valid"])
        self.assertFalse(payload["gates"]["build_status_tracked_evidence_confirms_valid"])
        self.assertFalse(payload["gates"]["build_status_log_has_no_failure"])
        self.assertTrue(payload["gates"]["build_status_summary_confirms_valid"])

    def test_all_account_fields_and_version_text_can_pass(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof = self.make_probe(root, text_created=True, all_fields=True)
            completed = run_audit(root, "--proof", str(proof), "--require-accepted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
