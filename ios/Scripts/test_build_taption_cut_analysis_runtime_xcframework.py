#!/usr/bin/env python3
from __future__ import annotations

import pathlib
import subprocess
import tempfile
import unittest


IOS_ROOT = pathlib.Path(__file__).resolve().parents[1]
REPOSITORY_ROOT = IOS_ROOT.parent
SCRIPT = IOS_ROOT / "Scripts" / "build_taption_cut_analysis_runtime_xcframework.sh"
CONSUMER = (
    IOS_ROOT
    / "Packages"
    / "TaptionCutAnalysisKit"
    / "Tests"
    / "TaptionCutAnalysisKitBinaryConsumer"
    / "TaptionCutAnalysisKitBinaryConsumer.swift"
)
CONTRACT = IOS_ROOT / "Packages" / "TaptionCutAnalysisKit" / "API_CONTRACT.md"
RUNTIME_MANIFEST = (
    IOS_ROOT / "Packages" / "TaptionCutAnalysisRuntime" / "Package.swift"
)


class CutAnalysisXCFrameworkSealScriptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")
        cls.consumer = CONSUMER.read_text(encoding="utf-8")
        cls.contract = CONTRACT.read_text(encoding="utf-8")
        cls.runtime_manifest = RUNTIME_MANIFEST.read_text(encoding="utf-8")

    def test_shell_syntax_is_valid(self) -> None:
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)

    def test_help_is_read_only_and_documents_verification(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            output = pathlib.Path(temporary_directory) / "sealed"
            completed = subprocess.run(
                [str(SCRIPT), "--output", str(output), "--help"],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertIn("--verify-existing", completed.stdout)
            self.assertIn("typechecks a direct binary consumer", completed.stdout)
            self.assertFalse(output.exists())

    def test_v1_tag_must_be_annotated_and_target_source_revision(self) -> None:
        self.assertIn('CONTRACT_VERSION="1.0.0"', self.source)
        self.assertIn('CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"', self.source)
        self.assertIn('cat-file -t "refs/tags/$tag_name"', self.source)
        self.assertIn('[[ "$tag_type" == "tag" ]]', self.source)
        self.assertIn('rev-parse "refs/tags/$tag_name^{commit}"', self.source)
        self.assertIn('SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse HEAD)"', self.source)

    def test_default_output_is_the_binary_runtime_package(self) -> None:
        self.assertIn(
            'OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"',
            self.source,
        )
        self.assertIn("RUNTIME_PACKAGE_MANIFEST_RELATIVE", self.source)
        self.assertIn(
            '.library(name: "TaptionCutAnalysisKit", targets: ["TaptionCutAnalysisKit"])',
            self.runtime_manifest,
        )
        self.assertIn(
            'path: "TaptionCutAnalysisKit.xcframework"',
            self.runtime_manifest,
        )

    def test_source_profile_and_binary_hashes_are_locked(self) -> None:
        self.assertIn("$MODULE_NAME.sources.sha256", self.source)
        self.assertIn("$MODULE_NAME.profile.sha256", self.source)
        self.assertIn("$MODULE_NAME.binary.sha256", self.source)
        self.assertIn("SourceSetSHA256", self.source)
        self.assertIn("ProfileSHA256", self.source)
        self.assertGreaterEqual(self.source.count("shasum -a 256 -c"), 3)

    def test_build_refuses_every_existing_output(self) -> None:
        collision_loop = (
            'for output_path in "$ARTIFACT_PATH" "$SOURCE_LOCK" '
            '"$PROFILE_LOCK" "$BINARY_LOCK" "$METADATA_PATH"'
        )
        self.assertGreaterEqual(self.source.count(collision_loop), 2)
        self.assertIn("Refusing to overwrite", self.source)

    def test_all_slices_enable_library_evolution_and_are_verified(self) -> None:
        self.assertIn("-enable-library-evolution", self.source)
        self.assertIn("-emit-module-interface-path", self.source)
        self.assertIn("iphoneos arm64-apple-ios18.0", self.source)
        self.assertIn("iphonesimulator arm64-apple-ios18.0-simulator", self.source)
        self.assertIn("macosx arm64-apple-macos15.0", self.source)
        self.assertIn("ios-arm64-simulator", self.source)
        self.assertIn("macos-arm64", self.source)
        self.assertGreaterEqual(self.source.count("verify_binary_consumer iphoneos"), 2)
        self.assertGreaterEqual(self.source.count("verify_binary_consumer iphonesimulator"), 2)
        self.assertGreaterEqual(self.source.count("verify_binary_consumer macosx"), 2)

    def test_binary_consumer_uses_only_public_import(self) -> None:
        self.assertIn("import TaptionCutAnalysisKit", self.consumer)
        self.assertIn("TaptionCutAnalyzer", self.consumer)
        self.assertIn("boundaryResolved", self.consumer)
        self.assertNotIn("@testable", self.consumer)
        self.assertNotIn("@_spi", self.consumer)

    def test_contract_records_the_same_seal_identity(self) -> None:
        self.assertIn("`1.0.0`", self.contract)
        self.assertIn("`cut-analysis-v1.0.0`", self.contract)
        self.assertIn("--verify-existing", self.contract)
        self.assertIn("TaptionCutAnalysisRuntime", self.contract)


if __name__ == "__main__":
    unittest.main()
