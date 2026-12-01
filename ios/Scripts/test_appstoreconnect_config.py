#!/usr/bin/env python3
"""Unit tests for appstoreconnect_config (credential resolution and validation).

Run: python3 ios/Scripts/test_appstoreconnect_config.py
"""

import json
import plistlib
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

from appstoreconnect_config import (
    ConfigError,
    is_key_id,
    is_uuid,
    key_is_ec_p256,
    load_config,
    machine_issuer_path,
    read_ipa_identity,
    read_machine_issuer,
    read_project_target_settings,
    resolve,
    resolve_key_path,
)

VALID_ISSUER = "229c124e-7477-462c-b3f0-3180eb81ff25"
# One character away from VALID_ISSUER, also a well-formed UUID, and rejected by
# Apple with 401. Kept as a fixture because this is exactly the mistake that was
# made once: the real value was "corrected" by hand and the pipeline reported a
# credential failure that did not exist.
NEAR_MISS_ISSUER = "229c124e-7477-462c-b3f0-3181eb81ff25"


def write_config(root: Path, **overrides) -> Path:
    payload = {
        "issuerID": VALID_ISSUER,
        "keyID": "AGB82JKGT3",
        "bundleID": "com.taption.studio",
        "teamID": "4FWG8XXYM7",
        "scheme": "Taption",
    }
    payload.update(overrides)
    path = root / "ios" / "Config" / "AppStoreConnect.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload), encoding="utf-8")
    return path


def make_ec_key(path: Path) -> bool:
    """A real PKCS#8 P-256 key, so the format check is exercised for real."""
    path.parent.mkdir(parents=True, exist_ok=True)
    completed = subprocess.run(
        ["openssl", "genpkey", "-algorithm", "EC",
         "-pkeyopt", "ec_paramgen_curve:P-256", "-out", str(path)],
        capture_output=True,
    )
    return completed.returncode == 0


