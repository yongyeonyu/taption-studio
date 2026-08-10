#!/usr/bin/env python3
from __future__ import annotations

import pathlib
import subprocess
import tempfile
import unittest


IOS_ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = IOS_ROOT / "Scripts" / "build_taption_cut_analysis_runtime_v1_1_xcframework.sh"
RUNTIME_MANIFEST = IOS_ROOT / "Packages" / "TaptionCutAnalysisRuntimeV1_1" / "Package.swift"


class CutAnalysisV11XCFrameworkSealScriptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")
        cls.manifest = RUNTIME_MANIFEST.read_text(encoding="utf-8")

    def test_shell_syntax_is_valid(self) -> None:
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)

    def test_help_is_read_only(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            output = pathlib.Path(temporary_directory) / "runtime"
            completed = subprocess.run(
                [str(SCRIPT), "--output", str(output), "--help"],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertIn("--verify-existing", completed.stdout)
            self.assertIn("v1.0-linked client", completed.stdout)
            self.assertFalse(output.exists())

    def test_v11_uses_a_distinct_annotated_source_tag(self) -> None:
        self.assertIn('CONTRACT_VERSION="1.1.0"', self.source)
        self.assertIn('CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"', self.source)
        self.assertIn('cat-file -t "refs/tags/$CONTRACT_TAG"', self.source)
        self.assertIn('[[ "$tag_type" == "tag" ]]', self.source)

    def test_v10_runtime_is_only_the_compatibility_baseline(self) -> None:
        self.assertIn('COMPATIBILITY_VERSION="1.0.0"', self.source)
        self.assertIn("TaptionCutAnalysisRuntimeV1_1", self.source)
        self.assertIn("TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.xcframework", self.source)
        self.assertNotIn('OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"', self.source)

    def test_manifest_exports_the_existing_public_module_name(self) -> None:
        self.assertIn('name: "TaptionCutAnalysisRuntimeV1_1"', self.manifest)
        self.assertIn('.library(name: "TaptionCutAnalysisKit"', self.manifest)
        self.assertIn('path: "TaptionCutAnalysisKit.xcframework"', self.manifest)

    def test_source_profile_policy_and_binary_locks_are_recorded(self) -> None:
        self.assertIn("$MODULE_NAME.sources.sha256", self.source)
        self.assertIn("$MODULE_NAME.profile.sha256", self.source)
        self.assertIn("$MODULE_NAME.distribution.sha256", self.source)
        self.assertIn("$MODULE_NAME.binary.sha256", self.source)
        self.assertIn("DistributionPolicySHA256", self.source)

    def test_build_requires_accuracy_and_cold_timing_evidence(self) -> None:
        self.assertIn("--accuracy-evidence", self.source)
        self.assertIn("--timing-evidence", self.source)
        self.assertIn("plus_ten_63_of_63_extra_zero_pass", self.source)
        self.assertIn("cold_timing_evidence_pass", self.source)
        self.assertIn("PackageProvenanceSHA256", self.source)

    def test_all_slices_enable_library_evolution_and_binary_consumer_checks(self) -> None:
        self.assertIn("-enable-library-evolution", self.source)
        self.assertIn("arm64-apple-ios18.0", self.source)
        self.assertIn("arm64-apple-ios18.0-simulator", self.source)
        self.assertIn("arm64-apple-macos15.0", self.source)
        self.assertGreaterEqual(self.source.count("verify_binary_consumer"), 4)

    def test_public_interface_and_runtime_substitution_are_required(self) -> None:
        self.assertIn("verify_public_interface_compatibility", self.source)
        self.assertIn("public_signatures", self.source)
        self.assertIn("spi_group_names", self.source)
        self.assertIn("verify_macos_abi_substitution", self.source)
        self.assertIn("DYLD_FRAMEWORK_PATH", self.source)
        self.assertIn("TAPTION_CUT_ANALYSIS_ABI_OK", self.source)

    def test_macho_versions_are_explicit(self) -> None:
        self.assertIn("-current_version", self.source)
        self.assertIn("-compatibility_version", self.source)
        self.assertIn('current version $CONTRACT_VERSION', self.source)
        self.assertIn('compatibility version $COMPATIBILITY_VERSION', self.source)

    def test_publication_refuses_existing_artifacts(self) -> None:
        self.assertGreaterEqual(self.source.count("Refusing to overwrite"), 2)
        self.assertIn("PUBLISH_STARTED=1", self.source)
        self.assertIn("PUBLISH_SUCCEEDED=1", self.source)


if __name__ == "__main__":
    unittest.main()
