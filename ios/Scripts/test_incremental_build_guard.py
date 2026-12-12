#!/usr/bin/env python3
"""INCBLD1212: behavior of the stale incremental build guard."""

from __future__ import annotations

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import incremental_build_guard as guard  # noqa: E402

SCRIPTS = Path(__file__).resolve().parent

OPAQUE_EXTENSION = """extension SettingsView {
    @ViewBuilder
    var systemCategoryContent: some View {
        Text("a")
    }
}
"""
BODY_ONLY = """struct Row: View {
    var body: some View { Text("row") }
}
"""
OPAQUE_FUNC = """extension Row {
    func badge(
        count: Int
    ) -> some View { Text("\\(count)") }
}
"""


class IncrementalBuildGuardTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name)
        self.ios = root / "ios"
        self.dd = root / "dd"
        (self.ios / "Taption").mkdir(parents=True)
        (self.ios / "TaptionUITests").mkdir(parents=True)
        self.write("Taption/Settings+Release.swift", OPAQUE_EXTENSION)
        self.write("Taption/Row.swift", BODY_ONLY)
        self.write("TaptionUITests/Badge.swift", OPAQUE_FUNC)
        self.intermediates = self.dd / guard.APP_INTERMEDIATES
        self.package_intermediates = self.dd / "Build" / "Intermediates.noindex" / "WhisperKit.build"

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write(self, relative: str, text: str) -> None:
        (self.ios / relative).write_text(text, encoding="utf-8")

    def build(self) -> None:
        """Stand-in for xcodebuild: leaves app and package intermediates."""
        for directory in (self.intermediates, self.package_intermediates):
            directory.mkdir(parents=True, exist_ok=True)
            (directory / "obj.o").write_text("x", encoding="utf-8")

    def guard(self) -> tuple[str, list[str]]:
        return guard.run(self.ios, self.dd)

    def test_detects_only_non_body_opaque_declarations(self) -> None:
        self.assertTrue(guard.declares_opaque_member(OPAQUE_EXTENSION))
        self.assertTrue(guard.declares_opaque_member(OPAQUE_FUNC))
        self.assertFalse(guard.declares_opaque_member(BODY_ONLY))
        self.assertEqual(
            sorted(guard.fingerprint(self.ios)),
            ["Taption/Settings+Release.swift", "TaptionUITests/Badge.swift"],
        )

    def test_changed_opaque_source_clears_app_intermediates_only(self) -> None:
        self.assertEqual(self.guard()[0], "empty")
        self.build()
        self.assertEqual(self.guard()[0], "unchanged")
        self.assertTrue(self.intermediates.exists())

        # The ELB1212A01 case: a new child inside an opaque-result extension.
        self.write("Taption/Settings+Release.swift", OPAQUE_EXTENSION.replace(
            'Text("a")', 'Text("a")\n        Text("b")'))
        verdict, changed = self.guard()
        self.assertEqual(verdict, "clean")
        self.assertEqual(changed, ["Taption/Settings+Release.swift"])
        self.assertFalse(self.intermediates.exists())
        self.assertTrue(self.package_intermediates.exists())

        self.build()
        self.assertEqual(self.guard()[0], "unchanged")

    def test_body_only_change_keeps_incremental_build(self) -> None:
        self.guard()
        self.build()
        self.write("Taption/Row.swift", BODY_ONLY.replace("row", "row 2"))
        self.assertEqual(self.guard()[0], "unchanged")
        self.assertTrue(self.intermediates.exists())

    def test_added_or_removed_opaque_declaration_counts_as_change(self) -> None:
        self.guard()
        self.build()
        self.write("Taption/Row.swift", BODY_ONLY + OPAQUE_FUNC)
        self.assertEqual(self.guard(), ("clean", ["Taption/Row.swift"]))
        self.build()
        self.write("Taption/Row.swift", BODY_ONLY)
        self.assertEqual(self.guard(), ("clean", ["Taption/Row.swift"]))

    def test_lane_without_stamp_is_cleaned_once(self) -> None:
        self.build()
        self.assertEqual(self.guard()[0], "fresh-clean")
        self.assertFalse(self.intermediates.exists())
        self.build()
        self.assertEqual(self.guard()[0], "unchanged")

    def test_dry_run_changes_nothing(self) -> None:
        self.build()
        self.assertEqual(guard.run(self.ios, self.dd, dry_run=True)[0], "fresh-clean")
        self.assertTrue(self.intermediates.exists())
        self.assertFalse((self.dd / guard.STAMP_NAME).exists())

    def test_quiet_runner_runs_guard_for_derived_data_lane(self) -> None:
        self.guard()
        self.build()
        self.write("Taption/Settings+Release.swift", OPAQUE_EXTENSION + "\n")
        fake_bin = Path(self.temp.name) / "bin"
        fake_bin.mkdir()
        (fake_bin / "xcodebuild").write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        (fake_bin / "xcodebuild").chmod(0o755)
        env = os.environ.copy()
        env["PATH"] = f"{fake_bin}:{env['PATH']}"
        # The runner guards the real ios/ tree; point the lane at a copy whose
        # stamp cannot match it so the guard must clear the intermediates.
        completed = subprocess.run(
            ["bash", "-c", 'source "$1"; run_xcodebuild_quiet "$2" -derivedDataPath "$3" build',
             "_", str(SCRIPTS / "lib" / "xcode_logging.sh"),
             str(Path(self.temp.name) / "build.log"), str(self.dd)],
            env=env, capture_output=True, text=True, check=False,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        self.assertIn("incremental build guard: opaque-result sources changed", completed.stdout)
        self.assertFalse(self.intermediates.exists())


if __name__ == "__main__":
    unittest.main()
