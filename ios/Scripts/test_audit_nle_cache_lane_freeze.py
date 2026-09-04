#!/usr/bin/env python3

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_nle_cache_lane_freeze.py"

spec = importlib.util.spec_from_file_location("audit_nle_cache_lane_freeze", SCRIPT)
audit_module = importlib.util.module_from_spec(spec)
assert spec.loader is not None
sys.modules[spec.name] = audit_module
spec.loader.exec_module(audit_module)


def run_script(repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def write_file(root: Path, relative: str, text: str) -> None:
    path = root / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


class NLECacheLaneFreezeAuditTests(unittest.TestCase):
    def test_current_repo_baseline_passes(self) -> None:
        completed = run_script(REPO_ROOT)

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertTrue(payload["gates"]["timeline_visual_source_cache_lane_frozen"])
        self.assertTrue(payload["gates"]["timeline_visual_cache_tests_frozen"])
        self.assertEqual(payload["facts"]["baseline_source_owner_instance_count"], 126)
        self.assertEqual(payload["facts"]["baseline_cache_test_count"], 18)

    def test_synthetic_known_baseline_subset_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
                "struct TimelineFrameXCoordinateCache {}\n",
            )
            write_file(
                root,
                "ios/TaptionTests/UX/TimelineRulerRenderDataCacheTests.swift",
                "final class TimelineRulerRenderDataCacheTests {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["findings"], [])

    def test_new_timeline_visual_cache_owner_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/UI/Release/TimelineFooView.swift",
                "final class FooCacheOwner {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["findings"][0]["reason"], "new_timeline_visual_cache_lane_owner")
        self.assertEqual(payload["findings"][0]["owner"]["name"], "FooCacheOwner")

    def test_new_timeline_visual_state_object_cache_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/UI/Release/TimelineFooView.swift",
                "\n".join(
                    [
                        "import SwiftUI",
                        "struct TimelineFooView: View {",
                        "    @StateObject private var fooCache = ExistingOwner()",
                        "    var body: some View { EmptyView() }",
                        "}",
                    ]
                ),
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["findings"][0]["reason"], "new_timeline_visual_cache_lane_owner")
        self.assertEqual(payload["findings"][0]["owner"]["role"], "state_object")
        self.assertEqual(payload["findings"][0]["owner"]["name"], "fooCache:ExistingOwner")

    def test_new_timeline_visual_memoizer_actor_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/UX/Release/WaveformFooPolicy.swift",
                "actor FooMemoizer {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["findings"][0]["owner"]["kind"], "actor")
        self.assertEqual(payload["findings"][0]["owner"]["name"], "FooMemoizer")

    def test_new_timeline_visual_cache_test_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/TaptionTests/UX/FooCacheOwnerTests.swift",
                "final class FooCacheOwnerTests {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["findings"][0]["reason"], "new_timeline_visual_cache_lane_test")
        self.assertEqual(payload["findings"][0]["path"], "ios/TaptionTests/UX/FooCacheOwnerTests.swift")

    def test_product_source_caches_are_not_timeline_visual_freeze_targets(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/Core/Release/Media/FooPersistentMediaCache.swift",
                "final class FooPersistentMediaCache {}\n",
            )
            write_file(
                root,
                "ios/TaptionTests/Core/FooPersistentMediaCacheTests.swift",
                "final class FooPersistentMediaCacheTests {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["facts"]["product_source_cache_owner_count"], 1)
        self.assertTrue(payload["gates"]["product_source_caches_scanned_but_excluded_from_freeze"])

    def test_deletion_only_fixture_is_accepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_file(
                root,
                "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
                "struct TimelineViewportCanvas {}\n",
            )

            payload = audit_module.audit(root)

        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["findings"], [])
        self.assertTrue(payload["gates"]["deletion_only_changes_allowed"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
