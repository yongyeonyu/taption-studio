#!/usr/bin/env python3
"""Focused tests for the Phase 0 dependency graph report."""

from __future__ import annotations

import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
ROOT = SCRIPT_DIR.parents[1]
SCRIPT = SCRIPT_DIR / "build_dependency_graph_report.py"
sys.path.insert(0, str(SCRIPT_DIR))

from build_dependency_graph_report import (  # noqa: E402
    BUILD_TEST_SCOPE,
    SHIPPING_SCOPE,
    build_report,
    detect_cycles,
    edge,
    encoded_report,
    markdown_report,
    package_manifests,
    xcode_graph,
)


class DependencyGraphReportTests(unittest.TestCase):
    def test_current_graph_is_complete_and_cycle_free(self) -> None:
        payload = build_report(ROOT)
        summary = payload["summary"]
        nodes = {item["id"]: item for item in payload["nodes"]}
        edges = payload["edges"]

        self.assertEqual(payload["requestId"], "PL8R4M2Q7V")
        self.assertEqual(payload["schema"], "taption.dependency_graph.v1")
        self.assertEqual(summary["nodeCount"], len(nodes))
        self.assertEqual(summary["edgeCount"], len(edges))
        self.assertEqual(summary["cycleCount"], 0)
        self.assertEqual(summary["issueCount"], 0)
        self.assertEqual(summary["cycleStatus"], "PASS")
        self.assertEqual(summary["inventoryStatus"], "PASS")
        self.assertEqual(payload["cycles"], [])

        self.assertTrue(
            {
                item["name"]
                for item in nodes.values()
                if item["kind"] == "swiftpm_package" and item["scope"] == SHIPPING_SCOPE
            }.issuperset({
                "TaptionAvatarPolicy",
                "TaptionBottomMenuKit",
                "TaptionCoreEngine",
                "TaptionCutAnalysisRuntime",
                "TaptionDav1d",
                "FinalierProjectFormatKit",
                "TaptionSpeechRuntimeKit",
                "TaptionSpeechPolicy",
                "TaptionSubtitleLearningKit",
                "TaptionSubtitlePolicy",
                "TaptionThemeKit",
                "TaptionVADRuntime",
                "TaptionVideoOutputKit",
                "TaptionWebMCodecs",
                "argmax-oss-swift",
                "mlx-swift-lm",
                "swift-transformers",
                "FluidAudio",
            }),
        )
        self.assertTrue(
            {
                item["name"]
                for item in nodes.values()
                if item["kind"] == "swiftpm_package" and item["scope"] == BUILD_TEST_SCOPE
            }.issuperset({
                "TaptionCutAnalysisKit",
                "TaptionSpeechServerCore",
                "swift-argument-parser",
                "swift-custom-dump",
                "swift-snapshot-testing",
                "swift-syntax",
                "xctest-dynamic-overlay",
                "TaptionEditorTestSupport",
            }),
        )
        self.assertEqual(
            nodes["package:TaptionEditorTestSupport"]["scope"],
            BUILD_TEST_SCOPE,
        )
        self.assertEqual(
            nodes["package:argmax-oss-swift"]["scope"],
            SHIPPING_SCOPE,
        )
        self.assertNotIn("package:TaptionDependencyCatalogKit", nodes)
        self.assertNotIn("package:TaptionMediaFoundationKit", nodes)
        for identifier in (
            "runtime:binary:TaptionCutAnalysisKit",
            "runtime:binary:TaptionDav1d",
            "runtime:binary:TaptionWaveformRuntime",
            "runtime:binary:TaptionWebMCodecs",
            "runtime:framework:ThirdParty/WebRTCAPM/TaptionWebRTCAPM.xcframework",
            "runtime:native:dav1d",
            "runtime:native:libfvad",
            "runtime:native:libvpx",
            "runtime:native:libwebm",
            "runtime:native:opus",
            "runtime:native:webrtc-apm",
        ):
            self.assertIn(identifier, nodes)
        self.assertEqual(
            nodes["runtime:framework:ThirdParty/WebRTCAPM/TaptionWebRTCAPM.xcframework"]["scope"],
            SHIPPING_SCOPE,
        )

        app_edges = [item for item in edges if item["from"] == "app:Taption"]
        self.assertTrue(
            {item["to"] for item in app_edges if item["relation"] == "xcode_package_product"}.issuperset({
                "package:TaptionAvatarPolicy",
                "package:TaptionBottomMenuKit",
                "package:TaptionCoreEngine",
                "package:TaptionCutAnalysisRuntime",
                "package:TaptionDav1d",
                "package:FinalierProjectFormatKit",
                "package:TaptionSpeechRuntimeKit",
                "package:TaptionSpeechPolicy",
                "package:TaptionSubtitleLearningKit",
                "package:TaptionSubtitlePolicy",
                "package:TaptionThemeKit",
                "package:TaptionVADRuntime",
                "package:TaptionVideoOutputKit",
                "package:TaptionWebMCodecs",
                "package:fluidaudio",
            }),
        )
        self.assertIn(
            {
                "from": "package:TaptionSpeechRuntimeKit",
                "to": "package:argmax-oss-swift",
                "relation": "swiftpm_manifest_dependency",
                "sourceOwner": "ios/Packages/TaptionSpeechRuntimeKit/Package.swift",
                "product": "argmax-oss-swift",
            },
            edges,
        )
        self.assertIn(
            {
                "from": "package:TaptionSpeechServerCore",
                "to": "package:TaptionCoreEngine",
                "relation": "swiftpm_manifest_dependency",
                "sourceOwner": "ios/Packages/TaptionSpeechServerCore/Package.swift",
                "product": "TaptionCoreEngine",
            },
            edges,
        )
        self.assertIn(
            {
                "from": "package:TaptionVideoOutputKit",
                "to": "package:TaptionSubtitlePolicy",
                "relation": "swiftpm_manifest_dependency",
                "sourceOwner": "ios/Packages/TaptionVideoOutputKit/Package.swift",
                "product": "TaptionSubtitlePolicy",
            },
            edges,
        )
        self.assertIn(
            {
                "from": "package:TaptionVADRuntime",
                "to": "runtime:native:libfvad",
                "relation": "native_source_provenance",
                "sourceOwner": "ios/Packages/TaptionVADRuntime/Sources/CTaptionVADRuntime/libfvad/SOURCE.md",
                "scope": "shipping",
            },
            edges,
        )

    def test_parser_reconciles_local_manifests_and_xcode_targets(self) -> None:
        manifests = package_manifests(ROOT)
        graph = xcode_graph(ROOT)

        self.assertGreaterEqual(len(manifests), 14)
        self.assertGreaterEqual(len(graph.local_references), 12)
        self.assertGreaterEqual(len(graph.remote_references), 2)
        self.assertGreaterEqual(len(graph.product_dependencies), 15)
        self.assertEqual(
            manifests["TaptionCoreEngine"].target_binary_dependencies,
            ("TaptionWaveformRuntime",),
        )
        self.assertEqual(
            manifests["TaptionSpeechServerCore"].local_dependencies,
            ("TaptionCoreEngine",),
        )
        self.assertEqual(
            manifests["TaptionVideoOutputKit"].local_dependencies,
            ("TaptionSubtitlePolicy",),
        )
        self.assertEqual(
            manifests["TaptionSpeechRuntimeKit"].remote_dependencies,
            ("argmax-oss-swift", "mlx-swift-lm", "swift-transformers"),
        )
        self.assertEqual(
            graph.frameworks_by_target["Taption"],
            ("ThirdParty/WebRTCAPM/TaptionWebRTCAPM.xcframework",),
        )

    def test_shipping_target_excludes_editor_test_harness(self) -> None:
        graph = xcode_graph(ROOT)
        app_target = next(target for target in graph.targets if target.name == "Taption")
        linked_products = {
            graph.product_dependencies[dependency_id][1]
            for dependency_id in app_target.package_dependency_ids
        }
        self.assertNotIn("TaptionEditorTestSupport", linked_products)

        project = (ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(
            encoding="utf-8"
        )
        app_exception = re.search(
            r'Exceptions for "Taption" folder in "Taption" target.*?'
            r'membershipExceptions = \((.*?)\);',
            project,
            re.DOTALL,
        )
        self.assertIsNotNone(app_exception)
        excluded_paths = {
            item.strip().strip('"')
            for item in app_exception.group(1).split(",")
            if item.strip()
        }
        expected_test_paths = {
            f"test/{path.name}"
            for path in (ROOT / "ios/Taption/test").glob("*.swift")
        }
        self.assertTrue(expected_test_paths)
        self.assertTrue(expected_test_paths.issubset(excluded_paths))

    def test_cycle_detector_returns_stable_directed_cycles(self) -> None:
        edges = [
            edge("package:b", "package:c", "manifest", "b"),
            edge("package:a", "package:b", "manifest", "a"),
            edge("package:c", "package:a", "manifest", "c"),
        ]
        self.assertEqual(
            detect_cycles(edges),
            [["package:a", "package:b", "package:c"]],
        )
        self.assertEqual(detect_cycles([]), [])

    def test_report_and_markdown_are_deterministic_and_close_documentation_gate(self) -> None:
        first = build_report(ROOT)
        second = build_report(ROOT)
        self.assertEqual(first, second)
        self.assertEqual(encoded_report(first), encoded_report(second))
        markdown = markdown_report(first)
        self.assertIn("Cycle status: **PASS**", markdown)
        self.assertIn("Status: **COMPLETE**", markdown)
        self.assertIn("docs/project_reference/FEATURE_BOUNDARIES.md", markdown)
        self.assertIn("docs/project_reference/CODEMAP.md", markdown)

    def test_cli_writes_only_requested_evidence_without_mutating_sources(self) -> None:
        before = subprocess.run(
            ["git", "status", "--short"],
            cwd=ROOT,
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        with tempfile.TemporaryDirectory() as directory:
            output_dir = Path(directory) / "phase0"
            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(ROOT),
                    "--output-dir",
                    str(output_dir),
                ],
                cwd=ROOT,
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            json_path = output_dir / "dependency-graph.json"
            markdown_path = output_dir / "dependency-graph.md"
            self.assertTrue(json_path.is_file())
            self.assertTrue(markdown_path.is_file())
            self.assertEqual(
                json.loads(json_path.read_text(encoding="utf-8")),
                build_report(ROOT),
            )
        after = subprocess.run(
            ["git", "status", "--short"],
            cwd=ROOT,
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