class LoadConfigTests(unittest.TestCase):
    def test_missing_file_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ConfigError):
                load_config(Path(tmp))

    def test_invalid_json_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = root / "ios" / "Config" / "AppStoreConnect.json"
            path.parent.mkdir(parents=True)
            path.write_text("{not json", encoding="utf-8")
            with self.assertRaises(ConfigError):
                load_config(root)

    def test_each_required_key_is_enforced(self):
        for key in ("issuerID", "keyID", "bundleID", "teamID"):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                write_config(root, **{key: ""})
                with self.assertRaises(ConfigError, msg=key):
                    load_config(root)

    def test_valid_config_loads(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_config(root)
            config = load_config(root)
            self.assertEqual(config["issuerID"], VALID_ISSUER)


class FormatTests(unittest.TestCase):
    def test_uuid(self):
        self.assertTrue(is_uuid(VALID_ISSUER))
        self.assertTrue(is_uuid(VALID_ISSUER.upper()))
        self.assertFalse(is_uuid(""))
        self.assertFalse(is_uuid("not-a-uuid"))
        self.assertFalse(is_uuid("229c124e7477462cb3f03181eb81ff25"))

    def test_format_validation_cannot_tell_a_near_miss_apart(self):
        # Documents why `issuer_drift` exists: both of these pass is_uuid, and
        # only one of them authenticates with Apple.
        self.assertTrue(is_uuid(VALID_ISSUER))
        self.assertTrue(is_uuid(NEAR_MISS_ISSUER))
        self.assertNotEqual(VALID_ISSUER, NEAR_MISS_ISSUER)

    def test_key_id(self):
        self.assertTrue(is_key_id("AGB82JKGT3"))
        self.assertFalse(is_key_id("agb82jk..."))
        self.assertFalse(is_key_id("AGB82JKGT"))
        self.assertFalse(is_key_id(""))


class KeyResolutionTests(unittest.TestCase):
    def test_finds_key_in_first_matching_directory(self):
        with tempfile.TemporaryDirectory() as tmp:
            first, second = Path(tmp) / "a", Path(tmp) / "b"
            second.mkdir(parents=True)
            (second / "AuthKey_AGB82JKGT3.p8").write_text("x", encoding="utf-8")
            self.assertEqual(
                resolve_key_path("AGB82JKGT3", [first, second]),
                second / "AuthKey_AGB82JKGT3.p8",
            )

    def test_returns_none_when_absent(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(resolve_key_path("AGB82JKGT3", [Path(tmp)]))

    def test_empty_key_id_returns_none(self):
        self.assertIsNone(resolve_key_path("", []))

    def test_real_ec_key_passes_and_garbage_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            good = Path(tmp) / "AuthKey_GOOD000000.p8"
            if not make_ec_key(good):
                self.skipTest("openssl unavailable")
            self.assertTrue(key_is_ec_p256(good))

            bad = Path(tmp) / "AuthKey_BAD0000000.p8"
            bad.write_text("-----BEGIN PRIVATE KEY-----\nnope\n", encoding="utf-8")
            self.assertFalse(key_is_ec_p256(bad))

            self.assertFalse(key_is_ec_p256(Path(tmp) / "absent.p8"))


class ResolveTests(unittest.TestCase):
    def test_reports_bad_issuer_from_environment_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_config(root)
            home = root / "home"
            result = resolve(root, env={"ASC_API_ISSUER": "not-a-uuid"}, home=home)
            gates = [p["gate"] for p in result["problems"]]
            self.assertIn("issuer_id_format", gates)
            self.assertFalse(result["ok"])

    def test_reports_missing_key_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_config(root)
            result = resolve(root, env={}, home=root / "home")
            gates = [p["gate"] for p in result["problems"]]
            self.assertIn("key_file", gates)

    def test_reports_environment_source_and_drift(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_config(root)
            home = root / "home"
            (home / ".appstoreconnect" / "private_keys").mkdir(parents=True)
            make_ec_key(home / ".appstoreconnect" / "private_keys" / "AuthKey_AGB82JKGT3.p8")

            same = resolve(root, env={}, home=home)
            self.assertEqual(same["issuerSource"], "config")
            self.assertFalse(same["envOverridesConfig"])
            self.assertTrue(same["ok"], same["problems"])

            drifted = resolve(root, env={"ASC_API_ISSUER": "11111111-2222-3333-4444-555555555555"},
                              home=home)
            self.assertEqual(drifted["issuerSource"], "environment")
            self.assertTrue(drifted["envOverridesConfig"])

    def test_unresolvable_config_returns_problem_not_exception(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = resolve(Path(tmp), env={}, home=Path(tmp))
            self.assertFalse(result["ok"])
            self.assertEqual(result["problems"][0]["gate"], "config")


class MachineIssuerDriftTests(unittest.TestCase):
    """The machine's own record of the Issuer ID outranks a hand-typed copy."""

    def _setup(self, root: Path, machine_issuer: str | None):
        write_config(root)
        home = root / "home"
        (home / ".appstoreconnect" / "private_keys").mkdir(parents=True)
        make_ec_key(home / ".appstoreconnect" / "private_keys" / "AuthKey_AGB82JKGT3.p8")
        if machine_issuer is not None:
            (home / ".appstoreconnect" / "issuer-id.txt").write_text(
                machine_issuer + "\n", encoding="utf-8"
            )
        return home

    def test_absent_record_is_not_a_problem(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = self._setup(root, None)
            result = resolve(root, env={}, home=home)
            self.assertIsNone(result["machineIssuer"])
            self.assertNotIn("issuer_drift", [p["gate"] for p in result["problems"]])
            self.assertTrue(result["ok"], result["problems"])

    def test_matching_record_is_not_a_problem(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = self._setup(root, VALID_ISSUER)
            result = resolve(root, env={}, home=home)
            self.assertEqual(result["machineIssuer"], VALID_ISSUER)
            self.assertTrue(result["ok"], result["problems"])

    def test_one_character_drift_is_caught(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = self._setup(root, NEAR_MISS_ISSUER)
            result = resolve(root, env={}, home=home)
            gates = [p["gate"] for p in result["problems"]]
            self.assertIn("issuer_drift", gates)
            self.assertFalse(result["ok"])
            detail = next(p["detail"] for p in result["problems"]
                          if p["gate"] == "issuer_drift")
            self.assertIn(NEAR_MISS_ISSUER, detail)
            self.assertIn(VALID_ISSUER, detail)

    def test_blank_record_is_treated_as_absent(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = self._setup(root, "   ")
            self.assertIsNone(read_machine_issuer(home))
            self.assertEqual(machine_issuer_path(home),
                             home / ".appstoreconnect" / "issuer-id.txt")


class IPATests(unittest.TestCase):
    def _make_ipa(self, root: Path, **info) -> Path:
        payload = {
            "CFBundleIdentifier": "com.taption.studio",
            "CFBundleShortVersionString": "00.03.46",
            "CFBundleVersion": "352",
        }
        payload.update(info)
        ipa = root / "Taption.ipa"
        with zipfile.ZipFile(ipa, "w") as archive:
            archive.writestr("Payload/Taption.app/Info.plist", plistlib.dumps(payload))
        return ipa

    def test_reads_packaged_identity(self):
        with tempfile.TemporaryDirectory() as tmp:
            identity = read_ipa_identity(self._make_ipa(Path(tmp)))
            self.assertEqual(identity["bundleID"], "com.taption.studio")
            self.assertEqual(identity["version"], "00.03.46")
            self.assertEqual(identity["build"], "352")

    def test_missing_ipa_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ConfigError):
                read_ipa_identity(Path(tmp) / "absent.ipa")

    def test_non_zip_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / "fake.ipa"
            fake.write_text("not a zip", encoding="utf-8")
            with self.assertRaises(ConfigError):
                read_ipa_identity(fake)

    def test_zip_without_payload_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            ipa = Path(tmp) / "empty.ipa"
            with zipfile.ZipFile(ipa, "w") as archive:
                archive.writestr("readme.txt", "hi")
            with self.assertRaises(ConfigError):
                read_ipa_identity(ipa)


PROJECT_FIXTURE = """
\t\tA1B2C3D4E5F6000000000001 /* Build configuration list for PBXNativeTarget "Taption" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\tA1B2C3D4E5F6000000000011 /* Release */,
\t\t\t\tA1B2C3D4E5F6000000000012 /* Debug */,
\t\t\t);
\t\t};
\t\tA1B2C3D4E5F6000000000002 /* Build configuration list for PBXNativeTarget "TaptionTests" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\tA1B2C3D4E5F6000000000021 /* Release */,
\t\t\t);
\t\t};
\t\tA1B2C3D4E5F6000000000011 /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCURRENT_PROJECT_VERSION = 352;
\t\t\t\tDEVELOPMENT_TEAM = 4FWG8XXYM7;
\t\t\t\tMARKETING_VERSION = 00.03.46;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.studio;
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\tA1B2C3D4E5F6000000000021 /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.studioTests;
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\tA1B2C3D4E5F6000000000012 /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.studio.debug;
\t\t\t};
\t\t\tname = Debug;
\t\t};
"""


class ProjectSettingsTests(unittest.TestCase):
    def test_resolves_the_named_target_not_its_tests(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "project.pbxproj"
            project.write_text(PROJECT_FIXTURE, encoding="utf-8")
            settings = read_project_target_settings(project, "Taption")
            self.assertEqual(settings["PRODUCT_BUNDLE_IDENTIFIER"], "com.taption.studio")
            self.assertEqual(settings["DEVELOPMENT_TEAM"], "4FWG8XXYM7")
            self.assertEqual(settings["CURRENT_PROJECT_VERSION"], "352")

    def test_test_target_resolves_to_its_own_bundle_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "project.pbxproj"
            project.write_text(PROJECT_FIXTURE, encoding="utf-8")
            settings = read_project_target_settings(project, "TaptionTests")
            self.assertEqual(settings["PRODUCT_BUNDLE_IDENTIFIER"],
                             "com.taption.studioTests")

    def test_unknown_target_returns_empty(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "project.pbxproj"
            project.write_text(PROJECT_FIXTURE, encoding="utf-8")
            self.assertEqual(read_project_target_settings(project, "Nope"), {})

    def test_missing_project_returns_empty(self):
        self.assertEqual(
            read_project_target_settings(Path("/nonexistent/project.pbxproj"), "Taption"),
            {},
        )


class CommittedExportOptionsTests(unittest.TestCase):
    """The pipeline's export must produce a build App Review can accept.

    FREREL1201: with testFlightInternalTestingOnly=true every build (370-383)
    became INTERNAL_ONLY and App Store Connect refused to attach 383 to the
    App Store version (409 ENTITY_ERROR.RELATIONSHIP.INVALID).
    """

    def test_export_is_not_testflight_internal_only(self):
        repo_ios = Path(__file__).resolve().parents[1]
        config = json.loads((repo_ios / "Config/AppStoreConnect.json").read_text())
        with (repo_ios / config["exportOptionsPlist"]).open("rb") as handle:
            options = plistlib.load(handle)
        self.assertEqual(options.get("method"), "app-store-connect")
        self.assertFalse(options.get("testFlightInternalTestingOnly", False))


if __name__ == "__main__":
    unittest.main(verbosity=2)
