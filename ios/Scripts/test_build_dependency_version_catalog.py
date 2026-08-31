#!/usr/bin/env python3
"""Focused contract tests for the generated Help dependency catalog."""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import build_dependency_version_catalog as catalog  # noqa: E402


ROOT = SCRIPT_DIR.parents[1]


class DependencyVersionCatalogTests(unittest.TestCase):
    def test_catalog_matches_linked_products_and_declared_runtimes(self) -> None:
        manifest = catalog.build_catalog(ROOT)
        entries = manifest["entries"]
        graph = catalog.xcode_package_graph(ROOT)
        manifests = catalog.package_manifests(ROOT)
        linked_local_manifests = []
        for dependency_id in graph.linked_dependency_ids:
            package_ref, product_name = graph.product_dependencies[dependency_id]
            if package_ref not in graph.local_references:
                continue
            relative = graph.local_references[package_ref]
            local_path = f"ios/{relative}/Package.swift"
            package_manifest = next(
                item for item in manifests.values() if item.relative_path == local_path
            )
            self.assertIn(product_name, package_manifest.products)
            linked_local_manifests.append(package_manifest)

        self.assertEqual(manifest["schemaVersion"], 3)
        self.assertEqual(len(entries), 27)
        package_rows = [item for item in entries if item["kind"] == "package"]
        shipping_package_names = {
            item["name"]
            for item in package_rows
            if item["scope"] == catalog.SHIPPING_SCOPE
        }
        linked_remote_names = set()
        for dependency_id in graph.linked_dependency_ids:
            package_ref, _ = graph.product_dependencies[dependency_id]
            if package_ref in graph.remote_references:
                linked_remote_names.add(
                    Path(graph.remote_references[package_ref].rstrip("/")).stem.lower()
                )
        expected_shipping_names = {
            item.name for item in linked_local_manifests
        } | {
            "FluidAudio" if name == "fluidaudio" else name
            for name in linked_remote_names
        }
        self.assertEqual(shipping_package_names, expected_shipping_names)
        self.assertEqual(
            shipping_package_names,
            {
                "TaptionAvatarPolicy",
                "TaptionBottomMenuKit",
                "TaptionCoreEngine",
                "TaptionCutAnalysisRuntime",
                "TaptionDav1d",
                "TaptionSpeechPolicy",
                "TaptionSubtitlePolicy",
                "TaptionThemeKit",
                "TaptionVideoOutputKit",
                "TaptionWebMCodecs",
                "FluidAudio",
                "argmax-oss-swift",
            },
        )
        binary_rows = {
            (item["id"], item["name"])
            for item in entries
            if item["kind"] == "library"
        }
        for package_manifest in linked_local_manifests:
            for target_name, _ in package_manifest.binary_targets:
                target_id = (
                    "taption-waveform-runtime"
                    if target_name == "TaptionWaveformRuntime"
                    else f"library-{catalog.slug(target_name)}"
                )
                self.assertIn((target_id, target_name), binary_rows)
        self.assertEqual(
            {
                item["name"]
                for item in entries
                if item["scope"] == "build_test"
            },
            {
                "swift-argument-parser",
                "swift-custom-dump",
                "swift-snapshot-testing",
                "swift-syntax",
                "xctest-dynamic-overlay",
            },
        )
        self.assertTrue(
            {
                item["name"]
                for item in entries
                if item["kind"] == "library"
            }.issuperset(
                {
                    "TaptionCutAnalysisKit",
                    "TaptionDav1d",
                    "TaptionWaveformRuntime",
                    "TaptionWebMCodecs",
                    "WebRTC APM",
                    "dav1d",
                    "libfvad",
                    "libvpx",
                    "libwebm",
                    "Opus",
                }
            )
        )
        self.assertNotIn(
            "TaptionCutAnalysisKit",
            {
                item["name"]
                for item in entries
                if item["kind"] == "package" and item["scope"] == "shipping"
            },
        )
        self.assertEqual(
            len({item["id"] for item in entries}),
            len(entries),
        )
        for item in entries:
            self.assertTrue(item["id"])
            self.assertTrue(item["name"])
            self.assertTrue(item["version"])
            self.assertTrue(item["sourceOwner"])
            self.assertIn(item["kind"], {"package", "library"})
            self.assertIn(item["scope"], {"shipping", "build_test"})

    def test_checked_resource_is_byte_for_byte_generator_output(self) -> None:
        resource = ROOT / "ios/Taption/Resources/DependencyVersions.json"
        self.assertEqual(
            json.loads(resource.read_text(encoding="utf-8")),
            catalog.build_catalog(ROOT),
        )

    def test_revision_only_pin_is_rejected(self) -> None:
        pin = {
            "identity": "example",
            "location": "https://example.invalid/example.git",
            "state": {"revision": "deadbeef"},
        }
        self.assertRaises(
            ValueError,
            lambda: catalog.resolved_package_entry(pin, set()),
        )


if __name__ == "__main__":
    unittest.main()
