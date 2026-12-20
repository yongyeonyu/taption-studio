#!/usr/bin/env python3
"""Focused contract tests for the generated Help dependency catalog."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock


SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import build_dependency_version_catalog as catalog  # noqa: E402


ROOT = SCRIPT_DIR.parents[1]


class DependencyVersionCatalogTests(unittest.TestCase):
    def test_byoa_version_prefers_local_build_over_live_badge(self) -> None:
        manifest = catalog.PackageManifest(
            "BOKKIBYOA", "ios/../../BOKKI BYOA/Package.swift", (), frozenset(), ()
        )
        for text, version in [
            ("## AI 연결 시작하기 · [운영 1.0.0-rc.5](Docs/LIVE-05.md)", "1.0.0-rc.5"),
            ("운영 1.0.0-rc.4 · 로컬 1.0.0-rc.5", "1.0.0-rc.5"),
        ]:
            with mock.patch.object(Path, "read_text", return_value=text):
                self.assertEqual(catalog.package_version_info(ROOT, manifest)[0], version)
        with mock.patch.object(Path, "read_text", return_value="운영 미확인"):
            with self.assertRaises(ValueError):
                catalog.package_version_info(ROOT, manifest)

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
        package_rows = [item for item in entries if item["kind"] == "package"]
        library_rows = [item for item in entries if item["kind"] == "library"]
        self.assertEqual(len(entries), len(package_rows) + len(library_rows))
        self.assertGreater(len(package_rows), 0)
        self.assertGreater(len(library_rows), 0)
        self.assertEqual(
            {
                item["name"]
                for item in package_rows
                if item["sourceOwner"].startswith("ios/Packages/") or item["sourceOwner"] == "ios/../../BOKKI BYOA/README.md"
            },
            set(manifests),
        )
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
            item.name
            for item in linked_local_manifests
        } | {
            "FluidAudio" if name == "fluidaudio" else name
            for name in linked_remote_names
        }
        expected_shipping_names |= {
            Path(location.rstrip("/")).stem.lower()
            for item in linked_local_manifests
            for location in item.remote_dependency_locations
        }
        self.assertEqual(shipping_package_names, expected_shipping_names)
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
        self.assertTrue(
            {
                item["name"]
                for item in entries
                if item["scope"] == "build_test"
            }.issuperset({
                "swift-argument-parser",
                "swift-custom-dump",
                "swift-snapshot-testing",
                "swift-syntax",
                "TaptionCutAnalysisKit",
                "TaptionEditorTestSupport",
                "TaptionSpeechServerCore",
                "xctest-dynamic-overlay",
            }),
        )
        self.assertTrue(all(item["kind"] == "package" for item in entries if item["scope"] == catalog.BUILD_TEST_SCOPE))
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
            {
                item.name
                for item in manifests.values()
                if item.name not in {
                    item.name for item in linked_local_manifests
                }
            },
            {
                "TaptionCutAnalysisKit",
                "TaptionEditorTestSupport",
                "TaptionSpeechServerCore",
            },
        )
        self.assertTrue(
            {
                item["name"]
                for item in entries
                if item["scope"] == catalog.BUILD_TEST_SCOPE
            }.issuperset({
                "swift-argument-parser",
                "swift-custom-dump",
                "swift-snapshot-testing",
                "swift-syntax",
                "TaptionCutAnalysisKit",
                "TaptionSpeechServerCore",
                "xctest-dynamic-overlay",
            }),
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

    def test_package_manifest_discovery_ignores_swiftpm_build_checkouts(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            package_root = root / "ios/Packages/LocalKit"
            package_root.mkdir(parents=True)
            (package_root / "Package.swift").write_text(
                'let package = Package(name: "LocalKit", products: [.library(name: "LocalKit", targets: ["LocalKit"])])',
                encoding="utf-8",
            )
            checkout = package_root / ".build/checkouts/External"
            checkout.mkdir(parents=True)
            (checkout / "Package.swift").write_text(
                'let package = Package(name: products.name)',
                encoding="utf-8",
            )

            manifests = catalog.package_manifests(root)

            self.assertEqual(set(manifests), {"LocalKit"})

    def test_package_manifest_discovery_preserves_nested_candidates(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            package_root = root / "ios/Packages/LocalKit"
            candidate = package_root / "Candidates/1.3.4/Package.swift"
            candidate.parent.mkdir(parents=True)
            content = 'let package = Package(name: "LocalKit")'
            (package_root / "Package.swift").write_text(content, encoding="utf-8")
            candidate.write_text(content, encoding="utf-8")

            manifests = catalog.package_manifests(root)

            self.assertEqual(set(manifests), {"LocalKit"})
            self.assertEqual(manifests["LocalKit"].relative_path,
                             "ios/Packages/LocalKit/Package.swift")
            self.assertEqual(candidate.read_text(encoding="utf-8"), content)

    def test_duplicate_root_package_names_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for folder in ("First", "Second"):
                manifest = root / "ios/Packages" / folder / "Package.swift"
                manifest.parent.mkdir(parents=True)
                manifest.write_text('let package = Package(name: "Duplicate")',
                                    encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "duplicate local package name"):
                catalog.package_manifests(root)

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

    def test_missing_or_non_string_pin_metadata_is_rejected(self) -> None:
        for pin in (
            {"location": "https://example.invalid/example.git", "state": {"version": "1.0.0"}},
            {
                "identity": "example",
                "location": "https://example.invalid/example.git",
                "state": {"version": 1},
            },
            {
                "identity": "example",
                "location": None,
                "state": {"version": "1.0.0"},
            },
        ):
            with self.assertRaises(ValueError):
                catalog.resolved_package_entry(pin, set())

    def test_native_provenance_parser_rejects_unversioned_documents(self) -> None:
        from tempfile import TemporaryDirectory

        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "ios/ThirdParty/example/SOURCE.md"
            source.parent.mkdir(parents=True)
            source.write_text("# Example runtime\n\n- Upstream: example\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "no version pin"):
                catalog.native_provenance_entries(root, source)

    def test_unversioned_local_manifest_is_rejected(self) -> None:
        from tempfile import TemporaryDirectory

        with TemporaryDirectory() as directory:
            root = Path(directory)
            manifest = catalog.PackageManifest(
                name="Example",
                relative_path="ios/Packages/Example/Package.swift",
                binary_targets=(),
                products=frozenset({"Example"}),
                remote_dependency_locations=(),
            )
            with self.assertRaisesRegex(ValueError, "has no version owner"):
                catalog.package_version_info(root, manifest)

    def test_build_test_only_local_packages_cannot_be_linked_by_app(self) -> None:
        graph = catalog.xcode_package_graph(ROOT)
        for index, package_name in enumerate(sorted(catalog.NONSHIPPING_SOURCE_PACKAGES)):
            reference_id = f"TESTREFERENCE{index}"
            dependency_id = f"TESTDEPENDENCY{index}"
            linked_graph = catalog.XcodePackageGraph(
                local_references={
                    **graph.local_references,
                    reference_id: f"Packages/{package_name}",
                },
                remote_references=graph.remote_references,
                product_dependencies={
                    **graph.product_dependencies,
                    dependency_id: (reference_id, package_name),
                },
                linked_dependency_ids=graph.linked_dependency_ids + (dependency_id,),
            )
            with mock.patch.object(
                catalog,
                "xcode_package_graph",
                return_value=linked_graph,
            ):
                with self.assertRaisesRegex(
                    ValueError,
                    "build/test-only package cannot be linked",
                ):
                    catalog.build_catalog(ROOT)

    def test_duplicate_local_manifest_names_are_rejected(self) -> None:
        from tempfile import TemporaryDirectory

        with TemporaryDirectory() as directory:
            root = Path(directory)
            for package_name in ("First", "Second"):
                package_root = root / "ios/Packages" / package_name
                package_root.mkdir(parents=True)
                (package_root / "Package.swift").write_text(
                    'let package = Package(name: "Duplicate")\n',
                    encoding="utf-8",
                )
            with self.assertRaisesRegex(ValueError, "duplicate local package name"):
                catalog.package_manifests(root)


if __name__ == "__main__":
    unittest.main()
